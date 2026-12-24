#!/bin/bash
# Q 0.5: round timing at normal speed. About 40 seconds. Run from the work folder: bash game/tests/q_round.sh
cd "$(dirname "$0")/../.."
mkdir -p scratch
P=26050
timeout 110 ./gd run -- --server --port=$P --no-save --beacon=false --mode=brawl --map=arena --test=res://tests/q_round_server.gd > scratch/q_round_srv.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q "listening" scratch/q_round_srv.log 2>/dev/null && break; sleep 0.5; done
for n in A B; do timeout 100 ./gd run -- --no-ui --no-save --name=Idle$n --connect=127.0.0.1:$P --seconds=75 --test=res://tests/q_idle.gd > scratch/q_round_$n.log 2>&1 & done
wait $S; RS=$?
kill $(jobs -p) 2>/dev/null
grep -ah "\[q\]\|FAIL\|PASS" scratch/q_round_srv.log
if grep -aE "SCRIPT ERROR|^ERROR:" scratch/q_round_*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use" | head -5 | grep -q .; then echo "log errors"; RS=1; fi
exit $RS
