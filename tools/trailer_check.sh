#!/bin/bash
# Compiles every trailer script (a parse error shows up here in seconds instead of after a whole render).
cd "$(dirname "$0")/.." || exit 1
ROOT="$PWD"; [[ "$ROOT" == */.tools/work/* ]] && MAIN="${ROOT%%/.tools/work/*}" || MAIN="$ROOT"
BIN="$MAIN/.tools/godot/Godot_v4.8-stable_win64_console.exe"
timeout 120 "$BIN" --headless --path game -- --no-ui --no-save --test=res://trailer/check_scripts.gd 2>&1 | grep -E "ERROR|Error|\[check\]|   at:"
