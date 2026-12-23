# Keeps the Epic Online Services GDExtension out of the engine's extension list when its binaries
# are not in this checkout (bin/ is gitignored: a fresh clone, a worktree, CI). Without this every
# launch logs 3 ERRORs ("GDExtension dynamic library not found ...") that hide real errors in
# test logs. Room codes stay off either way (RoomCode.available() checks for the plugin).
# When the binaries are present, the entry is put back. The editor / `--import` rewrites the
# list, so test runners call this after importing:
#   powershell -File tools\eos_guard.ps1
$root = Split-Path -Parent $PSScriptRoot
$ext = "res://addons/epic-online-services-godot/eosg.gdextension"
$list = Join-Path $root ".godot/extension_list.cfg"
$dll = Join-Path $root "addons/epic-online-services-godot/bin/windows/libeosg.windows.template_debug.dev.x86_64.dll"
if (-not (Test-Path (Join-Path $root ".godot"))) { exit 0 }
$lines = @()
if (Test-Path $list) { $lines = @(Get-Content $list | Where-Object { $_.Trim() -ne "" }) }
if (Test-Path $dll) {
    if ($lines -notcontains $ext) { $lines += $ext }
} else {
    $lines = @($lines | Where-Object { $_ -ne $ext })
}
if ($lines.Count -eq 0) {
    if (Test-Path $list) { Remove-Item $list -Force }
} else {
    [System.IO.File]::WriteAllText($list, (($lines -join "`n") + "`n"))
}
exit 0
