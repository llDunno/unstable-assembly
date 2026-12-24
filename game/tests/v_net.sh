#!/bin/bash
# The interface layer over the network: a dedicated server, two players (VA acts, VB watches) and a late joiner.
# Usage: tests/v_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-27430}
mkdir -p scratch
timeout 80 ./gd run -- --server --map=flatgrass --port=$P --no-save --test=res://tests/v_net.gd --role=server > scratch/v_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/v_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 70 ./gd run -- --no-save --connect=127.0.0.1:$P --name=VA --test=res://tests/v_net.gd --role=a > scratch/v_net_a.log 2>&1 &
A=$!
timeout 70 ./gd run -- --no-save --connect=127.0.0.1:$P --name=VB --test=res://tests/v_net.gd --role=b > scratch/v_net_b.log 2>&1 &
B=$!
# the late joiner comes once the phases have got going (the server tells it by the marker it leaves)
for i in $(seq 1 100); do grep -q "phase 6 done" scratch/v_net_s.log 2>/dev/null && break; sleep 0.4; done
timeout 40 ./gd run -- --no-save --connect=127.0.0.1:$P --name=VL --test=res://tests/v_net.gd --role=late > scratch/v_net_l.log 2>&1
L=$?
wait $A; AR=$?
wait $B; BR=$?
wait $S; SR=$?
echo "a $AR, b $BR, late $L, server $SR"
grep -h "v_net" scratch/v_net_s.log scratch/v_net_a.log scratch/v_net_b.log scratch/v_net_l.log | grep -v "^\[v_net:[a-z]*\] ok "
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/v_net_*.log | grep -v "max channels\|leaked at exit\|Unreferenced static string" | wc -l)
echo "error lines: $ERR"
[ "$AR" = 0 ] && [ "$BR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && echo "== v_net PASSED" || { echo "== v_net FAILED"; exit 1; }
