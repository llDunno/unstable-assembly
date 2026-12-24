#!/bin/bash
# Flood over the network: a dedicated server, a client and a late client. Usage: tests/p2_flood_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-32555}
mkdir -p scratch
timeout 90 ./gd run -- --server --map=tidewater --mode=flood --port=$P --no-save --test=res://tests/p2_flood_net.gd --role=server > scratch/p2_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/p2_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 70 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=PClient --test=res://tests/p2_flood_net.gd --role=client > scratch/p2_net_c.log 2>&1 &
C=$!
sleep 12
timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=PLate --test=res://tests/p2_flood_net.gd --role=late > scratch/p2_net_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "p2net" scratch/p2_net_s.log scratch/p2_net_c.log scratch/p2_net_l.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/p2_net_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && echo "== p2_flood_net PASSED" || { echo "== p2_flood_net FAILED"; exit 1; }
