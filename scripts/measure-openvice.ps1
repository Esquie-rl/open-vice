# Open Vice: an unattended measuring run, and the medians of a run's log.
#
#   .\scripts\measure-openvice.ps1 -Exe 'D:\MyDump\game_scarlett_master.exe' -Label base
#   .\scripts\measure-openvice.ps1 -Exe ... -Label beside -More 'VICTORY_STORE_BESIDE=1,VICTORY_COPY_BESIDE=1'
#   .\scripts\measure-openvice.ps1 -AnalyzeOnly '<VICTORY_HOME>\logs\victory-nvidia-<date>.log'
#
# What a run does: the base's launcher (play-foxhound.ps1) starts the title with the speed profile's switches,
# DLSS Performance and, by default, the diagnostics build (target\diag; the launcher builds it if it is missing),
# with VICTORY_REFRESH_KINDS=1. Simulated Enter presses (VICTORY_KEYS) pass the start screen: with a save in
# VICTORY_HOME\data the title goes on to the world by itself. A watcher closes the title after -WorldLines
# five-second lines in the world (500 draws or more a frame), or at once on a lost device, with less than 2 GB
# of free memory, or after -TimeoutMin minutes. Nobody needs to be at the PC. It does start the game: run it
# only with the agreement of the PC's owner (CLAUDE.md).
#
# The summary (medians of the world's lines) is printed and written to VICTORY_HOME\measures. It holds numbers
# only, no game data: it may be posted in an issue or a pull request.
param(
    [string]$Exe,
    [string]$Label = 'run',
    [ValidateSet('diag', 'release')][string]$Build = 'diag',
    [string]$Dlss = 'performance',
    # Further switches: 'VICTORY_A=1,VICTORY_B=2'.
    [string]$More = '',
    [int]$WorldLines = 36,
    [int]$TimeoutMin = 25,
    [string]$AnalyzeOnly = ''
)
$ErrorActionPreference = 'Stop'

function Get-Median([double[]]$Values) {
    if (-not $Values -or $Values.Count -eq 0) { return $null }
    $s = $Values | Sort-Object
    return $s[[int][math]::Floor(($s.Count - 1) / 2)]
}

