@echo off
setlocal
title Preparar y abrir Stream Pulse monitoreado
set SOURCE=%~dp0stream-pulse-brave
set DEST=%LOCALAPPDATA%StreamPulseExtension

if not exist %SOURCE%manifest.json (
  echo No se encontro el paquete de Stream Pulse junto a este archivo.
  pause
  exit b 1
)

if not exist %DEST% mkdir %DEST%
xcopy %SOURCE% %DEST% E I Y Q nul
if exist %LOCALAPPDATA%StreamPulsewebrtc-internals-stats.json del Q %LOCALAPPDATA%StreamPulsewebrtc-internals-stats.json
for f tokens=5 %%P in ('netstat -ano ^ findstr 43781 ^ findstr LISTENING') do taskkill PID %%P F nul 2&1
start Stream Pulse Windows Monitor min powershell.exe -NoProfile -ExecutionPolicy Bypass -File %DEST%windows-monitor.ps1
call %DEST%ABRIR-BRAVE-MONITOREADO.bat
endlocal
