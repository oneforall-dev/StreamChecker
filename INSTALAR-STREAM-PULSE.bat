@echo off
setlocal
title Instalar Stream Pulse
set "EXT_DIR=%~dp0"
set "BRAVE=C:\Program Files\BraveSoftware\Brave-Browser\Application\brave.exe"

if not exist "%BRAVE%" set "BRAVE=C:\Program Files (x86)\BraveSoftware\Brave-Browser\Application\brave.exe"
if not exist "%BRAVE%" set "BRAVE=%LOCALAPPDATA%\BraveSoftware\Brave-Browser\Application\brave.exe"
if not exist "%BRAVE%" goto :NO_BRAVE

echo.
echo ========================================
echo       INSTALAR STREAM PULSE EN BRAVE
echo ========================================
echo.
echo 1. Se abrira la pantalla de extensiones de Brave.
echo 2. Activa MODO DESARROLLADOR arriba a la derecha.
echo 3. Pulsa CARGAR EXTENSION SIN EMPAQUETAR.
echo 4. Selecciona la carpeta que se abrira ahora.
echo.
echo Carpeta de la extension:
echo %EXT_DIR%
echo.

start "Carpeta Stream Pulse" explorer.exe "%EXT_DIR%"
start "Brave Extensions" "%BRAVE%" --new-window "brave://extensions/"

echo Cuando termines, ejecuta ABRIR-REUNION.bat.
echo.
pause
endlocal
exit /b 0

:NO_BRAVE
echo.
echo ERROR: No se encontro Brave en las ubicaciones habituales.
echo Abre Brave manualmente y entra a brave://extensions
echo Luego selecciona esta carpeta: %EXT_DIR%
echo.
pause
exit /b 1
