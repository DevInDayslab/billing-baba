# Publishes the notarized macOS DMG and adds it to the live version.json.
# Runs after the Windows publish, so it only patches the mac_* fields of the
# manifest that is already live and never touches the Windows entries.
param(
  [string]$DistDir = "dist",
  [string]$Version = $env:APP_VERSION,
  [switch]$DryRun
)

$ErrorActionPreference = "Stop"

function Require-Env([string]$Name) {
  $value = [Environment]::GetEnvironmentVariable($Name)
  if ([string]::IsNullOrWhiteSpace($value)) {
    Write-Error "Missing required environment variable or secret: $Name"
  }
  return $value.Trim()
}

function Invoke-AwsCli {
  param([Parameter(ValueFromRemainingArguments = $true)][string[]]$AwsArgs)
  & aws @AwsArgs
  if ($LASTEXITCODE -ne 0) {
    throw "AWS CLI failed (exit $LASTEXITCODE): aws $($AwsArgs -join ' ')"
  }
}

if (-not $Version) { Write-Error "APP_VERSION is required" }

$dmgName = "BillingBaba-macOS-v$Version.dmg"
$dmgPath = Join-Path $DistDir $dmgName
if (-not (Test-Path $dmgPath)) { Write-Error "Missing artifact: $dmgPath" }

# A UDIF disk image ends with a 512-byte trailer starting with "koly".
$stream = [System.IO.File]::OpenRead((Resolve-Path $dmgPath).Path)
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
  Write-Error "Not a valid disk image: $dmgPath"
}

$manifestUrl = Require-Env "UPDATE_MANIFEST_URL"
$downloadBase = (Require-Env "UPDATE_DOWNLOAD_BASE_URL").TrimEnd('/')
if (([Uri]$manifestUrl).Host -ne ([Uri]$downloadBase).Host) {
  Write-Error "UPDATE_MANIFEST_URL and UPDATE_DOWNLOAD_BASE_URL hosts must match"
}

$bucket = Require-Env "UPDATE_S3_BUCKET"
$env:AWS_ACCESS_KEY_ID = Require-Env "UPDATE_S3_ACCESS_KEY_ID"
$env:AWS_SECRET_ACCESS_KEY = Require-Env "UPDATE_S3_SECRET_ACCESS_KEY"
$env:AWS_DEFAULT_REGION = "auto"
# AWS CLI 2.22+ checksum headers break Railway/Tigris signing; Railway uses path-style.
$env:AWS_REQUEST_CHECKSUM_CALCULATION = "when_required"
$env:AWS_RESPONSE_CHECKSUM_VALIDATION = "when_required"
$env:AWS_S3_ADDRESSING_STYLE = "path"

$prefix = [Environment]::GetEnvironmentVariable("UPDATE_S3_PATH_PREFIX")
if ([string]::IsNullOrWhiteSpace($prefix)) { $prefix = "updates/windows" }
$prefix = $prefix.Trim().Trim('/')
$endpoint = [Environment]::GetEnvironmentVariable("UPDATE_S3_ENDPOINT")
$s3Args = @()
if ($endpoint) { $s3Args += @("--endpoint-url", $endpoint.Trim().TrimEnd('/')) }

$dmgKey = "$prefix/$dmgName"
$manifestKey = "$prefix/version.json"
$sha256 = (Get-FileHash -Path $dmgPath -Algorithm SHA256).Hash.ToLower()

# Read the live manifest first: if a newer release already replaced it, do not
# attach this (older) DMG to it.
$tmp = Join-Path ([System.IO.Path]::GetTempPath()) ("bb-mac-" + [Guid]::NewGuid().ToString("n"))
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
try {
  $livePath = Join-Path $tmp "version.json"
  Invoke-AwsCli s3 cp "s3://$bucket/$manifestKey" $livePath @s3Args
  $manifest = Get-Content -Path $livePath -Raw -Encoding utf8 | ConvertFrom-Json
  if ([string]$manifest.latest_version -ne $Version) {
    Write-Warning "::warning::Live manifest is v$($manifest.latest_version), not v$Version; leaving the Mac download unchanged."
    exit 0
  }

  if ($DryRun) {
    Write-Host "[DryRun] Would upload s3://$bucket/$dmgKey and add mac entries to $manifestKey"
    exit 0
  }

  Write-Host "Uploading DMG to s3://$bucket/$dmgKey"
  Invoke-AwsCli s3 cp $dmgPath "s3://$bucket/$dmgKey" @s3Args `
    --cache-control "public, max-age=31536000, immutable" `
    --content-type "application/x-apple-diskimage"

  $manifest | Add-Member -NotePropertyName mac_installer_url -NotePropertyValue "$downloadBase/$dmgName" -Force
  $manifest | Add-Member -NotePropertyName mac_sha256 -NotePropertyValue $sha256 -Force
  $newPath = Join-Path $tmp "version.new.json"
  $manifest | ConvertTo-Json -Depth 5 | Set-Content -Path $newPath -Encoding utf8

  Write-Host "Updating s3://$bucket/$manifestKey (mac entries only)"
  Invoke-AwsCli s3 cp $newPath "s3://$bucket/$manifestKey" @s3Args `
    --cache-control "no-cache, max-age=0" `
    --content-type "application/json"
} finally {
  Remove-Item -Recurse -Force -Path $tmp -ErrorAction SilentlyContinue
}
