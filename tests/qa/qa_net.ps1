# Two headless copies on localhost for tests/qa/qa_net.gd. Usage: qa_net.ps1 -Scenario hostkill|clientkill|hostquit|dealjoin
param([string]$Scenario = "hostkill", [string]$Godot = "C:/Users/User/AppData/Local/Microsoft/WinGet/Links/godot_console.exe")
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
& (Join-Path $root "tools/eos_guard.ps1")
$logs = Join-Path ([System.IO.Path]::GetTempPath()) "echoloop_qa_net"
New-Item -ItemType Directory -Force $logs | Out-Null
function Start-Copy([string]$role) {
    $argv = @("--headless", "--path", "`"$root`"", "--script", "res://tests/qa/qa_net.gd", "--", $role, $Scenario, "--no-save")
    Start-Process -FilePath $Godot -ArgumentList $argv -NoNewWindow -PassThru `
        -RedirectStandardOutput (Join-Path $logs "$role.txt") -RedirectStandardError (Join-Path $logs "$role.err")
}
$h = Start-Copy "host"
Start-Sleep -Seconds 2
$j = Start-Copy "join"
$null = $h.WaitForExit(150000); $null = $j.WaitForExit(150000)
foreach ($p in @($h, $j)) { if (-not $p.HasExited) { $p.Kill() } }
$out = Get-Content (Join-Path $logs "host.txt"), (Join-Path $logs "join.txt")
$out | Select-String "QANET|SCRIPT ERROR|ERROR:"
$fails = @($out | Select-String "verdict=FAIL|SCRIPT ERROR").Count
if (@($out | Select-String "verdict=").Count -eq 0) { $fails++ ; Write-Output "no verdict" }
exit $fails
