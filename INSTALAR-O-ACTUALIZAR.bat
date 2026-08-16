@echo off
setlocal
title Instalar o actualizar Stream Pulse
set "SOURCE=%~dp0"
set "DEST=%LOCALAPPDATA%\StreamPulse\Extension"
set "BRAVE=C:\Program Files\BraveSoftware\Brave-Browser\Application\brave.exe"

if not exist "%BRAVE%" set "BRAVE=C:\Program Files (x86)\BraveSoftware\Brave-Browser\Application\brave.exe"
if not exist "%BRAVE%" set "BRAVE=%LOCALAPPDATA%\BraveSoftware\Brave-Browser\Application\brave.exe"

echo.
echo =============================================
echo       STREAM PULSE 1.24.0 - ACTUALIZADOR
echo =============================================
echo.
echo Copiando la version actual a una carpeta fija...
if not exist "%DEST%" mkdir "%DEST%"
xcopy "%SOURCE%*" "%DEST%\" /E /I /Y /Q >nul

for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":43781" ^| findstr "LISTENING"') do taskkill /PID %%P /F >nul 2>&1
start "Stream Pulse Windows Monitor" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%DEST%\windows-monitor.ps1"
start "Carpeta estable Stream Pulse" explorer.exe "%DEST%"

if exist "%BRAVE%" (
  start "Extensiones de Brave" "%BRAVE%" --new-window "brave://extensions/"
) else (
  echo No se encontro Brave automaticamente.
)

echo.
echo IMPORTANTE - SOLO ESTA VEZ:
echo 1. En Brave elimina cualquier Stream Pulse antiguo.
echo 2. Activa Modo desarrollador.
echo 3. Pulsa Cargar extension sin empaquetar.
echo 4. Selecciona la carpeta que se acaba de abrir:
echo    %DEST%
echo 5. Comprueba que diga Version 1.24.0.
echo 6. Cierra la pestana antigua de la reunion y abre una nueva.
echo 7. Para datos completos del receptor usa ABRIR-BRAVE-MONITOREADO.bat.
echo.
pause
endlocal
