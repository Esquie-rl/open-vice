//! [`super::lanes_strip`] with AVX-512: every lane of a round at once, one
//! vector element each, where the processor has AVX-512 F, BW, VL and VBMI2,
//! and BMI2 (Zen 4 and later, and Intel's server and some client parts).
//!
//! A round's lanes depend on one another only through the bytes they take.
//! Lane `j` gets one if it needs one, is not waiting, and fewer than 8 lanes
//! before it took one. So the lanes that take are the first 8 that want one
//! (`pdep` of eight ones into the mask of those that want), and their bytes
//! are the stream's next ones in lane order (`vpexpandb`). A lane after the
//! eighth taker that needed a byte is held back. Everything else a step does
//! (read, decode, end a fragment) is per lane, done with masks. A header or
//! length byte, once a fragment, goes through scalar code.
//!
//! A lane's model changes only at a fragment's header. So each lane's
//! bucket starts, frequencies and reciprocals are kept in vectors, and a
//! decode picks its bucket with compares and masked moves. Gathering them
//! from the model tables put three dependent gathers in every round's chain.
//!
//! The rounds are those of the scalar code, so the bytes each lane takes and
//! the symbols it decodes are the same; the tests run both against the
//! oracle.

use std::arch::x86_64::*;
use std::sync::OnceLock;

use super::{BUCKETS, Error, LOW, Lane, ModelTable, NONE, ROUND_BYTES, Tables};

/// Whether this processor runs [`lanes_strip`].
pub(super) fn available() -> bool {
    static ON: OnceLock<bool> = OnceLock::new();
    *ON.get_or_init(|| {
        is_x86_feature_detected!("avx512f")
            && is_x86_feature_detected!("avx512bw")
            && is_x86_feature_detected!("avx512vl")
            && is_x86_feature_detected!("avx512vbmi2")
            && is_x86_feature_detected!("bmi2")
            && is_x86_feature_detected!("popcnt")
    })
}

/// A lane's buckets as the vector decode takes them: the starts of buckets
/// 1-8 (65536 past the model's last), and every bucket's frequency and
/// reciprocal. The reciprocal is 0 where the quotient is 0 (bucket 0) or
/// the offset itself (frequency 1, whose reciprocal is 2^32).
fn buckets(m: &ModelTable) -> ([u32; BUCKETS - 1], [u32; BUCKETS], [u32; BUCKETS]) {
    let (mut starts, mut freqs, mut recips) = ([0; BUCKETS - 1], [0; BUCKETS], [0; BUCKETS]);
    for k in 0..BUCKETS {
        let b = &m.buckets[k];
        if k > 0 {
            starts[k - 1] = u32::from(m.buckets[k - 1].last_slot) + 1;
        }
        freqs[k] = u32::from(b.eff_freq);
        recips[k] = u32::try_from(b.recip).unwrap_or(0);
    }
    (starts, freqs, recips)
}

