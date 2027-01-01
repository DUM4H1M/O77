@echo off
rem Builds the official pack test server in %USERPROFILE%\O77-OFFICIAL. Safe to run again.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1"
pause
