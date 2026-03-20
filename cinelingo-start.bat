@echo off
setlocal
set "SCRIPT_DIR=%~dp0"
set "BACKEND_DIR=%SCRIPT_DIR%backend"
set "SCRIPTS_DIR=%SCRIPT_DIR%scripts"

:: Check dependencies
where mpv >nul 2>&1 || (echo ERROR: mpv not found. Install from https://mpv.io & exit /b 1)
where node >nul 2>&1 || (echo ERROR: node not found. Install from https://nodejs.org & exit /b 1)
where ffmpeg >nul 2>&1 || (echo ERROR: ffmpeg not found. Install from https://ffmpeg.org & exit /b 1)

:: Install backend deps if needed
if not exist "%BACKEND_DIR%\node_modules" (
  echo Installing dependencies...
  cd /d "%BACKEND_DIR%" && npm install --production
)

:: Start backend if not running
curl -s --max-time 1 http://127.0.0.1:9457/status >nul 2>&1
if errorlevel 1 (
  echo Starting CineLingo backend...
  start /b node "%BACKEND_DIR%\server.js"
  timeout /t 2 /nobreak >nul
)

:: Play file if provided
if "%~1"=="" (
  echo.
  echo Usage: cinelingo-start.bat "path\to\video.mkv"
  echo.
  echo Backend running on http://127.0.0.1:9457
  echo Press any key to stop...
  pause >nul
) else (
  mpv --no-osc --script="%SCRIPTS_DIR%\cinelingo.lua" %*
)
