#!/bin/bash
# The factory over the network: a dedicated server, a client and a late client. Usage: tests/r_net.sh [port]
# Passes when the server sends under 2 kB/s of factory messages, the client's belts match the corrections and the late client gets everything.
cd "$(dirname "$0")/../.."
P=${1:-32730}
mkdir -p scratch
timeout 90 ./gd run -- --server --map=flatgrass --port=$P --no-save --net-stats --test=res://tests/r_net.gd --role=server > scratch/r_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/r_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=RClient --test=res://tests/r_net.gd --role=client > scratch/r_net_c.log 2>&1 &
C=$!
sleep 40
timeout 40 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=RLate --test=res://tests/r_net.gd --role=late > scratch/r_net_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "r_net" scratch/r_net_s.log scratch/r_net_c.log scratch/r_net_l.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/r_net_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && echo "== r_net PASSED" || { echo "== r_net FAILED"; exit 1; }
