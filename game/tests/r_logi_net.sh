#!/bin/bash
# Factory wave 2 over the network: a dedicated server, a client and a late client. Usage: tests/r_logi_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-32820}
mkdir -p scratch
timeout 100 ./gd run -- --server --map=flatgrass --port=$P --no-save --factory_pause_unwatched=false --test=res://tests/r_logi_net.gd --role=server > scratch/r_logi_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/r_logi_s.log 2>/dev/null && break; sleep 0.5; done
timeout 90 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=LClient --test=res://tests/r_logi_net.gd --role=client > scratch/r_logi_c.log 2>&1 &
C=$!
sleep 36
timeout 45 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=LLate --test=res://tests/r_logi_net.gd --role=late > scratch/r_logi_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "r_logi_net" scratch/r_logi_s.log scratch/r_logi_c.log scratch/r_logi_l.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/r_logi_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && echo "== r_logi_net PASSED" || { echo "== r_logi_net FAILED"; exit 1; }
