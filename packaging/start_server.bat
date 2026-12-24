@echo off
rem Starts the {{GAME}} dedicated server. Edit server.cfg first; extra options may be added here, e.g. --port=25000
cd /d "%~dp0"
:run
{{FILE}}Server.console.exe --headless -- --server %*
echo.
echo The server stopped (exit code %errorlevel%). Press a key to start it again, or close this window.
pause >nul
goto run
