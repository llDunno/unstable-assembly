#!/bin/bash
# The use layer over the network: a dedicated server, a client that uses things, a late client. Usage: tests/u_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-27350}
mkdir -p scratch
timeout 90 ./gd run -- --server --map=void --port=$P --no-save --test=res://tests/u_net.gd --role=server > scratch/u_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/u_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=UClient --test=res://tests/u_net.gd --role=client > scratch/u_net_c.log 2>&1 &
C=$!
for i in $(seq 1 80); do grep -q "seated, waiting" scratch/u_net_c.log 2>/dev/null && break; sleep 0.5; done
timeout 40 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=ULate --test=res://tests/u_net.gd --role=late > scratch/u_net_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "u_net" scratch/u_net_s.log scratch/u_net_c.log scratch/u_net_l.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/u_net_*.log | grep -v "max channels\|leaked at exit\|Unreferenced static\|BUG: Unreferenced" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && echo "== u_net PASSED" || { echo "== u_net FAILED"; exit 1; }
