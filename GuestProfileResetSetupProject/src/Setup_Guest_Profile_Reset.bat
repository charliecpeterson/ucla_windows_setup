@echo off
setlocal
cd /d "%~dp0"
title Guest Profile Reset Setup

net session >nul 2>&1
if not "%errorlevel%"=="0" (
    set "THIS_BAT=%~f0"
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath $env:THIS_BAT -Verb RunAs"
    exit /b 0
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-GuestProfileReset.ps1"
set "RC=%errorlevel%"

echo.
if "%RC%"=="0" (
    echo Setup finished successfully.
) else (
    echo Setup finished with errors. Review the log in C:\Temp\GuestProfileResetSetup.
)
echo.
pause
exit /b %RC%
