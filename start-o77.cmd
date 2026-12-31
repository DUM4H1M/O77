@echo off
rem start-o77.cmd         live server (server.jsonc)
rem start-o77.cmd local   test on this machine (server.local.jsonc)
setlocal DisableDelayedExpansion
cd /d "%~dp0"
set "CONFIG=server.jsonc"
if /i "%~1"=="local" set "CONFIG=server.local.jsonc"
if not exist server.env (
    echo Copy server.env.example to server.env and fill it in first.
    pause
    exit /b 1
)
if not exist acl.jsonc copy acl.example.jsonc acl.jsonc >nul
for /f "usebackq eol=# tokens=1* delims==" %%A in ("server.env") do set "%%A=%%B"
if "%CONFIG%"=="server.jsonc" if not defined OP77_LICENSE_KEY (
    echo OP77_LICENSE_KEY is empty in server.env. For a test without a key: start-o77.cmd local
    pause
    exit /b 1
)
Open77.Server.exe --config "%CONFIG%" --no-setup
if errorlevel 1 pause
