<#
.SYNOPSIS
  Builds build\EchoLoop.exe (single file) and publishes it as a GitHub Release.

.DESCRIPTION
  Needs the GitHub CLI logged in once:  gh auth login
  The exe is not code-signed, so Windows shows "Windows protected your PC" on first run
  (players click "More info" > "Run anyway"). The Microsoft Store build has no warning.

.EXAMPLE
  .\packaging\release_github.ps1                    # version from project.godot
  .\packaging\release_github.ps1 -Draft             # create as a draft to review first
#>
param(
    [string]$Version = "",          # default: project.godot application/config/version
    [string]$Godot = "",
    [string]$NotesFile = "",        # default: a generated notes file
    [switch]$Draft
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Build = Join-Path $Root "build"
$Exe = Join-Path $Build "EchoLoop.exe"

if (-not $Version) {
    $m = Select-String -Path (Join-Path $Root "project.godot") -Pattern '^config/version="([^"]+)"'
    if (-not $m) { throw "No config/version in project.godot; pass -Version." }
    $Version = $m.Matches[0].Groups[1].Value
}
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) { throw "GitHub CLI (gh) not found: winget install GitHub.cli" }
gh auth status *> $null
if ($LASTEXITCODE -ne 0) { throw "Not logged in to GitHub. Run: gh auth login" }

# build
New-Item -ItemType Directory -Force $Build | Out-Null
if (-not (Test-Path (Join-Path $Build ".gdignore"))) { New-Item -ItemType File (Join-Path $Build ".gdignore") | Out-Null }
if (-not $Godot) {
    $Godot = (Get-Command godot_console.exe, godot.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    if (-not $Godot) { $Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe" }
}
# no --headless: the shader baker (export_presets.cfg) needs a GPU to precompile shaders
& $Godot --path $Root --export-release "Windows Desktop" $Exe
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $Exe)) { throw "Godot export failed." }
$mb = [math]::Round((Get-Item $Exe).Length / 1MB, 1)
$sha = (Get-FileHash $Exe -Algorithm SHA256).Hash

if (-not $NotesFile) {
    $NotesFile = Join-Path $Build "release_notes.md"
    @"
## Echo Loop $Version

**Download:** ``EchoLoop.exe`` below ($mb MB, Windows 10/11, 64-bit). No install: just run it.

- Windows may show **"Windows protected your PC"** because this download isn't code-signed.
  Click **More info** > **Run anyway**. (The Microsoft Store version has no warning.)
- Online play: the first time you **host**, Windows Firewall may ask to allow Echo Loop.
  Allow it on private networks (the host uses UDP port 24680).

SHA-256: ``$sha``
"@ | Set-Content -Path $NotesFile -Encoding utf8
}

$ghArgs = @("release", "create", "v$Version", $Exe, "--title", "Echo Loop $Version", "--notes-file", $NotesFile)
if ($Draft) { $ghArgs += "--draft" }
gh @ghArgs
if ($LASTEXITCODE -ne 0) { throw "gh release create failed." }
