# 4-player lockstep test: the host plus 3 joiners, each a separate headless Godot
# process on this PC. All four must end with the same world hash as the offline run.
#   powershell -ExecutionPolicy Bypass -File tests\net4.ps1 [-Godot path\to\godot_console.exe]
#   -Lag 100 makes the host pretend every ping is 100 ms longer, so the adaptive
#   input delay goes up (ceil(rtt / 16.7) + 2, clamped to 4..10 ticks).
param(
    [string]$Godot = "godot_console.exe",
    [int]$Lag = 100,
    [switch]$Drop,     # seat D disconnects at tick 600 of loop 1; A-C must stay in sync and finish
    [switch]$Late,     # seat D connects during loop 1, watches it (drop-in), is seated at the briefing and plays loop 2
    [switch]$Gen,      # play a dealt (generated) Pro job instead of heist 3 (combines with -Drop / -Late)
    [switch]$Heist,    # with -Rush: the heist without loops
    [switch]$Pvp,      # with -Rush: players guard
    [int]$Crew = 4,    # with -Rush: up to 6 copies
    [switch]$Rush,     # play the Rush: every seat drafts its own power (combines with -Drop / -Late)
    [switch]$Twist,    # a dealt Pro job with a heist twist in its seed (twists.gd): the guard pup...
    [string]$TwistKind = "dog"   # ...or "move" (the moving safe), or "cat" (the night cat)
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
& (Join-Path $root "tools/eos_guard.ps1")     # no EOS binaries here: keep its GDExtension errors out of the logs
if (-not (Get-Command $Godot -ErrorAction SilentlyContinue)) {
    $Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe"
}
$logs = Join-Path ([System.IO.Path]::GetTempPath()) "echoloop_net4$(if ($Rush) { "_rush" })"
New-Item -ItemType Directory -Force $logs | Out-Null
$test = "res://tests/net_test.gd"

function Start-Copy([string]$name, [string[]]$extra) {
    $out = Join-Path $logs "$name.txt"
    $argv = @("--headless", "--path", "`"$root`"", "--script", $test, "--") + $extra
    return Start-Process -FilePath $Godot -ArgumentList $argv -NoNewWindow -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError (Join-Path $logs "$name.err")
}

$procs = @()
$tail = if ($Drop) { @("drop") } elseif ($Late) { @("late") } else { @() }
$flags = if ($Rush) { @("rush") + $(if ($Pvp) { @("pvp") } else { @() }) + $(if ($Heist) { @("heist") } else { @() }) } elseif ($Twist) { @(if ($TwistKind -eq "move") { "twist_move" } elseif ($TwistKind -eq "cat") { "twist_cat" } else { "twist" }) } elseif ($Gen) { @("gen") } else { @() }
$mark = Join-Path $logs "loop1.flag"
Remove-Item $mark -ErrorAction SilentlyContinue
$env:NET4_MARK = $mark
$procs += Start-Copy "host" (@("host", "$Crew", "$Lag") + $tail + $flags)
Start-Sleep -Seconds 2
foreach ($i in 1..($Crew - 1)) {
    $mine = if ($Drop -and $i -eq 3) { @("600") } else { $tail }
    $when = if ($Late -and $i -eq 3) { @("arrive") } else { @() }    # D connects once loop 1 is running (the host leaves a mark)
    $procs += Start-Copy "join$i" (@("join", "$Crew", "0") + $mine + $flags + $when)
    Start-Sleep -Milliseconds 400
}
$procs | Wait-Process -Timeout 300 -ErrorAction SilentlyContinue
$procs | Where-Object { -not $_.HasExited } | Stop-Process -Force

$pass = 0
$finals = @()
foreach ($name in @("host") + (1..($Crew - 1) | ForEach-Object { "join$_" })) {
    $lines = Get-Content (Join-Path $logs "$name.txt") | Where-Object { $_ -match "^(OFFLINE|ONLINE|NET |QUIT)|seat |PLAYING|after the drop|WATCH|HASHES" }
    Write-Output "== $name"
    $lines | ForEach-Object { Write-Output "   $_" }
    if ($lines -match "^NET .* PASS$") { $pass++; $finals += ($lines -match "^ONLINE") -replace "  desync.*", "" }
    if ($Drop -and ($lines -match "^QUIT")) { $pass++ }
}
if ($Drop -and ($finals | Select-Object -Unique).Count -ne 1) {
    Write-Output "NET4 FAIL: the remaining copies ended differently"
    exit 1
}
if ($pass -eq $Crew) {
    if ($Drop) { Write-Output "NET4 DROP PASS (D left mid-loop; A-C finished in sync: $($finals[0]))" }
    elseif ($Late) { Write-Output "NET4 LATE PASS (D dropped in mid-loop 1, watched it exactly, took its seat at the next loop; 4/4 copies match the offline run)" }
    elseif ($Twist) { Write-Output "NET4 TWIST PASS ($TwistKind twist: 4/4 copies match the offline run)" }
    else { Write-Output "NET4 PASS ($pass/$Crew copies match the offline run)" }
    exit 0
}
Write-Output "NET4 FAIL ($pass/$Crew passed; logs in $logs)"
exit 1
