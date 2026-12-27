@echo off
rem Removes the scheduled tasks and the startup shortcut. Your data folder stays.
title Claude Usage Tracker - portable remove
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall-refresh.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall-widget.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall-tokens.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1"
echo.
echo  Removed. You can delete this folder now (keep the data folder if you want your history).
pause
