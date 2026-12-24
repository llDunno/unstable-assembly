@echo off
rem Starts {{GAME}} with safe graphics: the compatibility renderer (for old graphics chips, or after the game stopped starting) and the lightest settings.
cd /d "%~dp0"
start "" "{{FILE}}.exe" --rendering-method gl_compatibility --rendering-driver opengl3 -- --safe-graphics %*
