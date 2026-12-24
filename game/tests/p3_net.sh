#!/bin/bash
# The arcade layer and the tick watchdog over the network: dedicated server on the Arcade Plaza, a client that plays Pong, a late joiner.
# Usage: tests/p3_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-32630}
mkdir -p scratch
timeout 100 ./gd run -- --server --map=arcade_hall --port=$P --no-save --test=res://tests/p3_net.gd --role=server > scratch/p3_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/p3_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=PClient --test=res://tests/p3_net.gd --role=client > scratch/p3_net_c.log 2>&1 &
C=$!
for i in $(seq 1 120); do grep -q "seated, waiting" scratch/p3_net_c.log 2>/dev/null && break; sleep 0.5; done
timeout 40 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=PLate --test=res://tests/p3_net.gd --role=late > scratch/p3_net_l.log 2>&1
L=$?
wait $S; SR=$?
kill $C 2>/dev/null; wait $C 2>/dev/null
echo "late $L, server $SR"
grep -h "p3_net" scratch/p3_net_s.log scratch/p3_net_c.log scratch/p3_net_l.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/p3_net_*.log | grep -v "max channels\|leaked at exit\|Unreferenced static\|BUG: Unreferenced\|still in use at exit\|Pages in use" | wc -l)
echo "error lines: $ERR"
[ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && ! grep -q "FAIL" scratch/p3_net_*.log && echo "== p3_net PASSED" || { echo "== p3_net FAILED"; exit 1; }
