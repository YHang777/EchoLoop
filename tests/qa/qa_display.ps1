# GPU: runs tests/qa/qa_display.gd with a throw-away user dir whose settings.cfg asks for a 1x1 window.
param([string]$Resolution = "1x1", [string]$Godot = "C:/Users/User/AppData/Local/Microsoft/WinGet/Links/godot_console.exe")
$tmp = Join-Path $env:TEMP ("echoloop_qa_disp_" + [guid]::NewGuid().ToString("N").Substring(0, 8))
$ud = Join-Path $tmp "Godot/app_userdata/Echo Loop"
New-Item -ItemType Directory -Force $ud | Out-Null
Set-Content -Encoding ascii (Join-Path $ud "settings.cfg") "[settings]`nresolution=`"$Resolution`"`n"
$old = $env:APPDATA; $env:APPDATA = $tmp
try { & $Godot --path (Join-Path $PSScriptRoot "../..") --script res://tests/qa/qa_display.gd -- --no-safe-mode; $code = $LASTEXITCODE }
finally { $env:APPDATA = $old; Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue }
exit $code
