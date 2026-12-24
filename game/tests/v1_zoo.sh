#!/bin/bash
# The Machine Zoo: structure checks, then every machine run one by one (three processes of ten machines each). Ports 33610-33613.
# Usage: bash game/tests/v1_zoo.sh [first port]   (four ports from the first, 33610 by default)
cd "$(dirname "$0")/../.."
mkdir -p scratch
B=${1:-33610}
for p in 0 1 2 3; do
  timeout 200 ./gd run -- --host --map=void --port=$((B + p)) --no-ui --no-save --zoo_part=$p --test=res://tests/v1_zoo.gd > scratch/v1_zoo_$p.log 2>&1 &
done
wait
grep -h "^\[b\] FAIL\|RESULT" scratch/v1_zoo_?.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/v1_zoo_?.log | grep -v "max channels\|leaked at exit\|Unreferenced static\|BUG: Unreferenced\|still in use at exit\|Pages in use" | wc -l)
echo "error lines: $ERR"
[ "$ERR" = 0 ] && ! grep -q "RESULT FAIL" scratch/v1_zoo_?.log && [ "$(grep -c 'RESULT PASS' scratch/v1_zoo_?.log | awk -F: '{s+=$2} END {print s}')" = 4 ] && echo "== v1_zoo PASSED" || { echo "== v1_zoo FAILED"; exit 1; }
