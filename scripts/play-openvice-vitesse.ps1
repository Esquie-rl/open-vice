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
# -Dlss performance is advised on a laptop that is limited by its processor: the card's lighter load leaves
# more of the shared power and heat budget to the processor. It is an option, not set here.
$More = 'VICTORY_TREE_FIX=1,VICTORY_NATIVE_SIZE=2560x1440'

& "$PSScriptRoot\play-foxhound.ps1" @args -More $More
