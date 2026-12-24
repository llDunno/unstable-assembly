#!/bin/bash
# V1 over the network: dedicated server on the Machine Zoo, a client that drives the sofa and runs the lift through its exhibit panel, a late joiner.
# Usage: tests/v1_net.sh [port]    (ports 33626-33629)
cd "$(dirname "$0")/../.."
P=${1:-33626}
mkdir -p scratch
timeout 130 ./gd run -- --server --map=machine_zoo --port=$P --no-save --test=res://tests/v1_net.gd --role=server > scratch/v1_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/v1_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 100 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=V1Client --test=res://tests/v1_net.gd --role=client > scratch/v1_net_c.log 2>&1 &
C=$!
for i in $(seq 1 200); do grep -q "client part done" scratch/v1_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=V1Late --test=res://tests/v1_net.gd --role=late > scratch/v1_net_l.log 2>&1
L=$?
wait $S; SR=$?
kill $C 2>/dev/null; wait $C 2>/dev/null
echo "late $L, server $SR"
grep -h "v1_net" scratch/v1_net_s.log scratch/v1_net_c.log scratch/v1_net_l.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/v1_net_*.log | grep -v "max channels\|leaked at exit\|Unreferenced static\|BUG: Unreferenced\|still in use at exit\|Pages in use" | wc -l)
echo "error lines: $ERR"
[ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && ! grep -q "FAIL" scratch/v1_net_*.log && echo "== v1_net PASSED" || { echo "== v1_net FAILED"; exit 1; }
