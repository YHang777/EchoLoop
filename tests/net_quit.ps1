# Exit game online: two headless copies over ENet (tests/net_quit_test.gd).
#  1. the joiner quits (game.quit_game: Exit game / the window's X): the host frees its seat at
#     once (no 30 s hold) and the joiner's rejoin note is gone (no "Rejoin" offer next launch)
#  2. the host quits: the joiner sees "The host left", never "Reconnecting…"
#   powershell -ExecutionPolicy Bypass -File tests\net_quit.ps1 [-Godot path\to\godot_console.exe] [-Port 24680]
param(
    [string]$Godot = "godot_console.exe",
    [int]$Port = 24680
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
& (Join-Path $root "tools/eos_guard.ps1")
if (-not (Get-Command $Godot -ErrorAction SilentlyContinue)) {
    $Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe"
}
$logs = Join-Path ([System.IO.Path]::GetTempPath()) "echoloop_net_quit"
New-Item -ItemType Directory -Force $logs | Out-Null
$note = Join-Path $logs "rejoin.cfg"
$test = "res://tests/net_quit_test.gd"

function Start-Copy([string]$name, [string[]]$extra) {
    $out = Join-Path $logs "$name.txt"
    $argv = @("--headless", "--path", "`"$root`"", "--script", $test, "--") + $extra + @("--no-save")
    $p = Start-Process -FilePath $Godot -ArgumentList $argv -NoNewWindow -PassThru `
        -RedirectStandardOutput $out -RedirectStandardError (Join-Path $logs "$name.err")
    try { $p.PriorityClass = "BelowNormal" } catch {}
    return $p
}

function Show([string]$name) {
    Write-Output "== $name"
    Get-Content (Join-Path $logs "$name.txt") | Where-Object { $_ -match "^QUIT_|SCRIPT ERROR|ERROR:.*net" } | ForEach-Object { Write-Output "   $_" }
}

$pass = 0
# 1. the joiner quits
Remove-Item $note -ErrorAction SilentlyContinue
$h = Start-Copy "host1" @("host", "$Port", "join")
Start-Sleep -Seconds 2
$j = Start-Copy "join1" @("join", "$Port", "join", "--note=$note")
@($h, $j) | Wait-Process -Timeout 60 -ErrorAction SilentlyContinue
@($h, $j) | Where-Object { -not $_.HasExited } | Stop-Process -Force
Show "host1"
Show "join1"
$hl = Get-Content (Join-Path $logs "host1.txt")
$jl = Get-Content (Join-Path $logs "join1.txt")
if (($hl -match "^QUIT_SEAT_FREED True held=False") -and ($jl -match "^QUIT_NOTE_WRITTEN True") -and ($jl -match "^QUIT_JOIN_QUITS") -and -not (Test-Path $note)) {
    Write-Output "   ok: the seat was freed at once and the rejoin note is gone"
    $pass++
} else {
    Write-Output "   FAIL: joiner quit (note left: $(Test-Path $note))"
}
Start-Sleep -Seconds 1
# 2. the host quits
$h = Start-Copy "host2" @("host", "$Port", "host")
Start-Sleep -Seconds 2
$j = Start-Copy "join2" @("join", "$Port", "host")
@($h, $j) | Wait-Process -Timeout 60 -ErrorAction SilentlyContinue
@($h, $j) | Where-Object { -not $_.HasExited } | Stop-Process -Force
Show "host2"
Show "join2"
$jl = Get-Content (Join-Path $logs "join2.txt")
if ($jl -match "^QUIT_LEFT True reconnecting=False reason=The host left") {
    Write-Output "   ok: the crew saw The host left"
    $pass++
} else {
    Write-Output "   FAIL: host quit"
}
if ($pass -eq 2) {
    Write-Output "NET QUIT PASS (Exit game says goodbye: seat freed at once, no rejoin note; the host's quit reads The host left)"
    exit 0
}
Write-Output "NET QUIT FAIL ($pass/2; logs in $logs)"
exit 1