/// [`super::lanes_strip`], every lane of a round at once.
///
/// # Safety
/// The processor must have what [`available`] asks for.
#[target_feature(enable = "avx512f,avx512bw,avx512vl,avx512vbmi2,bmi2,popcnt")]
pub(super) unsafe fn lanes_strip<const LANES: usize, const PER: usize, const STRIDE: usize>(
    t: &Tables,
    widths: &[u8; LANES],
    lanes: &mut [Lane; LANES],
    src: &[u8],
    src_pos: &mut usize,
    records: &mut [[u8; STRIDE]],
) -> Result<(), Error> {
    const { assert!(LANES <= 16 && (PER == 1 || PER == 2) && STRIDE == LANES * PER) };
    let total = records.len() * PER;
    if total == 0 {
        return Ok(());
    }
    let records = records.as_flattened_mut();
    let active = ((1u32 << LANES) - 1) as u16;
    let zero = _mm512_setzero_si512();
    let one = _mm512_set1_epi32(1);
    let low = _mm512_set1_epi32(LOW as i32);
    let three = _mm512_set1_epi32(3);
    let slots = _mm512_set1_epi32(0xffff);
    let lane = |v: u32| _mm512_set1_epi32(v as i32);

    // The lanes as vectors (state, bytes left in the fragment, the byte
    // latched, the symbol held, the phase) and masks (`Lane`'s flags), with
    // each lane's buckets.
    let mut v = [[0u32; 16]; 5];
    let (mut latched, mut holds, mut need, mut stalled, mut reset, mut long) =
        (0u16, 0u16, 0u16, 0u16, 0u16, 0u16);
    let mut models = [0u8; 16];
    let (mut starts, mut freqs, mut recips) = ([zero; BUCKETS - 1], [zero; BUCKETS], [zero; BUCKETS]);
    for (j, l) in lanes.iter().enumerate() {
        let bit = 1 << j;
        v[0][j] = l.x;
        v[1][j] = l.left;
        v[2][j] = l.latch.max(0) as u32;
        v[3][j] = l.out.max(0) as u32;
        v[4][j] = u32::from(l.state & 3);
        latched |= if l.latch >= 0 { bit } else { 0 };
        holds |= if l.out >= 0 { bit } else { 0 };
        need |= if l.need { bit } else { 0 };
        stalled |= if l.stalled { bit } else { 0 };
        reset |= if l.state & 0x10 != 0 { bit } else { 0 };
        long |= if l.state & 0x20 != 0 { bit } else { 0 };
        models[j] = l.model & 127;
        let (s, f, r) = buckets(&t.models[usize::from(models[j])]);
        for k in 0..BUCKETS {
            if k > 0 {
                starts[k - 1] = _mm512_mask_mov_epi32(starts[k - 1], bit, lane(s[k - 1]));
            }
            freqs[k] = _mm512_mask_mov_epi32(freqs[k], bit, lane(f[k]));
            recips[k] = _mm512_mask_mov_epi32(recips[k], bit, lane(r[k]));
        }
    }
    // SAFETY: 64 bytes each.
    let [mut x, mut left, mut latch, mut out, mut phase] =
        v.map(|lanes| unsafe { _mm512_loadu_si512(lanes.as_ptr().cast()) });

    let (mut pos, mut done, mut idle, mut at) = (0, 0u16, 0, 0);
    let mut next = *src_pos;
    while pos < total {
        let step = active & !stalled;
        let pay = step & _mm512_cmpeq_epi32_mask(phase, three);
        let header = step & !pay & latched;
        // Read the latched byte where the state is below 2^24.
        let read = pay & latched & _mm512_cmplt_epu32_mask(x, low);
        let x1 = _mm512_mask_mov_epi32(x, read, _mm512_or_si512(_mm512_slli_epi32::<8>(x), latch));
        left = _mm512_mask_sub_epi32(left, read, left, one);
        latched &= !read;
        let more = _mm512_test_epi32_mask(left, left);
        need = (need & !pay) | (pay & more & !latched);
        // Decode where it is above.
        let decoded = pay & _mm512_cmpgt_epu32_mask(x1, low);
        if decoded != 0 {
            let slot = _mm512_and_si512(x1, slots);
            // The bucket: the last whose start is at or below the slot.
            // Bucket 0 holds symbol 0 from slot 1, and its reciprocal 0 makes
            // the quotient 0.
            let (mut first, mut f, mut recip, mut b) = (one, freqs[0], recips[0], zero);
            let mut above = 0;
            for k in 0..BUCKETS - 1 {
                let on = _mm512_cmple_epu32_mask(starts[k], slot);
                above |= on;
                first = _mm512_mask_mov_epi32(first, on, starts[k]);
                f = _mm512_mask_mov_epi32(f, on, freqs[k + 1]);
                recip = _mm512_mask_mov_epi32(recip, on, recips[k + 1]);
                b = _mm512_mask_add_epi32(b, on, b, one);
            }
            // Bucket b > 0 holds 2^(b-1) symbols from 2^(b-1).
            let base = _mm512_srli_epi32::<1>(_mm512_sllv_epi32(one, b));
            // A frequency of 1 (past bucket 0): the quotient is the offset.
            let whole = above & _mm512_cmpeq_epi32_mask(f, one);
            let offset = _mm512_sub_epi32(slot, first);
            // The high halves of offset x recip: even lanes, then odd ones.
            let even = _mm512_srli_epi64::<32>(_mm512_mul_epu32(offset, recip));
            let odd = _mm512_mul_epu32(_mm512_srli_epi64::<32>(offset), _mm512_srli_epi64::<32>(recip));
            let q = _mm512_mask_blend_epi32(0xaaaa, even, odd);
            let q = _mm512_mask_mov_epi32(q, whole, offset);
            let rem = _mm512_sub_epi32(offset, _mm512_mullo_epi32(q, f));
            let after = _mm512_add_epi32(_mm512_mullo_epi32(_mm512_srli_epi32::<16>(x1), f), rem);
            x = _mm512_mask_mov_epi32(x, decoded, after);
            out = _mm512_mask_mov_epi32(out, decoded, _mm512_add_epi32(base, q));
            holds |= decoded;
        }
        // Neither: the state carries the byte read, or the fragment ends (and
        // a byte read in this step does not reach the carried state).
        x = _mm512_mask_mov_epi32(x, pay & !decoded & more, x1);
        let end = pay & !decoded & !more;
        if end != 0 {
            phase = _mm512_mask_mov_epi32(phase, end, zero);
            need = (need & !end) | (end & !latched);
            x = _mm512_mask_mov_epi32(x, end & reset, zero);
        }
        if header != 0 {
            let mut v = [[0u32; 16]; 3];
            for (lanes, vector) in v.iter_mut().zip([left, latch, phase]) {
                // SAFETY: 64 bytes each.
                unsafe { _mm512_storeu_si512(lanes.as_mut_ptr().cast(), vector) };
            }
            let [lefts, latches, phases] = &mut v;
            for j in (0..LANES).filter(|j| header & 1 << j != 0) {
                let (bit, b) = (1 << j, latches[j] as u8);
                latched &= !bit;
                need |= bit;
                match phases[j] {
                    0 => {
                        // The top two bits shrink the alphabet; width >= 3.
                        models[j] = (widths[j] - (b >> 6)) * 16 + (b & 15);
                        let (s, f, r) = buckets(&t.models[usize::from(models[j] & 127)]);
                        for k in 0..BUCKETS {
                            if k > 0 {
                                starts[k - 1] = _mm512_mask_mov_epi32(starts[k - 1], bit, lane(s[k - 1]));
                            }
                            freqs[k] = _mm512_mask_mov_epi32(freqs[k], bit, lane(f[k]));
                            recips[k] = _mm512_mask_mov_epi32(recips[k], bit, lane(r[k]));
                        }
                        reset = if b & 0x10 != 0 { reset | bit } else { reset & !bit };
                        long = if b & 0x20 != 0 { long | bit } else { long & !bit };
                        lefts[j] = 0;
                        phases[j] = 1;
                    }
                    1 if long & bit != 0 => {
                        lefts[j] = b.into();
                        phases[j] = 2;
                    }
                    1 => {
                        lefts[j] = u32::from(b) + 1;
                        phases[j] = 3;
                    }
                    _ => {
                        lefts[j] = (u32::from(b) << 8 | lefts[j]) + 257;
                        phases[j] = 3;
                    }
                }
            }
            // SAFETY: as above.
            unsafe {
                left = _mm512_loadu_si512(lefts.as_ptr().cast());
                phase = _mm512_loadu_si512(phases.as_ptr().cast());
            }
        }
        // The round's bytes: the first 8 lanes that want one, while the
        // stream lasts; past its end nothing arrives.
        let waiting = holds & done;
        let want = need & !waiting & active;
        let can = ROUND_BYTES.min(src.len() - next) as u32;
        let take = _pdep_u32((1 << can) - 1, u32::from(want)) as u16;
        let taken = take.count_ones();
        if take != 0 {
            // SAFETY: `taken` bytes from `next`, which the stream holds; the
            // expanding load reads no more.
            let bytes = unsafe { _mm_maskz_expandloadu_epi8(take, src.as_ptr().add(next).cast()) };
            latch = _mm512_mask_mov_epi32(latch, take, _mm512_cvtepu8_epi32(bytes));
            latched |= take;
            next += taken as usize;
        }
        // Lanes after the eighth taker that needed a byte wait for the next round.
        let late = if taken as usize == ROUND_BYTES {
            !((2u32 << (15 - take.leading_zeros())) - 1) as u16
        } else {
            0
        };
        stalled = (need & late) | waiting;
        let deliver = !stalled & holds;
        if deliver != 0 {
            let symbols = _mm512_cvtepi32_epi8(out);
            // SAFETY: each lane delivered puts its symbol at `at + j * PER`,
            // inside the strip's records; the masked store writes no other byte.
            unsafe {
                let to = records.as_mut_ptr().add(at).cast();
                if PER == 1 {
                    _mm_mask_storeu_epi8(to, deliver, symbols);
                } else {
                    let spread = _pdep_u32(u32::from(deliver), 0x5555_5555);
                    _mm256_mask_storeu_epi8(to, spread, _mm256_cvtepu8_epi16(symbols));
                }
            }
            holds &= !deliver;
            done |= deliver;
        }
        let mut moved = deliver != 0;
        if done == active {
            pos += 1;
            at += if pos % PER == 0 { STRIDE - PER + 1 } else { 1 };
            done = 0;
            moved = true;
        }
        // Nothing read and nothing delivered for a few rounds: no lane can go on.
        idle = if taken > 0 || moved { 0 } else { idle + 1 };
        if idle > 3 {
            return Err(Error("the stream ends early or is corrupt"));
        }
    }

    // The lanes back, for the next strip.
    *src_pos = next;
    let mut v = [[0u32; 16]; 5];
    for (lanes, vector) in v.iter_mut().zip([x, left, latch, out, phase]) {
        // SAFETY: 64 bytes each.
        unsafe { _mm512_storeu_si512(lanes.as_mut_ptr().cast(), vector) };
    }
    for (j, l) in lanes.iter_mut().enumerate() {
        let on = |mask: u16| mask & 1 << j != 0;
        l.x = v[0][j];
        l.left = v[1][j];
        l.latch = if on(latched) { v[2][j] as i16 } else { NONE };
        l.out = if on(holds) { v[3][j] as i16 } else { NONE };
        l.state = v[4][j] as u8 | if on(reset) { 0x10 } else { 0 } | if on(long) { 0x20 } else { 0 };
        l.model = models[j];
        l.need = on(need);
        l.stalled = on(stalled);
    }
    Ok(())
}
