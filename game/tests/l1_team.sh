#!/bin/bash
# L1 regression: Game Master seat in Fort Wars, ballot vote of a player who left. About 25 s.
# Run from the work folder: bash game/tests/l1_team.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-31040}; L=scratch/l1_team; rm -rf $L; mkdir -p $L
S="--no-save --beacon=false --rule-scale=0.3 --mode=fortwars --map=arena --test=res://tests/l1_team_server.gd"
timeout 70 ./gd run -- --server --port=$P $S > $L/server.log 2>&1 &
SP=$!
for i in $(seq 1 60); do grep -q "listening" $L/server.log 2>/dev/null && break; sleep 0.5; done
C="--no-ui --no-save --connect=127.0.0.1:$P --stay=1 --limit=45 --test=res://tests/l1_client.gd"
for n in Boss P1; do timeout 60 ./gd run -- $C --name=$n > $L/$n.log 2>&1 & done
wait $SP; RS=$?
sleep 1; kill $(jobs -p) 2>/dev/null
grep -ah "\[l1\]" $L/server.log
if grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels" | head -5 | grep -q .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR:" -A1 $L/*.log | head; RS=1; fi
exit $RS
