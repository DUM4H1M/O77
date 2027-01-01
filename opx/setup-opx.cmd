@echo off
rem Builds the OPX//77 test server in %USERPROFILE%\O77-OPX. Safe to run again.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1"
pause
