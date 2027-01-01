# The Rush from the crew lobby on, two headless copies with real keys (tests/rush_lobby_net_test.gd).
#   powershell -ExecutionPolicy Bypass -File tests\rush_lobby_net.ps1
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
$logs = Join-Path ([System.IO.Path]::GetTempPath()) "echoloop_rush_lobby"
New-Item -ItemType Directory -Force $logs | Out-Null
$test = "res://tests/rush_lobby_net_test.gd"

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
    Get-Content (Join-Path $logs "$name.txt") | Where-Object { $_ -match "^FLOW|SCRIPT ERROR|ERROR:.*net" } | ForEach-Object { Write-Output "   $_" }
}

$pass = 0
Remove-Item (Join-Path $logs "*.txt") -ErrorAction SilentlyContinue
$h = Start-Copy "host" @("host", "$Port")
Start-Sleep -Seconds 2
$j = Start-Copy "join" @("join", "$Port")
@($h, $j) | Wait-Process -Timeout 150 -ErrorAction SilentlyContinue
@($h, $j) | Where-Object { -not $_.HasExited } | Stop-Process -Force
Show "host"
Show "join"
$all = @(Get-Content (Join-Path $logs "host.txt")) + @(Get-Content (Join-Path $logs "join.txt"))
$pass = @($all -match "^FLOW_DONE \w+ 0 failures").Count
$seeds = @($all -match "^FLOW_SEED" | Select-Object -Unique).Count
if ($pass -eq 2 -and $seeds -eq 1) { Write-Output "RUSH LOBBY PASS"; exit 0 }
Write-Output "RUSH LOBBY FAIL ($pass/2, $seeds seeds)"
exit 1
