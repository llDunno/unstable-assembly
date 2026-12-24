#!/bin/bash
# The robot league over the network: dedicated server, a client that enters a robot and watches the fights, a late joiner.
# Usage: tests/p3_net_robots.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-32640}
mkdir -p scratch
timeout 110 ./gd run -- --server --map=robot_arena --mode=robots --rule-scale=0.1 --port=$P --no-save --test=res://tests/p3_net_robots.gd --role=server > scratch/p3_nr_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/p3_nr_s.log 2>/dev/null && break; sleep 0.5; done
timeout 100 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=RClient --test=res://tests/p3_net_robots.gd --role=client > scratch/p3_nr_c.log 2>&1 &
C=$!
for i in $(seq 1 150); do grep -q "fight seen" scratch/p3_nr_c.log 2>/dev/null && break; sleep 0.5; done
timeout 40 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=RLate --test=res://tests/p3_net_robots.gd --role=late > scratch/p3_nr_l.log 2>&1
L=$?
wait $S; SR=$?
kill $C 2>/dev/null; wait $C 2>/dev/null
echo "late $L, server $SR"
grep -h "p3_net_robots" scratch/p3_nr_s.log scratch/p3_nr_c.log scratch/p3_nr_l.log
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/p3_nr_*.log | grep -v "max channels\|leaked at exit\|Unreferenced static\|BUG: Unreferenced\|still in use at exit\|Pages in use" | wc -l)
echo "error lines: $ERR"
[ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$ERR" = 0 ] && ! grep -q "FAIL" scratch/p3_nr_*.log && echo "== p3_net_robots PASSED" || { echo "== p3_net_robots FAILED"; exit 1; }
