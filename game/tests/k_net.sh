#!/bin/bash
# Swap, water and ladder over the network: a dedicated server, a client and a late client. Usage: tests/k_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-26040}
mkdir -p scratch
timeout 90 ./gd run -- --server --map=void --port=$P --no-save --test=res://tests/k_net.gd --role=server > scratch/k_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/k_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 70 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=KClient --test=res://tests/k_net.gd --role=client > scratch/k_net_c.log 2>&1 &
C=$!
sleep 13
timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=KLate --test=res://tests/k_net.gd --role=late > scratch/k_net_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "k_net" scratch/k_net_s.log scratch/k_net_c.log scratch/k_net_l.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/k_net_*.log | grep -v "max channels\|leaked at exit" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && echo "== k_net PASSED" || { echo "== k_net FAILED"; exit 1; }
