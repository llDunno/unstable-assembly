#!/bin/bash
# Script UI server tests, no network: sui_unit, sui_clean, sui_swap. Ports 35001-35006. APPDATA is kept inside scratch/.
cd "$(dirname "$0")/../.." || exit 2
mkdir -p scratch/appdata_sui
export APPDATA="$PWD/scratch/appdata_sui"
rc=0
n=1
for t in ${@:-sui_gc sui_unit sui_clean sui_swap sui_tiers sui_fix}; do
  log=scratch/$t.log
  timeout 150 ./gd run -- --server --map=void --port=$((35000 + n)) --no-save --rule-scale=0.2 --test=res://tests/$t.gd > $log 2>&1
  n=$((n + 1))
  grep -a "^\[b\]" $log | grep -av "ok  "
  bad=$(grep -a -E "SCRIPT ERROR|^ERROR:|Parse Error" $log | grep -a -v -E "max channels|leaked at exit|still in use at exit|Unreferenced static string|Pages in use")
  [ -n "$bad" ] && { echo "!! errors in $t:"; echo "$bad" | head; }
  if grep -aq "$t RESULT PASS" $log && [ -z "$bad" ]; then echo "== $t PASSED ($(grep -ac '^\[b\] ok' $log) checks)"; else echo "== $t FAILED"; rc=1; fi
done
exit $rc
