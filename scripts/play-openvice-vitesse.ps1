# Open Vice launcher, "speed" profile: the base's own speed defaults kept as they are (VICTORY_CARD_STEPS=2,
# VICTORY_TEXTURE_NO_WAIT=1), plus what Open Vice adds. For the picture-first profile, use play-openvice.ps1.
#
#   .\scripts\play-openvice-vitesse.ps1 -Exe 'D:\MyDump\game_scarlett_master.exe' -Dlss performance
#   .\scripts\play-openvice-vitesse.ps1 -Exe ... -Dlss performance -FrameGen    frames shown doubled (RTX 40)
#
# Every option of play-foxhound.ps1 goes through (see the top of that file), except -More: it is used here.
#
# Why these, and not play-openvice.ps1's:
#   - In the first Open Vice run (RTX 4080 Laptop, silent power mode, 2026-11-30), VICTORY_TEXTURE_NO_WAIT=0
#     gave texture stalls of up to 742 ms in a frame; the base's 1 does not wait for the remap lock. It may
#     cost faces (reports in fxceless/victory-fork#1268 and #1379): check them on screen.
#   - VICTORY_CARD_STEPS is left at the base's 2 (steps done on the card instead of waiting for it).
#   - VICTORY_TREE_FIX=1: vegetation that blinks (crates/victory-gpu/src/indirect.rs).
#   - VICTORY_NATIVE_SIZE=2560x1440: the 1440p output is not sized after a 16:10 screen, where the title's UI
#     pool was reported to break at start (apps/victory/src/native_1440p.rs; migtrace/VIBellic, 16:10 laptop).
#   - The best set measured so far (RTX 4080 Laptop, MSI silent mode, diagnostics build, 2026-11-30): 6.6 fps
#     against 5.2 for the base's defaults (OPENVICE.md, run D):
#       VICTORY_D3D12_BACKGROUND=0  the driver's background shader work off (some 2.4 cores of a power-limited
#                                   laptop were busy with it): the bulk of the gain.
#       VICTORY_STORE_BESIDE=1, VICTORY_COPY_BESIDE=1  a write of the title into a guarded block is done beside
#                                   the guard (its stores, and its memcpy/memset): the guards' waiting halved.
#       VICTORY_WRITE_SITES=<file>  places in the title's code that write what is nearly always there already
#                                   are learned while it runs and changed at the next start to look first. The
#                                   file is each player's own, in VICTORY_HOME (offsets in the title's code: it
#                                   never goes into the repository).
# -Dlss performance is advised on a laptop that is limited by its processor: the card's lighter load leaves
# more of the shared power and heat budget to the processor. It is an option, not set here.
$home_dir = if ($env:VICTORY_HOME) { $env:VICTORY_HOME } else { Join-Path $env:LOCALAPPDATA 'victory' }
$sites = Join-Path $home_dir 'write-sites.txt'
$More = "VICTORY_TREE_FIX=1,VICTORY_NATIVE_SIZE=2560x1440,VICTORY_D3D12_BACKGROUND=0,VICTORY_STORE_BESIDE=1," +
        "VICTORY_COPY_BESIDE=1,VICTORY_WRITE_SITES=$sites"

& "$PSScriptRoot\play-foxhound.ps1" @args -More $More
