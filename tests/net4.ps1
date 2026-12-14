# 4-player lockstep test: the host plus 3 joiners, each a separate headless Godot
# process on this PC. All four must end with the same world hash as the offline run.
#   powershell -ExecutionPolicy Bypass -File tests\net4.ps1 [-Godot path\to\godot_console.exe]
#   -Lag 100 makes the host pretend every ping is 100 ms longer, so the adaptive
#   input delay goes up (ceil(rtt / 16.7) + 2, clamped to 4..10 ticks).
param(
    [string]$Godot = "godot_console.exe",
    [int]$Lag = 100
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not (Get-Command $Godot -ErrorAction SilentlyContinue)) {
    $Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe"
}
$logs = Join-Path ([System.IO.Path]::GetTempPath()) "echoloop_net4"
New-Item -ItemType Directory -Force $logs | Out-Null
$test = "res://tests/net_test.gd"

function Start-Copy([string]$name, [string[]]$extra) {
    $out = Join-Path $logs "$name.txt"
    $argv = @("--headless", "--path", "`"$root`"", "--script", $test, "--") + $extra
    return Start-Process -FilePath $Godot -ArgumentList $argv -NoNewWindow -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError (Join-Path $logs "$name.err")
}

$procs = @()
$procs += Start-Copy "host" @("host", "4", "$Lag")
Start-Sleep -Seconds 2
foreach ($i in 1..3) {
    $procs += Start-Copy "join$i" @("join", "4")
    Start-Sleep -Milliseconds 400
}
$procs | Wait-Process -Timeout 300 -ErrorAction SilentlyContinue
$procs | Where-Object { -not $_.HasExited } | Stop-Process -Force

$pass = 0
foreach ($name in @("host", "join1", "join2", "join3")) {
    $lines = Get-Content (Join-Path $logs "$name.txt") | Where-Object { $_ -match "^(OFFLINE|ONLINE|NET )|seat |PLAYING" }
    Write-Output "== $name"
    $lines | ForEach-Object { Write-Output "   $_" }
    if ($lines -match "^NET .* PASS$") { $pass++ }
}
if ($pass -eq 4) {
    Write-Output "NET4 PASS (4/4 copies match the offline run)"
    exit 0
}
Write-Output "NET4 FAIL ($pass/4 passed; logs in $logs)"
exit 1
