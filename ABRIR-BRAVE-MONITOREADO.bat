@echo off
setlocal
title Stream Pulse - Brave monitoreado
set "BRAVE=C:\Program Files\BraveSoftware\Brave-Browser\Application\brave.exe"
if not exist "%BRAVE%" set "BRAVE=C:\Program Files (x86)\BraveSoftware\Brave-Browser\Application\brave.exe"
if not exist "%BRAVE%" set "BRAVE=%LOCALAPPDATA%\BraveSoftware\Brave-Browser\Application\brave.exe"
set "EXT=%LOCALAPPDATA%\StreamPulse\Extension"
set "PROFILE=%LOCALAPPDATA%\StreamPulse\BraveMonitorProfile"
set "MEETING="
set /p "MEETING=Pega la URL completa de la reunion: "
if not defined MEETING exit /b 1

if not exist "%BRAVE%" (
  echo No se encontro Brave. Instala Brave y vuelve a ejecutar este archivo.
  pause
  exit /b 1
)
if not exist "%EXT%\manifest.json" (
  echo Primero ejecuta INSTALAR-O-ACTUALIZAR-STREAM-PULSE.bat
  pause
  exit /b 1
)

start "Stream Pulse WebRTC Internals" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%EXT%\webrtc-internals-monitor.ps1"
start "Brave Stream Pulse" "%BRAVE%" --remote-debugging-address=127.0.0.1 --remote-debugging-port=9222 --user-data-dir="%PROFILE%" --load-extension="%EXT%" --new-window "%MEETING%"
start "Preparar WebRTC Internals" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%EXT%\open-webrtc-internals.ps1"

echo Brave monitoreado se abrio con un perfil separado.
echo En Stream Pulse selecciona la pestana Receptor para ver esos datos.
echo No cierres la pestana brave://webrtc-internals durante la reunion.
echo Si JW Stream pide acceso, inicia sesion en esta ventana separada.
endlocal
