# Reconnect test: a host and 2 joiners (crew 3), each a separate headless Godot process.
# Seat C's process kills itself mid-loop 2 (no goodbye packet: a crash or a dead Wi-Fi) after
# writing its rejoin key; this script starts it again with that key. The host must hold the
# seat, the new copy must get back into seat C mid-loop, catch up and take its lane back, and
# all three must end with the offline run's result and world hash (see tests/net_test.gd).
#   powershell -ExecutionPolicy Bypass -File tests\net_reconnect.ps1 [-Godot path\to\godot_console.exe] [-DieAt 300]
param(
    [string]$Godot = "godot_console.exe",
    [int]$DieAt = 300
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
& (Join-Path $root "tools/eos_guard.ps1")
if (-not (Get-Command $Godot -ErrorAction SilentlyContinue)) {
    $Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe"
}
$logs = Join-Path ([System.IO.Path]::GetTempPath()) "echoloop_net_reconnect"
New-Item -ItemType Directory -Force $logs | Out-Null
$keyFile = Join-Path $logs "key.txt"
Remove-Item $keyFile -ErrorAction SilentlyContinue
$test = "res://tests/net_test.gd"

function Start-Copy([string]$name, [string[]]$extra) {
    $out = Join-Path $logs "$name.txt"
    $argv = @("--headless", "--path", "`"$root`"", "--script", $test, "--") + $extra + @("--no-save")
    $p = Start-Process -FilePath $Godot -ArgumentList $argv -NoNewWindow -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError (Join-Path $logs "$name.err")
    try { $p.PriorityClass = "BelowNormal" } catch {}
    return $p
}

$procs = @()
$procs += Start-Copy "host" @("host", "3", "0", "rejoin")
Start-Sleep -Seconds 2
$procs += Start-Copy "join1" @("join", "3", "0", "rejoin")
Start-Sleep -Milliseconds 400
$dying = Start-Copy "join2" @("join", "3", "0", "rejoin", "--die-at=$DieAt", "--key-file=$keyFile")
$t0 = Get-Date
while (-not $dying.HasExited -and ((Get-Date) - $t0).TotalSeconds -lt 150) { Start-Sleep -Milliseconds 200 }
if (-not $dying.HasExited) { $dying | Stop-Process -Force }
$key = if (Test-Path $keyFile) { (Get-Content $keyFile -Raw).Trim() } else { "" }
if ($key -eq "" -or $key -eq "0") {
    $procs | Where-Object { -not $_.HasExited } | Stop-Process -Force
    Write-Output "NET RECONNECT FAIL (seat C never wrote its rejoin key; logs in $logs)"
    exit 1
}
Write-Output "seat C died; restarting it with its rejoin key"
$procs += Start-Copy "join2b" @("join", "3", "0", "rejoin", "--rejoin-key=$key")
$procs | Wait-Process -Timeout 240 -ErrorAction SilentlyContinue
$procs | Where-Object { -not $_.HasExited } | Stop-Process -Force

$pass = 0
$finals = @()
foreach ($name in @("host", "join1", "join2", "join2b")) {
    $lines = Get-Content (Join-Path $logs "$name.txt") | Where-Object { $_ -match "^(OFFLINE|ONLINE|NET |DIE)|seat |HOLD|REJOINED|HASHES|back |SCRIPT ERROR" }
    Write-Output "== $name"
    $lines | ForEach-Object { Write-Output "   $_" }
    if ($name -ne "join2" -and ($lines -match "^NET .* PASS$")) { $pass++; $finals += ($lines -match "^ONLINE") -replace "  desync.*", "" }
    if ($name -eq "join2" -and ($lines -match "^DIE")) { $pass++ }
}
if ($pass -eq 4 -and ($finals | Select-Object -Unique).Count -eq 1) {
    Write-Output "NET RECONNECT PASS (seat C crashed mid-loop, came back into its seat and caught up; 3/3 copies match the offline run)"
    exit 0
}
Write-Output "NET RECONNECT FAIL ($pass/4; logs in $logs)"
exit 1
