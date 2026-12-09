# Writes dist/version.json for the desktop auto-updater (public hosting).
param(
  [string]$PubspecPath = "apps/client/pubspec.yaml",
  [string]$DistDir = "dist",
  [string]$MacInstallerPath = "",
  [string]$DownloadBaseUrl = $env:UPDATE_DOWNLOAD_BASE_URL,
  [bool]$ForceUpdate = ($env:FORCE_UPDATE -eq 'true' -or $env:FORCE_UPDATE -eq 'True'),
  [int]$MinSupportedBuild = $(if ($env:MIN_SUPPORTED_BUILD) { [int]$env:MIN_SUPPORTED_BUILD } else { 1 })
)

$ErrorActionPreference = "Stop"

if (-not $DownloadBaseUrl) {
  Write-Error "UPDATE_DOWNLOAD_BASE_URL is required"
}

$manifestUrlEnv = $env:UPDATE_MANIFEST_URL
if ($manifestUrlEnv) {
  $mHost = ([Uri]$manifestUrlEnv).Host
  $dHost = ([Uri]$DownloadBaseUrl.TrimEnd('/')).Host
  if ($mHost -ne $dHost) {
    Write-Error "UPDATE_MANIFEST_URL host ($mHost) must match UPDATE_DOWNLOAD_BASE_URL host ($dHost)"
  }
}

$line = Select-String -Path $PubspecPath -Pattern '^version:' | Select-Object -First 1
if (-not $line) {
  Write-Error "Could not find version in $PubspecPath"
}

$raw = ($line.Line -replace 'version:\s*', '').Trim()
$parts = $raw.Split('+')
$version = $parts[0]
$build = if ($parts.Length -gt 1) { [int]$parts[1] } else { 1 }

if (-not $MacInstallerPath) {
  $MacInstallerPath = Join-Path $DistDir "BillingBaba-macOS-v$version.dmg"
}

$base = $DownloadBaseUrl.TrimEnd('/')
$installerName = "BillingBabaSetup-v$version.exe"
$installerPath = Join-Path $DistDir $installerName

if (-not (Test-Path $installerPath)) {
  Write-Error "Installer not found at $installerPath"
}

$sha256 = (Get-FileHash -Path $installerPath -Algorithm SHA256).Hash.ToLower()

$notesPath = "docs/release-notes/$version.md"
$releaseNotes = "Bug fixes and improvements"
if (Test-Path $notesPath) {
  $releaseNotes = Get-Content -Path $notesPath -Raw -Encoding utf8
}

$manifest = [ordered]@{
  latest_version = $version
  latest_build = $build
  min_supported_build = $MinSupportedBuild
  installer_url = "$base/$installerName"
  sha256 = $sha256
  release_notes = $releaseNotes.Trim()
  force_update = $ForceUpdate
  published_at = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
}

if (Test-Path $MacInstallerPath) {
  # A UDIF disk image ends with a 512-byte trailer starting with "koly".
  # Rejects e.g. a ZIP renamed to .dmg, which macOS reports as corrupted.
  $stream = [System.IO.File]::OpenRead((Resolve-Path $MacInstallerPath).Path)
  try {
    $magic = New-Object byte[] 4
    if ($stream.Length -ge 512) {
      $null = $stream.Seek(-512, [System.IO.SeekOrigin]::End)
      $null = $stream.Read($magic, 0, 4)
    }
  } finally {
    $stream.Dispose()
  }
  if ([System.Text.Encoding]::ASCII.GetString($magic) -ne "koly") {
    Write-Error "Not a valid disk image: $MacInstallerPath (build it with scripts/package-macos-dmg.sh)"
  }

  $macName = Split-Path $MacInstallerPath -Leaf
  $manifest.mac_installer_url = "$base/$macName"
  $manifest.mac_sha256 = (Get-FileHash -Path $MacInstallerPath -Algorithm SHA256).Hash.ToLower()
} else {
  # No Mac build for this release. Keep the Mac download the live manifest already
  # offers, so a Windows-only publish does not remove the website's Mac link.
  if ($manifestUrlEnv) {
    try {
      $prev = Invoke-RestMethod -Uri $manifestUrlEnv -TimeoutSec 15
      if ($prev.mac_installer_url -and $prev.mac_sha256) {
        $manifest.mac_installer_url = [string]$prev.mac_installer_url
        $manifest.mac_sha256 = [string]$prev.mac_sha256
        Write-Warning "::warning::No macOS DMG for v$version; kept previous Mac download $($prev.mac_installer_url)"
      }
    } catch {
      Write-Warning "::warning::No macOS DMG for v$version and previous manifest unavailable: $($_.Exception.Message)"
    }
  }
}

$outPath = Join-Path $DistDir "version.json"
$manifest | ConvertTo-Json -Depth 5 | Set-Content -Path $outPath -Encoding utf8
Write-Host "Wrote $outPath"
