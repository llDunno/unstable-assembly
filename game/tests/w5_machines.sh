#!/bin/bash
# Wave 5: the Machines tab (tab, pictures, first changes, request path), then every zoo machine spawned the way the tab does and run as a visitor.
# Three parts of ten machines and one run in Millrace (a mode that refuses) one after the other (two processes at a time is the limit on the shared PC). Port 34270.
# Usage: bash game/tests/w5_machines.sh
cd "$(dirname "$0")/../.."
mkdir -p scratch
timeout 150 ./gd run -- --host --map=void --port=34270 --no-ui --no-save --test=res://tests/w5_machines.gd > scratch/w5_machines_0.log 2>&1
for p in 1 2 3; do
  timeout 200 ./gd run -- --host --map=void --port=34270 --no-ui --no-save --part=$p --test=res://tests/w5_machines.gd > scratch/w5_machines_$p.log 2>&1
done
timeout 150 ./gd run -- --host --map=millrace --mode=millrace --port=34270 --no-ui --no-save --refuse=1 --test=res://tests/w5_machines.gd > scratch/w5_machines_4.log 2>&1
grep -h "FAIL" scratch/w5_machines_?.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/w5_machines_?.log | grep -v "max channels\|leaked at exit\|Unreferenced static\|BUG: Unreferenced\|still in use at exit\|Pages in use" | wc -l)
echo "error lines: $ERR"
[ "$ERR" = 0 ] && [ "$(grep -c 'RESULT PASS' scratch/w5_machines_?.log | awk -F: '{s+=$2} END {print s}')" = 5 ] && echo "== w5_machines PASSED" || { echo "== w5_machines FAILED"; exit 1; }
