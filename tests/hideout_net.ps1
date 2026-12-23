# Walkable hideout over a real connection (local only, 127.0.0.1): a host and a client,
# each a separate headless Godot process. The client walks round the Print Shop; the host
# must see its egg arrive and follow it. See tests/hideout_net.gd.
#   powershell -ExecutionPolicy Bypass -File tests\hideout_net.ps1 [-Godot path\to\godot_console.exe]
param(
    [string]$Godot = "godot_console.exe"
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not (Get-Command $Godot -ErrorAction SilentlyContinue)) {
    $Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe"
}
$port = 0
foreach ($p in (1..40 | ForEach-Object { Get-Random -Minimum 29000 -Maximum 31000 })) {
    try { $u = New-Object System.Net.Sockets.UdpClient($p); $u.Close(); $port = $p; break } catch {}
}
if ($port -eq 0) { $port = 24681 }
$logs = Join-Path ([System.IO.Path]::GetTempPath()) "echoloop_hideout_net_$port"
New-Item -ItemType Directory -Force $logs | Out-Null

function Start-Copy([string]$name) {
    $argv = @("--headless", "--path", "`"$root`"", "--script", "res://tests/hideout_net.gd", "--", $name, "--no-save", "--port=$port")
    return Start-Process -FilePath $Godot -ArgumentList $argv -NoNewWindow -PassThru `
        -RedirectStandardOutput (Join-Path $logs "$name.txt") -RedirectStandardError (Join-Path $logs "$name.err")
}

$procs = @()
$procs += Start-Copy "host"
Start-Sleep -Seconds 2
$procs += Start-Copy "join"
$procs | Wait-Process -Timeout 120 -ErrorAction SilentlyContinue
$procs | Where-Object { -not $_.HasExited } | Stop-Process -Force

$pass = 0
foreach ($name in @("host", "join")) {
    $lines = Get-Content (Join-Path $logs "$name.txt") | Where-Object { $_ -match "^HWNET|SCRIPT ERROR" }
    Write-Output "== $name"
    $lines | ForEach-Object { Write-Output "  $_" }
    if ($lines -match "HWNET $name PASS") { $pass++ }
}
if ($pass -eq 2) { Write-Output "HIDEOUT NET PASS"; exit 0 }
Write-Output "HIDEOUT NET FAIL (logs in $logs)"
exit 1
