#!/bin/bash
# Runs the X_player_items_ui regression test and fails on any ERROR line. Port 28590.
cd "$(dirname "$0")/../.." || exit 2
log=.x_unit.log
timeout 120 ./gd run -- --host --port=${PORT:-28590} --no-save --map=yard --mode=sandbox --no-ui --test=res://tests/x_ui_unit.gd > $log 2>&1
grep -a "^\[xu\]" $log
bad=$(grep -a -E "SCRIPT ERROR|ERROR:" $log | grep -v -E "max channels|leaked at exit|still in use at exit|Unreferenced static string")
[ -n "$bad" ] && { echo "!! errors:"; echo "$bad" | head; }
grep -q "\[xu\] PASS" $log && [ -z "$bad" ] && echo "== x_ui_unit PASSED" || { echo "== x_ui_unit FAILED"; exit 1; }
