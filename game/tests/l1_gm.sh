#!/bin/bash
# L1 Game Master, ballot and options: dedicated Brawl server plus three clients (Boss acts as Game Master, P1 and P2 vote). About 45 s.
# Run from the work folder: bash game/tests/l1_gm.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-31030}; L=scratch/l1_gm; rm -rf $L; mkdir -p $L
S="--no-save --beacon=false --rule-scale=0.3 --mode=brawl --map=arena --test=res://tests/l1_gm_server.gd"
timeout 100 ./gd run -- --server --port=$P $S > $L/server.log 2>&1 &
SP=$!
for i in $(seq 1 60); do grep -q "listening" $L/server.log 2>/dev/null && break; sleep 0.5; done
C="--no-ui --no-save --connect=127.0.0.1:$P --stay=1 --limit=80 --test=res://tests/l1_client.gd"
timeout 95 ./gd run -- $C --name=Boss --expect=gm --act=explosion > $L/boss.log 2>&1 &
for n in P1 P2; do timeout 95 ./gd run -- $C --name=$n --expect=gm,ballot --vote=1 > $L/$n.log 2>&1 & done
wait $SP; RS=$?
sleep 1; kill $(jobs -p) 2>/dev/null
grep -ah "\[l1\]" $L/server.log; grep -ah "\[l1c\] OK\|FAIL" $L/boss.log $L/P1.log $L/P2.log | cut -c1-150
for f in $L/boss.log $L/P1.log $L/P2.log; do grep -aq "\[l1c\] OK" $f || { echo "client $f did not see what it expected"; RS=1; }; done
if grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels" | head -5 | grep -q .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR:" -A1 $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|unref" | head; RS=1; fi
exit $RS
