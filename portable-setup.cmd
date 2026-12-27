@echo off
rem Portable setup: registers the recorder, the card and the token counter so they run from THIS folder.
rem Keep the folder where it is afterwards. If you move it, run this file again.
title Claude Usage Tracker - portable setup
echo.
echo  Claude Usage Tracker - portable setup
echo  Folder: %~dp0
echo.
echo  Needs Claude Code installed and signed in (test it: claude -p "/usage").
echo.
pause
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-widget.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-tokens.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-refresh.ps1"
echo.
echo  Done. The card is on your desktop and starts with Windows.
pause
