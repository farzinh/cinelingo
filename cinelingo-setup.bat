@echo off
setlocal enabledelayedexpansion
set "CONFIG_DIR=%APPDATA%\cinelingo"
set "CONFIG_FILE=%CONFIG_DIR%\config.json"

if not exist "%CONFIG_DIR%" mkdir "%CONFIG_DIR%"

echo ========================================
echo       CineLingo Setup (Windows)
echo ========================================
echo.
echo Choose AI provider:
echo   1) OpenAI (Whisper + GPT)
echo   2) Anthropic (Claude + Whisper)
set /p CHOICE="Enter 1 or 2 [1]: "
if "%CHOICE%"=="" set CHOICE=1

if "%CHOICE%"=="2" (
  set "PROVIDER=anthropic"
  set /p ANTHRO_KEY="Anthropic API Key: "
  set /p OPENAI_KEY="OpenAI API Key (for Whisper): "
  (echo {
  echo   "provider": "anthropic",
  echo   "apiKey": "!ANTHRO_KEY!",
  echo   "asrApiKey": "!OPENAI_KEY!",
  echo   "sourceLang": "en",
  echo   "targetLang": "fa"
  echo }) > "%CONFIG_FILE%"
) else (
  set "PROVIDER=openai"
  set /p OPENAI_KEY="OpenAI API Key: "
  (echo {
  echo   "provider": "openai",
  echo   "apiKey": "!OPENAI_KEY!",
  echo   "sourceLang": "en",
  echo   "targetLang": "fa"
  echo }) > "%CONFIG_FILE%"
)

echo.
echo Config saved to %CONFIG_FILE%
echo.
echo To play: cinelingo-start.bat "path\to\movie.mkv"
echo Or click the gear icon in the player bar.
pause
