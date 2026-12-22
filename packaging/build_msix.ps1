<#
.SYNOPSIS
  Builds the Microsoft Store package build\EchoLoop.msix (and optionally a self-signed
  build\EchoLoop-test.msix for installing on this PC).

.DESCRIPTION
  1. exports build\EchoLoop.exe with Godot ("Windows Desktop" preset)
  2. lays out build\msix_layout\ (exe + Assets + AppxManifest.xml with your identity)
  3. makepri  -> resources.pri (the scaled tile/logo assets)
  4. makeappx -> build\EchoLoop.msix   (UNSIGNED: upload this one to Partner Center;
                                        the Store signs it for you)
  5. -TestSign: self-signed test cert in CurrentUser\My + signtool -> build\EchoLoop-test.msix

  !!! IDENTITY: the defaults below are PLACEHOLDERS. For the Store, pass the values that
  !!! Partner Center shows under Product management > Product identity, e.g.
  !!!   .\packaging\build_msix.ps1 -IdentityName "12345YourName.EchoLoop" `
  !!!       -Publisher "CN=1A2B3C4D-5E6F-7A8B-9C0D-1E2F3A4B5C6D" `
  !!!       -PublisherDisplayName "Your Name"

.EXAMPLE
  .\packaging\build_msix.ps1 -TestSign          # local test build with placeholder identity
#>
param(
    # Package/Identity/Name from Partner Center (PLACEHOLDER default)
    [string]$IdentityName = "YourPublisher.EchoLoop",
    # Package/Identity/Publisher from Partner Center, starts with "CN=" (PLACEHOLDER default)
    [string]$Publisher = "CN=EchoLoopPlaceholderPublisher",
    # Package/Properties/PublisherDisplayName from Partner Center (PLACEHOLDER default)
    [string]$PublisherDisplayName = "Echo Loop Placeholder Publisher",
    # 4-part version; the Store needs the last part to be 0. Default: project.godot config/version + ".0"
    [string]$Version = "",
    # Godot executable (console build recommended)
    [string]$Godot = "",
    # Reuse the existing build\EchoLoop.exe instead of exporting again
    [switch]$SkipExport,
    # Also make build\EchoLoop-test.msix signed with a self-signed test certificate
    [switch]$TestSign
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Build = Join-Path $Root "build"
$Layout = Join-Path $Build "msix_layout"
$Src = Join-Path $PSScriptRoot "msix"

function Find-SdkTool([string]$name) {
    $hit = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\$name" -ErrorAction SilentlyContinue |
        Sort-Object { [version]($_.Directory.Parent.Name) } -Descending | Select-Object -First 1
    if (-not $hit) { throw "$name not found. Install the Windows 10/11 SDK (App packaging tools)." }
    return $hit.FullName
}

function Invoke-Tool([string]$exe, [string[]]$toolArgs) {
    & $exe @toolArgs
    if ($LASTEXITCODE -ne 0) { throw "$(Split-Path -Leaf $exe) failed with exit code $LASTEXITCODE" }
}

# ---- version
if (-not $Version) {
    $m = Select-String -Path (Join-Path $Root "project.godot") -Pattern '^config/version="([^"]+)"'
    if (-not $m) { throw "No config/version in project.godot; pass -Version." }
    $v = $m.Matches[0].Groups[1].Value
    $parts = @($v.Split('.'))
    while ($parts.Count -lt 3) { $parts += "0" }
    $Version = ($parts[0..2] -join '.') + ".0"
}
if ($Version -notmatch '^\d+\.\d+\.\d+\.\d+$') { throw "Version must look like 1.2.3.0 (got '$Version')." }
if ($Publisher -notmatch '^CN=') { throw "Publisher must start with 'CN=' (copy it from Partner Center)." }
if ($IdentityName -eq "YourPublisher.EchoLoop") {
    Write-Warning "Using PLACEHOLDER identity. Fine for a local test; for the Store pass -IdentityName/-Publisher/-PublisherDisplayName from Partner Center."
}
Write-Host "Echo Loop MSIX  version $Version  identity $IdentityName  publisher $Publisher"

# ---- 1. export the exe
New-Item -ItemType Directory -Force $Build | Out-Null
if (-not (Test-Path (Join-Path $Build ".gdignore"))) { New-Item -ItemType File (Join-Path $Build ".gdignore") | Out-Null }
$Exe = Join-Path $Build "EchoLoop.exe"
if (-not $SkipExport) {
    if (-not $Godot) {
        $Godot = (Get-Command godot_console.exe, godot.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
        if (-not $Godot) { $Godot = "$env:LOCALAPPDATA\Microsoft\WinGet\Links\godot_console.exe" }
    }
    Write-Host "Exporting with $Godot ..."
    # no --headless: the shader baker (export_presets.cfg) needs a GPU to precompile shaders
    & $Godot --path $Root --export-release "Windows Desktop" $Exe
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $Exe)) { throw "Godot export failed (are the 4.8 export templates installed?)" }
}
if (-not (Test-Path $Exe)) { throw "$Exe missing (run without -SkipExport)." }

