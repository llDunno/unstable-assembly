#!/bin/bash
# L1 on a listen host: the host process plays (no window, no UI), one client votes, one joins late. About 40 s.
# Run from the work folder: bash game/tests/l1_listen.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-31060}; L=scratch/l1_listen; mkdir -p $L; rm -f $L/host.log $L/c.log $L/late.log
timeout 80 ./gd run -- --no-ui --host --no-save --port=$P --map=arena --mode=brawl --rule-scale=0.5 --test=res://tests/l1_listen_host.gd > $L/host.log 2>&1 &
HP=$!
for i in $(seq 1 60); do grep -q "listening\|session map" $L/host.log 2>/dev/null && break; sleep 0.5; done
C="--no-ui --no-save --connect=127.0.0.1:$P --stay=1 --limit=60 --test=res://tests/l1_client.gd"
timeout 70 ./gd run -- $C --name=Voter --expect=double_speed,slippery --vote=1 > $L/c.log 2>&1 &
sleep 14
timeout 60 ./gd run -- $C --name=Late --expect=double_speed,slippery > $L/late.log 2>&1 &
wait $HP; RS=$?
sleep 1; kill $(jobs -p) 2>/dev/null
grep -ah "\[l1\]" $L/host.log; grep -ah "\[l1c\] OK\|FAIL" $L/c.log $L/late.log | cut -c1-150
for f in $L/c.log $L/late.log; do grep -aq "\[l1c\] OK" $f || { echo "client $f did not see the twists"; RS=1; }; done
if grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels" | head -5 | grep -q .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR:" -A2 $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|unref" | head; RS=1; fi
exit $RS
