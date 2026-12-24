#!/bin/bash
# L1 challenge night: a dedicated server that starts in Sandbox, two clients that watch the podium. About 60 s.
# Run from the work folder: bash game/tests/l1_night.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-31040}; L=scratch/l1_night; rm -rf $L; mkdir -p $L
timeout 110 ./gd run -- --server --port=$P --no-save --beacon=false --mode=sandbox --map=meadow --test=res://tests/l1_night_server.gd > $L/server.log 2>&1 &
SP=$!
for i in $(seq 1 60); do grep -q "listening" $L/server.log 2>/dev/null && break; sleep 0.5; done
C="--no-ui --no-save --connect=127.0.0.1:$P --stay=1 --limit=100 --test=res://tests/l1_client.gd"
timeout 105 ./gd run -- $C --name=P1 --expect=podium > $L/P1.log 2>&1 &
timeout 105 ./gd run -- $C --name=P2 --expect=night > $L/P2.log 2>&1 &
wait $SP; RS=$?
sleep 1; kill $(jobs -p) 2>/dev/null
grep -ah "\[l1\]" $L/server.log; grep -ah "\[l1c\] OK\|FAIL" $L/P1.log $L/P2.log | cut -c1-170
for f in $L/P1.log $L/P2.log; do grep -aq "\[l1c\] OK" $f || { echo "client $f did not see what it expected"; RS=1; }; done
if grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels" | head -5 | grep -q .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR:" -A1 $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|unref" | head; RS=1; fi
exit $RS
