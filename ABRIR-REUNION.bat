@echo off
setlocal
title Abrir reunion con Stream Pulse
set "MEETING_URL="
set /p "MEETING_URL=Pega la URL completa de la reunion: "
if not defined MEETING_URL exit /b 1
set "BRAVE=C:\Program Files\BraveSoftware\Brave-Browser\Application\brave.exe"

if not exist "%BRAVE%" set "BRAVE=C:\Program Files (x86)\BraveSoftware\Brave-Browser\Application\brave.exe"
if not exist "%BRAVE%" set "BRAVE=%LOCALAPPDATA%\BraveSoftware\Brave-Browser\Application\brave.exe"
if not exist "%BRAVE%" goto :NO_BRAVE

echo Abriendo la reunion en Brave...
echo Si ya estaba abierta, recarga la pagina para activar Stream Pulse.
start "Stream Pulse Windows Monitor" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0windows-monitor.ps1"
timeout /t 2 /nobreak >nul
start "Brave Stream" "%BRAVE%" --new-window "%MEETING_URL%"

endlocal
exit /b 0

:NO_BRAVE
echo ERROR: No se encontro Brave.
echo Abre manualmente: %MEETING_URL%
pause
exit /b 1
