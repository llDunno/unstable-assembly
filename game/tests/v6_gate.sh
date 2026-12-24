#!/bin/bash
# Linked Server Gates: servers A (33750), B (33751), C (33752, password), a client, a late joiner and a listen host. Usage: tests/v6_gate.sh
cd "$(dirname "$0")/../.."
mkdir -p scratch; rm -f scratch/v6_gate_step.txt scratch/v6_gate_*.log
T=res://tests/v6_gate.gd
timeout 100 ./gd run -- --server --name=Alpha --map=void --port=33750 --no-save --test=$T --role=server > scratch/v6_gate_a.log 2>&1 &
A=$!
timeout 100 ./gd run -- --server --name=Beta --map=void --port=33751 --no-save > scratch/v6_gate_b.log 2>&1 &
B=$!
timeout 100 ./gd run -- --server --name=Gamma --password=alpha --map=void --port=33752 --no-save > scratch/v6_gate_c.log 2>&1 &
C=$!
for i in $(seq 1 60); do grep -q listening scratch/v6_gate_a.log 2>/dev/null && grep -q listening scratch/v6_gate_b.log 2>/dev/null && grep -q listening scratch/v6_gate_c.log 2>/dev/null && break; sleep 0.5; done
timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:33750 --password=alpha --name=Walker --test=$T --role=client > scratch/v6_gate_client.log 2>&1 &
W=$!
sleep 12
timeout 40 ./gd run -- --no-ui --no-save --connect=127.0.0.1:33750 --name=Late --test=$T --role=late > scratch/v6_gate_late.log 2>&1
L=$?
timeout 40 ./gd run -- --host --map=void --port=33760 --no-ui --no-save --test=$T --role=host > scratch/v6_gate_host.log 2>&1
H=$?
wait $W; WR=$?
kill $A $B $C 2>/dev/null; wait $A $B $C 2>/dev/null
grep -h "v6_gate" scratch/v6_gate_client.log scratch/v6_gate_late.log scratch/v6_gate_host.log scratch/v6_gate_a.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/v6_gate_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string\|PagedAllocator" | wc -l)
echo "client $WR, late $L, host $H, error lines: $ERR"
[ "$WR" = 0 ] && [ "$L" = 0 ] && [ "$H" = 0 ] && [ "$ERR" = 0 ] && echo "== v6_gate PASSED" || { echo "== v6_gate FAILED"; exit 1; }
