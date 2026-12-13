@echo off
setlocal EnableExtensions
chcp 65001 >nul
cd /d "%~dp0"
title Windows Debloat - Restore

fltmc >nul 2>&1
if errorlevel 1 (
    echo Administrator rights required. Restarting with UAC...
    powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0core\WindowsDebloat.ps1" -Restore
if errorlevel 1 (
    echo.
    echo Windows Debloat restore exited with code %ERRORLEVEL%.
)
pause
exit /b %ERRORLEVEL%
