#!/bin/bash
# The two collector bugs of docs/plans/SCRIPT_UI.md section 12. Port 35000. APPDATA is kept inside scratch/.
cd "$(dirname "$0")/../.." || exit 2
mkdir -p scratch/appdata_gc
export APPDATA="$PWD/scratch/appdata_gc"
log=scratch/sui_gc.log
timeout 120 ./gd run -- --server --map=void --port=${PORT:-35000} --no-save --test=res://tests/sui_gc.gd > $log 2>&1
grep -a "^\[b\]" $log | grep -av "ok  "
bad=$(grep -a -E "SCRIPT ERROR|^ERROR:" $log | grep -a -v -E "max channels|leaked at exit|still in use at exit|Unreferenced static string|Pages in use")
[ -n "$bad" ] && { echo "!! errors:"; echo "$bad" | head; }
grep -aq "sui_gc RESULT PASS" $log && [ -z "$bad" ] && echo "== sui_gc PASSED" || { echo "== sui_gc FAILED"; exit 1; }
