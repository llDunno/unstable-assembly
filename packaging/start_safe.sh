#!/bin/bash
# Starts {{GAME}} with safe graphics: the compatibility renderer (for old graphics chips, or after the game stopped starting) and the lightest settings.
cd "$(dirname "$0")" || exit 1
exec "./{{FILE}}.x86_64" --rendering-method gl_compatibility --rendering-driver opengl3 -- --safe-graphics "$@"
