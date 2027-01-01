@echo off
rem Starts the official pack test server. Lives in the test folder, next to Open77.Server.exe.
setlocal DisableDelayedExpansion
cd /d "%~dp0"
if not exist server.env (
    echo server.env is missing. Run official\setup-official.cmd in the O77 folder first.
    pause
    exit /b 1
)
for /f "usebackq eol=# tokens=1* delims==" %%A in ("server.env") do set "%%A=%%B"
Open77.Server.exe --config server.jsonc --no-setup
if errorlevel 1 pause
