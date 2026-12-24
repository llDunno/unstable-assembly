#!/bin/bash
# V2 on a dedicated server: signal blocks, a ghost plan and a broken wall reach two clients, one of them joining late. About 75 s.
# Run from the work folder: bash game/tests/v2_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-33640}; L=scratch/v2_net; rm -rf $L; mkdir -p $L
S="--no-save --beacon=false --map=flatgrass --mode=sandbox --test=res://tests/v2_net_server.gd"
timeout 110 ./gd run -- --server --port=$P $S > $L/server.log 2>&1 &
SP=$!
for i in $(seq 1 60); do grep -q "listening" $L/server.log 2>/dev/null && break; sleep 0.5; done
timeout 90 ./gd run -- --no-ui --no-save --name=BuilderA --connect=127.0.0.1:$P --ask=1 --stay=1 --limit=80 --test=res://tests/v2_net_client.gd > $L/cA.log 2>&1 &
sleep 18
timeout 80 ./gd run -- --no-ui --no-save --name=LateB --connect=127.0.0.1:$P --stay=1 --limit=60 --test=res://tests/v2_net_client.gd > $L/late.log 2>&1 &
wait $SP; RS=$?
sleep 1; kill $(jobs -p) 2>/dev/null
grep -ah "\[v2s\]" $L/server.log; grep -ah "\[v2c\]" $L/cA.log $L/late.log
for f in $L/cA.log $L/late.log; do grep -aq "\[v2c\] OK" $f || { echo "client $f did not see everything"; RS=1; }; done
if grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels" | head -5 | grep -q .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels" | head; RS=1; fi
exit $RS
