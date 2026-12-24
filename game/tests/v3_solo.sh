#!/bin/bash
# V3: every variant with one player alone (they step aside, the hill stays). A dedicated server and one client. About 60 s.
# Run from the work folder: bash game/tests/v3_solo.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-33664}; L=scratch/v3_solo; rm -rf $L; mkdir -p $L
timeout 200 ./gd run -- --server --port=$P --no-save --beacon=false --rule-scale=0.1 --mode=fortwars --map=arena --players=1 --test=res://tests/v3_server.gd > $L/server.log 2>&1 &
SP=$!
for i in $(seq 1 60); do grep -q "listening" $L/server.log 2>/dev/null && break; sleep 0.5; done
timeout 190 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Solo --limit=180 --test=res://tests/v3_client.gd > $L/c.log 2>&1 &
wait $SP; RS=$?
sleep 1; kill $(jobs -p) 2>/dev/null
grep -ah "\[v3\]" $L/server.log
if grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|PagedAllocator" | head -5 | grep -q .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR:" -A3 $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|PagedAllocator" | head -20; RS=1; fi
exit $RS
