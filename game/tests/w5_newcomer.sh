#!/bin/bash
# Wave 5: a newcomer's first minutes, over the network: a dedicated server in the Yard, the newcomer and a watcher. Ports 34276 (mine: 34260-34279).
# Usage: bash game/tests/w5_newcomer.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-34276}
mkdir -p scratch
timeout 110 ./gd run -- --server --map=yard --mode=sandbox --port=$P --no-save --test=res://tests/w5_newcomer.gd --role=server > scratch/w5_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/w5_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 100 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Newcomer --test=res://tests/w5_newcomer.gd --role=newcomer > scratch/w5_net_n.log 2>&1 &
N=$!
sleep 3
timeout 95 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Watcher --test=res://tests/w5_newcomer.gd --role=watcher > scratch/w5_net_w.log 2>&1
WR=$?
wait $N; NR=$?
wait $S; SR=$?
echo "newcomer $NR, watcher $WR, server $SR"
grep -h "w5net" scratch/w5_net_s.log scratch/w5_net_n.log scratch/w5_net_w.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/w5_net_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string\|Pages in use\|BUG:" | wc -l)
echo "error lines: $ERR"
[ "$NR" = 0 ] && [ "$WR" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && echo "== w5_newcomer PASSED" || { echo "== w5_newcomer FAILED"; exit 1; }
