# Open Vice launcher: the base's launcher (play-foxhound.ps1, also reached as play-nvidia.ps1) with Open Vice's
# own defaults on top. Nothing of the base's launcher is copied or changed.
#
#   .\scripts\play-openvice.ps1 -Exe 'D:\MyDump\game_scarlett_master.exe'
#   .\scripts\play-openvice.ps1 -Exe ... -FrameGen        DLSS frame generation 2x (RTX 40 and later)
#   .\scripts\play-openvice.ps1 -Exe ... -SeriesS         Series S profile (720p inside, faster, softer)
#
# Every option of play-foxhound.ps1 goes through (see the top of that file), except -More: it is used here.
# To add a switch, put it in the list below.
#
# The defaults, and what each rests on. They are reports of other players on other cards, not measurements
# on this PC: check each one on screen and say so in OPENVICE.md when it holds or not.
#   VICTORY_TEXTURE_NO_WAIT=0  faces missing or wrong with the base's default of 1: fixed with 0 on an RTX 2080
#                              SUPER, an RTX 4070 Ti SUPER and an RTX 5080, with no loss of frame rate on the
#                              first two (fxceless/victory-fork#1268 and #1379).
#   VICTORY_CARD_STEPS=1       the base's default is 2, which gains frame rate but left triangles and texture
#                              flicker on the 4070 Ti SUPER (clean at 0); 1 was clean on the RTX 5080 (#1379).
#                              Only one report for 1: it may cost frame rate.
#   VICTORY_TREE_FIX=1         vegetation that blinks: the list budget of the indirect clamps goes from 2^27 to
#                              2^30 (see crates/victory-gpu/src/indirect.rs, from PastiiJay/klbf-lab 0873f226).
#   VICTORY_D3D12_BACKGROUND=0 the driver's background shader work is switched off: four "D3D Background Thread"s
#                              took some 2.4 cores of a power-limited laptop for minutes after the pipelines were
#                              loaded. Measured here (RTX 4080 Laptop, MSI silent mode, diagnostics build): 5.2 to
#                              6.6 fps. The picture is not changed by it.
$More = 'VICTORY_TEXTURE_NO_WAIT=0,VICTORY_CARD_STEPS=1,VICTORY_TREE_FIX=1,VICTORY_D3D12_BACKGROUND=0'

& "$PSScriptRoot\play-foxhound.ps1" @args -More $More