# ---- 2. layout
if (Test-Path $Layout) { Remove-Item -Recurse -Force $Layout }
New-Item -ItemType Directory -Force (Join-Path $Layout "Assets") | Out-Null
Copy-Item $Exe $Layout
# GDExtension libraries Godot exports next to the exe (EOS plugin: libeosg, EOSSDK-Win64-Shipping, xaudio2_9redist)
Get-ChildItem (Split-Path $Exe) -Filter *.dll -ErrorAction SilentlyContinue | Copy-Item -Destination $Layout
# Room codes (Epic Online Services): the real credentials go in the package when present (gitignored,
# never in the repo). Without them the game runs with Direct IP only. See docs/EOS_PLAN.md.
$Creds = Join-Path $Root "eos_credentials.cfg"
if (Test-Path $Creds) { Copy-Item $Creds $Layout; Write-Host "Including eos_credentials.cfg (online room codes on)" }
else { Write-Warning "No eos_credentials.cfg: this package has no online room codes (Direct IP only)." }
Copy-Item (Join-Path $Src "Assets\*.png") (Join-Path $Layout "Assets")
$xml = Get-Content (Join-Path $Src "AppxManifest.xml") -Raw
$esc = { param($s) [System.Security.SecurityElement]::Escape($s) }
$xml = $xml.Replace("__IDENTITY_NAME__", (& $esc $IdentityName)).Replace("__PUBLISHER_DISPLAY_NAME__", (& $esc $PublisherDisplayName)).
    Replace("__PUBLISHER__", (& $esc $Publisher)).Replace("__VERSION__", $Version)
[IO.File]::WriteAllText((Join-Path $Layout "AppxManifest.xml"), $xml, (New-Object Text.UTF8Encoding($false)))

# ---- 3. resources.pri (lets Windows pick the right scale of each logo)
$makepri = Find-SdkTool "makepri.exe"
$priCfg = Join-Path $Build "priconfig.xml"
Invoke-Tool $makepri @("createconfig", "/cf", $priCfg, "/dq", "en-US", "/pv", "10.0.0", "/o")
# one package (no resource bundles): drop the auto-split so every scale lands in resources.pri
$cfg = Get-Content $priCfg -Raw
$cfg = [regex]::Replace($cfg, '(?s)<packaging>.*?</packaging>', '')
[IO.File]::WriteAllText($priCfg, $cfg, (New-Object Text.UTF8Encoding($false)))
Invoke-Tool $makepri @("new", "/pr", $Layout, "/cf", $priCfg, "/mn", (Join-Path $Layout "AppxManifest.xml"),
    "/of", (Join-Path $Layout "resources.pri"), "/o")

# ---- 4. pack
$makeappx = Find-SdkTool "makeappx.exe"
$Msix = Join-Path $Build "EchoLoop.msix"
Invoke-Tool $makeappx @("pack", "/o", "/d", $Layout, "/p", $Msix)
Write-Host "`nStore package (unsigned, upload this): $Msix" -ForegroundColor Green

# ---- 5. optional self-signed test copy
if ($TestSign) {
    $cert = Get-ChildItem Cert:\CurrentUser\My | Where-Object { $_.Subject -eq $Publisher -and $_.HasPrivateKey -and $_.NotAfter -gt (Get-Date) } |
        Select-Object -First 1
    if (-not $cert) {
        Write-Host "Creating self-signed test certificate '$Publisher' in Cert:\CurrentUser\My"
        $cert = New-SelfSignedCertificate -Type Custom -Subject $Publisher -KeyUsage DigitalSignature `
            -FriendlyName "Echo Loop MSIX local test" -CertStoreLocation "Cert:\CurrentUser\My" `
            -TextExtension @("2.5.29.37={text}1.3.6.1.5.5.7.3.3", "2.5.29.19={text}") -NotAfter (Get-Date).AddYears(2)
    }
    $cer = Join-Path $Build "EchoLoop-test.cer"
    Export-Certificate -Cert $cert -FilePath $cer -Force | Out-Null      # public part only
    $TestMsix = Join-Path $Build "EchoLoop-test.msix"
    Copy-Item $Msix $TestMsix -Force
    $signtool = Find-SdkTool "signtool.exe"
    Invoke-Tool $signtool @("sign", "/fd", "SHA256", "/sha1", $cert.Thumbprint, "/s", "My", $TestMsix)
    Write-Host "Test package (self-signed): $TestMsix" -ForegroundColor Green
    Write-Host "Test certificate (public):  $cer   - see docs/RELEASING.md 'Test the package on your PC'"
}
