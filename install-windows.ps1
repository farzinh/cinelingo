# CineLingo Windows Installer (run in PowerShell)
$ErrorActionPreference = "Stop"

Write-Host "========================================" -ForegroundColor Cyan
Write-Host "   Installing CineLingo for Windows     " -ForegroundColor Cyan
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""

# Check dependencies
$missing = @()
if (-not (Get-Command mpv -ErrorAction SilentlyContinue)) { $missing += "mpv" }
if (-not (Get-Command node -ErrorAction SilentlyContinue)) { $missing += "node" }
if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) { $missing += "ffmpeg" }

if ($missing.Count -gt 0) {
    Write-Host "Missing: $($missing -join ', ')" -ForegroundColor Red
    Write-Host "Install with: scoop install $($missing -join ' ')" -ForegroundColor Yellow
    Write-Host "  or: choco install $($missing -join ' ')" -ForegroundColor Yellow
    exit 1
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$installDir = Join-Path $env:APPDATA "cinelingo"
$mpvScripts = Join-Path $env:APPDATA "mpv\scripts"

# Create directories
New-Item -ItemType Directory -Force -Path $installDir | Out-Null
New-Item -ItemType Directory -Force -Path $mpvScripts | Out-Null
New-Item -ItemType Directory -Force -Path (Join-Path $installDir "backend") | Out-Null

# Copy files
Write-Host "Copying backend..." -ForegroundColor Gray
Copy-Item -Recurse -Force (Join-Path $scriptDir "backend\*") (Join-Path $installDir "backend\")

Write-Host "Installing MPV plugin..." -ForegroundColor Gray
Copy-Item -Force (Join-Path $scriptDir "scripts\cinelingo.lua") $mpvScripts

Write-Host "Installing dependencies..." -ForegroundColor Gray
Push-Location (Join-Path $installDir "backend")
npm install --production 2>&1 | Select-Object -Last 1
Pop-Location

Write-Host ""
Write-Host "Installed!" -ForegroundColor Green
Write-Host ""
Write-Host "  Config:  $installDir" -ForegroundColor Gray
Write-Host "  Plugin:  $mpvScripts\cinelingo.lua" -ForegroundColor Gray
Write-Host "  Backend: $installDir\backend\" -ForegroundColor Gray
Write-Host ""
Write-Host "Next steps:" -ForegroundColor Yellow
Write-Host "  1. Run: .\cinelingo-setup.bat  (configure API key)"
Write-Host "  2. Play: mpv movie.mkv  (CineLingo loads automatically)"
Write-Host ""
