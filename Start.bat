@echo off
setlocal EnableExtensions
chcp 65001 >nul
cd /d "%~dp0"
title Majestic Optimizer

fltmc >nul 2>&1
if errorlevel 1 (
    echo Administrator rights required. Restarting with UAC...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0core\Main.ps1"
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
    echo.
    echo The tool exited with code %RC%. Check the logs folder.
    pause
)
exit /b %RC%
