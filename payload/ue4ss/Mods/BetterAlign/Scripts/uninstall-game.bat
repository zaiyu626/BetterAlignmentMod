@echo off
if not exist "%~dp0ue4ss\Mods\BetterAlign\Scripts\uninstall.ps1" (
  echo [i] Better Alignment Mod is not installed here. Nothing to remove.
  echo.
  pause
  exit /b 0
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0ue4ss\Mods\BetterAlign\Scripts\uninstall.ps1"
echo.
pause
