#!/bin/bash
# The single-process interface test, with the error scan every test of this project needs. Usage: tests/v_run.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-27410}
mkdir -p scratch
timeout 80 ./gd run -- --host --map=void --port=$P --no-ui --no-save --test=res://tests/v_unit.gd > scratch/v_unit.log 2>&1
R=$?
grep -E "FAIL|RESULT" scratch/v_unit.log
ERR=$(grep -E "SCRIPT ERROR|^ERROR:" scratch/v_unit.log | grep -v "max channels\|leaked at exit\|Unreferenced static string" | wc -l)
echo "error lines: $ERR"
[ "$R" = 0 ] && [ "$ERR" = 0 ] && echo "== v_unit PASSED" || { echo "== v_unit FAILED"; exit 1; }
