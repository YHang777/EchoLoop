# Runs tests/qa/qa_save_corrupt.gd with a throw-away user data dir (never the real save).
$godot = "C:/Users/User/AppData/Local/Microsoft/WinGet/Links/godot_console.exe"
$tmp = Join-Path $env:TEMP ("echoloop_qa_" + [guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force $tmp | Out-Null
$old = $env:APPDATA
$env:APPDATA = $tmp
try {
    & $godot --headless --path (Join-Path $PSScriptRoot "../..") --script res://tests/qa/qa_save_corrupt.gd
    $code = $LASTEXITCODE
} finally {
    $env:APPDATA = $old
    Remove-Item -Recurse -Force $tmp -ErrorAction SilentlyContinue
}
exit $code
