#!/bin/bash
# Millrace over the network: a dedicated server, a client and a late client. Usage: tests/r_mill_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-32760}
mkdir -p scratch
timeout 120 ./gd run -- --server --map=millrace --mode=millrace --port=$P --no-save --test=res://tests/r_mill_net.gd --role=server > scratch/r_mill_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/r_mill_s.log 2>/dev/null && break; sleep 0.5; done
timeout 90 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=MClient --test=res://tests/r_mill_net.gd --role=client > scratch/r_mill_c.log 2>&1 &
C=$!
sleep 32
timeout 40 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=MLate --test=res://tests/r_mill_net.gd --role=late > scratch/r_mill_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "r_mill_net" scratch/r_mill_s.log scratch/r_mill_c.log scratch/r_mill_l.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/r_mill_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && echo "== r_mill_net PASSED" || { echo "== r_mill_net FAILED"; exit 1; }
