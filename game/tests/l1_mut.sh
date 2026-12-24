#!/bin/bash
# L1 mutators: a dedicated Brawl server, two clients that watch the twists arrive, a late joiner. About 70 s.
# Run from the work folder: bash game/tests/l1_mut.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-31010}; L=scratch/l1_mut; rm -rf $L; mkdir -p $L
S="--no-save --beacon=false --rule-scale=0.15 --mode=brawl --map=arena --test=res://tests/l1_mut_server.gd"
timeout 110 ./gd run -- --server --port=$P $S > $L/server.log 2>&1 &
SP=$!
for i in $(seq 1 60); do grep -q "listening" $L/server.log 2>/dev/null && break; sleep 0.5; done
for n in A B; do timeout 100 ./gd run -- --no-ui --no-save --name=Watch$n --connect=127.0.0.1:$P --twist=1 --expect=low_gravity,no_jumping --stay=1 --limit=95 --test=res://tests/l1_client.gd > $L/c$n.log 2>&1 & done
sleep 11
timeout 90 ./gd run -- --no-ui --no-save --name=Late --connect=127.0.0.1:$P --expect=low_gravity,no_jumping --stay=1 --limit=95 --test=res://tests/l1_client.gd > $L/late.log 2>&1 &
wait $SP; RS=$?
sleep 1; kill $(jobs -p) 2>/dev/null
grep -ah "\[l1\]" $L/server.log; grep -ah "\[l1c\]" $L/c*.log $L/late.log
for f in $L/cA.log $L/cB.log $L/late.log; do grep -aq "\[l1c\] OK" $f || { echo "client $f did not see the twists"; RS=1; }; done
if grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use" | head -5 | grep -q .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use" | head; RS=1; fi
exit $RS