function Get-Summary([string]$Log) {
    $lines = Get-Content -LiteralPath $Log
    $frame = 'victory_gpu::host: ([\d.]+) fps, ([\d.]+) ms/frame \(([\d.]+) preparing: copies ([\d.]+) ms [\d.]+ MB, textures ([\d.]+) ms [\d.]+ MB; ([\d.]+) on the GPU; [^)]*\), (\d+) draws/frame'
    $guards = 'all threads: (\d+) kernel askings over ([\d.]+) MB \(([\d.]+) ms.*? ([\d.]+) ms waiting for the guards, ([\d.]+) ms changing protections'
    $kinds = 'write-combined: [\d.]+ refreshes, [\d.]+ copied ([\d.]+) MB in ([\d.]+) ms.*other: ([\d.]+) refreshes, ([\d.]+) copied ([\d.]+) MB in ([\d.]+) ms'
    $world = @(); $firstWorld = $null
    foreach ($l in $lines) {
        $m = [regex]::Match($l, $frame)
        if ($m.Success -and [int]$m.Groups[7].Value -ge 500) {
            if (-not $firstWorld) { $firstWorld = $l.Substring(0, [math]::Min(27, $l.Length)) }
            $world += , @($m.Groups[1..7] | ForEach-Object { [double]$_.Value })
        }
    }
    $g = @(); $k = @()
    if ($firstWorld) {
        foreach ($l in $lines) {
            if ($l.Length -lt 27 -or $l.Substring(0, 27) -lt $firstWorld) { continue }
            $m = [regex]::Match($l, $guards); if ($m.Success) { $g += , @($m.Groups[1..5] | ForEach-Object { [double]$_.Value }) }
            $m = [regex]::Match($l, $kinds); if ($m.Success) { $k += , @($m.Groups[1..6] | ForEach-Object { [double]$_.Value }) }
        }
    }
    $col = { param($rows, $i) [double[]]@($rows | ForEach-Object { $_[$i] }) }
    $out = @()
    $out += "log: $(Split-Path -Leaf $Log)"
    $out += "world lines (5 s, >= 500 draws): $($world.Count)"
    if ($world.Count) {
        $out += ('fps {0} | ms/frame {1} | preparing {2} (copies {3}, textures {4}) | GPU {5} | draws {6}   (medians; fps min {7} max {8})' -f `
            (Get-Median (& $col $world 0)), (Get-Median (& $col $world 1)), (Get-Median (& $col $world 2)), (Get-Median (& $col $world 3)), `
            (Get-Median (& $col $world 4)), (Get-Median (& $col $world 5)), (Get-Median (& $col $world 6)), `
            ((& $col $world 0) | Measure-Object -Minimum).Minimum, ((& $col $world 0) | Measure-Object -Maximum).Maximum)
    }
    if ($g.Count) {
        $out += ('guards, all threads, per frame: {0} ms waiting for the guards, {1} ms changing protections; {2} kernel askings over {3} MB in {4} ms   (medians of {5})' -f `
            (Get-Median (& $col $g 3)), (Get-Median (& $col $g 4)), (Get-Median (& $col $g 0)), (Get-Median (& $col $g 1)), (Get-Median (& $col $g 2)), $g.Count)
    }
    if ($k.Count) {
        $out += ('refreshes by memory kind, per frame: write-combined {0} MB in {1} ms; other {2} refreshes, {3} copied, {4} MB in {5} ms   (medians of {6})' -f `
            (Get-Median (& $col $k 0)), (Get-Median (& $col $k 1)), (Get-Median (& $col $k 2)), (Get-Median (& $col $k 3)), (Get-Median (& $col $k 4)), (Get-Median (& $col $k 5)), $k.Count)
    }
    return $out
}

if ($AnalyzeOnly) { Get-Summary $AnalyzeOnly; return }

if (-not $env:VICTORY_HOME) { $env:VICTORY_HOME = Join-Path $env:LOCALAPPDATA 'victory' }
if (-not $Exe -and $env:VICTORY_GAME_DIR) { $Exe = Join-Path $env:VICTORY_GAME_DIR 'game_scarlett_master.exe' }
if (-not $Exe -or -not (Test-Path -LiteralPath $Exe)) { throw 'Give -Exe (your own copy''s game_scarlett_master.exe) or set VICTORY_GAME_DIR.' }
$logs = Join-Path $env:VICTORY_HOME 'logs'
$before = @(Get-ChildItem $logs -Filter 'victory-nvidia-*.log' -ErrorAction SilentlyContinue | ForEach-Object FullName)

$switches = [ordered]@{ VICTORY_TREE_FIX = '1'; VICTORY_NATIVE_SIZE = '2560x1440'; VICTORY_REFRESH_KINDS = '1' }
$switches.VICTORY_KEYS = (15..75 | Where-Object { $_ % 5 -eq 0 } | ForEach-Object { "${_}:Enter" }) -join ','
# A value may hold commas (VICTORY_FAULT_BOOK_AT=150,200,250): a piece that does not start a new
# VICTORY_ name goes on the value before it.
$last = $null
foreach ($piece in ($More -split ',')) {
    if ($piece -match '^\s*(VICTORY_[A-Z0-9_]+)\s*=(.*)$') {
        $last = $Matches[1]; $switches[$last] = $Matches[2].Trim()
    } elseif ($last -and $piece.Trim()) {
        $switches[$last] = $switches[$last] + ',' + $piece.Trim()
    }
}
$q = { param($s) "'" + ($s -replace "'", "''") + "'" }
$table = ($switches.GetEnumerator() | ForEach-Object { "$($_.Key)=$(& $q $_.Value)" }) -join '; '
$cmd = "& $(& $q (Join-Path $PSScriptRoot 'play-foxhound.ps1')) -Exe $(& $q $Exe) -Build $Build -Dlss $Dlss " +
       "-NoMenu -Preload -NoPreloadWindow -More @{ $table }"
Write-Host "Starting the game (watcher on: $WorldLines world lines, $TimeoutMin min at most)."
$launcher = Start-Process powershell.exe -PassThru -WindowStyle Hidden -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', $cmd)
$began = Get-Date; $why = 'time limit'; $log = $null
while (((Get-Date) - $began).TotalMinutes -lt $TimeoutMin) {
    Start-Sleep -Seconds 5
    if (-not $log) {
        $log = Get-ChildItem $logs -Filter 'victory-nvidia-*.log' -ErrorAction SilentlyContinue |
            Where-Object { $before -notcontains $_.FullName } | Sort-Object LastWriteTime -Descending |
            Select-Object -First 1 -ExpandProperty FullName
    }
    if ($launcher.HasExited) { $why = 'the title ended by itself'; break }
    if ($log) {
        $text = Get-Content -LiteralPath $log -Raw -ErrorAction SilentlyContinue
        if ($text -match 'DEVICE_REMOVED|device (was )?removed|0x887A000[1-7]') { $why = 'device lost'; break }
        $n = ([regex]::Matches($text, ', (\d+) draws/frame') | Where-Object { [int]$_.Groups[1].Value -ge 500 }).Count
        if ($n -ge $WorldLines) { $why = "$n world lines"; break }
    }
    $free = (Get-CimInstance Win32_OperatingSystem).FreePhysicalMemory / 1MB
    if ($free -lt 2) { $why = ('low free memory ({0:N1} GB)' -f $free); break }
}
# The title may ignore its window being closed: it is ended after 30 s.
Get-Process -Name victory -ErrorAction SilentlyContinue | ForEach-Object { [void]$_.CloseMainWindow() }
$t = Get-Date
while ((Get-Process -Name victory -ErrorAction SilentlyContinue) -and ((Get-Date) - $t).TotalSeconds -lt 30) { Start-Sleep 1 }
Get-Process -Name victory -ErrorAction SilentlyContinue | Stop-Process -Force

$summary = @("label: $Label", "build: $Build, DLSS $Dlss, switches: $(($switches.Keys | Where-Object { $_ -ne 'VICTORY_KEYS' } | ForEach-Object { "$_=$($switches[$_])" }) -join ' ')",
             "stopped: $why after $([math]::Round(((Get-Date) - $began).TotalMinutes, 1)) min")
if ($log) { $summary += Get-Summary $log } else { $summary += 'no log was found' }
$dir = Join-Path $env:VICTORY_HOME 'measures'; New-Item -ItemType Directory -Force $dir | Out-Null
$file = Join-Path $dir ('{0}-{1:yyyyMMdd-HHmmss}.txt' -f $Label, (Get-Date))
$summary | Out-File -Encoding utf8 $file
$summary
Write-Host "Summary written to $file"
