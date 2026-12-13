@echo off
setlocal EnableExtensions
chcp 65001 >nul
cd /d "%~dp0"
title Majestic Optimizer - Restore

fltmc >nul 2>&1
if errorlevel 1 (
    echo Administrator rights required. Restarting with UAC...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0core\Restore.ps1" -Run
set "RC=%ERRORLEVEL%"
if not "%RC%"=="0" (
    echo.
    echo Restore exited with code %RC%.
    pause
)
exit /b %RC%
