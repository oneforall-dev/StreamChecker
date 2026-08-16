@echo off
setlocal
title Stream Pulse - Monitor de Windows
set "SCRIPT=%~dp0windows-monitor.ps1"
for /f "tokens=5" %%P in ('netstat -ano ^| findstr ":43781" ^| findstr "LISTENING"') do taskkill /PID %%P /F >nul 2>&1
start "Stream Pulse Windows Monitor" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%"
timeout /t 2 /nobreak >nul
start "" "http://127.0.0.1:43781/stats"
echo Monitor iniciado. Puedes cerrar esta ventana.
timeout /t 2 /nobreak >nul
endlocal
