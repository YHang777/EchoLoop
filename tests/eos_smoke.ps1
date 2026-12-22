# Room-code smoke test over Epic Online Services (tests/eos_smoke.gd): a host and a joiner,
# each a headless Godot process, play the 2-player lockstep run through a room code.
# Without eos_credentials.cfg both copies print SKIP and it passes.
#   powershell -ExecutionPolicy Bypass -File tests\eos_smoke.ps1
#   -DevAuth localhost:4545   one PC: sign in with the EOS Dev Auth Tool as Player1 / Player2
#                             (two copies on one PC otherwise share a device id = one player)
param(
    [string]$Godot = "godot_console.exe",
    [string]$DevAuth = ""
)
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not (Get-Command $Godot -ErrorAction SilentlyContinue)) {
    $Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe"
}
$logs = Join-Path ([System.IO.Path]::GetTempPath()) ("echoloop_eos_" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force $logs | Out-Null
Remove-Item (Join-Path $env:TEMP "echoloop_eos_code.txt") -ErrorAction SilentlyContinue

function Start-Copy([string]$name, [string]$role, [string]$cred) {
    $argv = @("--headless", "--path", "`"$root`"", "--script", "res://tests/eos_smoke.gd", "--", $role, "--no-save")
    if ($DevAuth -ne "") { $argv += "--eos-devauth=$DevAuth/$cred" }
    return Start-Process -FilePath $Godot -ArgumentList $argv -NoNewWindow -PassThru `
        -RedirectStandardOutput (Join-Path $logs "$name.txt") -RedirectStandardError (Join-Path $logs "$name.err")
}

$h = Start-Copy "host" "host" "Player1"
Start-Sleep -Seconds 2
$j = Start-Copy "join" "join" "Player2"
$ok = $true
foreach ($p in @($h, $j)) {
    if (-not $p.WaitForExit(300000)) { $p.Kill(); $ok = $false }
}
foreach ($n in @("host", "join")) {
    $txt = Get-Content (Join-Path $logs "$n.txt") -Raw
    Write-Host "---- $n"
    Write-Host (($txt -split "`n" | Select-Object -Last 12) -join "`n")
    if ($txt -notmatch "PASS") { $ok = $false }
}
if ($ok) { Write-Host "EOS SMOKE: PASS"; exit 0 } else { Write-Host "EOS SMOKE: FAIL (logs in $logs)"; exit 1 }
