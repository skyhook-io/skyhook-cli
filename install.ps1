# Skyhook CLI Installer (Windows)
# Usage: irm https://get.skyhook.io/install.ps1 | iex
#
# Environment variables:
#   SKYHOOK_INSTALL_DIR - Override installation directory
#   SKYHOOK_VERSION     - Install specific version (default: latest)

$ErrorActionPreference = "Stop"

$GitHubOwner = "skyhook-io"
$GitHubRepo = "skyhook-cli"
$BinaryName = "skyhook.exe"

$DefaultInstallDir = Join-Path $env:LOCALAPPDATA "skyhook"
$InstallDir = if ($env:SKYHOOK_INSTALL_DIR) { $env:SKYHOOK_INSTALL_DIR } else { $DefaultInstallDir }

function Write-Info($msg) {
    Write-Host "==> " -NoNewline -ForegroundColor Blue
    Write-Host $msg
}

function Write-Ok($msg) {
    Write-Host "[OK] " -NoNewline -ForegroundColor Green
    Write-Host $msg
}

function Write-Warn($msg) {
    Write-Host "[!] " -NoNewline -ForegroundColor Yellow
    Write-Host $msg
}

function Write-Err($msg) {
    Write-Host "[X] " -NoNewline -ForegroundColor Red
    Write-Host $msg
}

function Get-LatestVersion {
    try {
        $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$GitHubOwner/$GitHubRepo/releases/latest" -UseBasicParsing
        return ($release.tag_name -replace '^v', '')
    } catch {
        Write-Err "Failed to fetch latest version: $_"
        exit 1
    }
}

function Get-Architecture {
    # Windows arm64 builds are currently not published (see goreleaser-skyhook-cli.yml),
    # so force amd64 regardless of host arch.
    return "amd64"
}

Write-Host ""
Write-Host "Skyhook CLI Installer" -ForegroundColor White

# Determine version
if ($env:SKYHOOK_VERSION) {
    $Version = $env:SKYHOOK_VERSION -replace '^v', ''
} else {
    Write-Info "Fetching latest version..."
    $Version = Get-LatestVersion
}

if (-not $Version) {
    Write-Err "Failed to determine version to install"
    exit 1
}

Write-Info "Installing skyhook v$Version"

$Arch = Get-Architecture

# Archive naming — matches goreleaser-skyhook-cli.yml:
#   name_template: "skyhook_v{{ .Version }}_{{ .Os }}_{{ .Arch }}"
$ArchiveName = "skyhook_v${Version}_windows_${Arch}.zip"
$DownloadUrl = "https://github.com/$GitHubOwner/$GitHubRepo/releases/download/$Version/$ArchiveName"

$TmpDir = Join-Path $env:TEMP "skyhook-install-$([guid]::NewGuid().ToString('N'))"
$ZipPath = Join-Path $TmpDir $ArchiveName
New-Item -ItemType Directory -Path $TmpDir -Force | Out-Null

try {
    Write-Info "Downloading from GitHub releases..."
    try {
        Invoke-WebRequest -Uri $DownloadUrl -OutFile $ZipPath -UseBasicParsing
    } catch {
        Write-Err "Failed to download $DownloadUrl"
        Write-Err "Please check if the release exists for Windows $Arch"
        exit 1
    }
    Write-Ok "Downloaded $ArchiveName"

    Write-Info "Extracting..."
    Expand-Archive -Path $ZipPath -DestinationPath $TmpDir -Force

    $BinaryPath = Get-ChildItem -Path $TmpDir -Filter $BinaryName -Recurse | Select-Object -First 1
    if (-not $BinaryPath) {
        Write-Err "Binary not found in archive"
        exit 1
    }

    if (-not (Test-Path $InstallDir)) {
        New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
    }

    Write-Info "Installing to $InstallDir..."
    Move-Item -Path $BinaryPath.FullName -Destination (Join-Path $InstallDir $BinaryName) -Force
    Write-Ok "Installed $BinaryName to $InstallDir"
} finally {
    Remove-Item -Path $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
}

# Add to user PATH if not already there
$UserPath = [Environment]::GetEnvironmentVariable("Path", "User")
$NeedsRestart = $false
if ($UserPath -notlike "*$InstallDir*") {
    Write-Info "Adding $InstallDir to user PATH..."
    $newPath = if ([string]::IsNullOrEmpty($UserPath)) { $InstallDir } else { "$UserPath;$InstallDir" }
    [Environment]::SetEnvironmentVariable("Path", $newPath, "User")
    $env:Path = "$env:Path;$InstallDir"
    $NeedsRestart = $true
}

Write-Host ""
Write-Host "Skyhook CLI installed successfully!" -ForegroundColor Green

if ($NeedsRestart) {
    Write-Host ""
    Write-Host "Restart your terminal for the PATH update to take effect." -ForegroundColor DarkGray
}

Write-Host ""
Write-Host "Get started:"
Write-Host ""
Write-Host "    skyhook --help" -ForegroundColor White
Write-Host ""
