# =============================================================================
# Package the Python 3.12 Thumbnail Lambda on Windows (Linux Pillow wheels)
# =============================================================================
# Produces: ..\terraform\lambda_thumbnail.zip
# Usage: .\lambda-thumbnail\package.ps1
# =============================================================================
$ErrorActionPreference = "Stop"

$ScriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RepoRoot = Split-Path -Parent $ScriptDir
$BuildDir = Join-Path $ScriptDir "build"
$OutputZip = Join-Path $RepoRoot "terraform\lambda_thumbnail.zip"

Write-Host "==> Cleaning previous build directory..."
if (Test-Path $BuildDir) { Remove-Item -Recurse -Force $BuildDir }
if (Test-Path $OutputZip) { Remove-Item -Force $OutputZip }
New-Item -ItemType Directory -Path $BuildDir | Out-Null

Write-Host "==> Installing Linux x86_64 manylinux wheels for Python 3.12..."
python -m pip install `
    --platform manylinux2014_x86_64 `
    --implementation cp `
    --python-version 3.12 `
    --only-binary=:all: `
    --upgrade `
    --target $BuildDir `
    -r (Join-Path $ScriptDir "requirements.txt")

if ($LASTEXITCODE -ne 0) {
    throw "pip install failed with exit code $LASTEXITCODE"
}

Write-Host "==> Copying Lambda handler..."
Copy-Item (Join-Path $ScriptDir "handler.py") (Join-Path $BuildDir "handler.py")

Write-Host "==> Creating deployment archive at $OutputZip..."
Compress-Archive -Path (Join-Path $BuildDir "*") -DestinationPath $OutputZip -Force

$SizeMB = [math]::Round((Get-Item $OutputZip).Length / 1MB, 2)
Write-Host "==> Done! Package size: $SizeMB MB"
