#!/bin/bash
# V3 round variants: a dedicated server plays every variant's round against two real clients; a third joins late.
# Run from the work folder: bash game/tests/v3_net.sh [port] [only=a,b]   Ports 33660-33689. Log in scratch/v3_net/.
cd "$(dirname "$0")/../.."
P=${1:-33660}; ONLY=${2:-}; L=scratch/v3_net; rm -rf $L; mkdir -p $L
S="--no-save --beacon=false --rule-scale=0.1 --mode=fortwars --map=arena"
[ -n "$ONLY" ] && S="$S --only=${ONLY#only=}"
timeout 560 ./gd run -- --server --port=$P $S --test=res://tests/v3_server.gd > $L/server.log 2>&1 &
SP=$!
for i in $(seq 1 60); do grep -q "listening" $L/server.log 2>/dev/null && break; sleep 0.5; done
C="--no-ui --no-save --connect=127.0.0.1:$P --limit=500 --test=res://tests/v3_client.gd"
timeout 520 ./gd run -- $C --name=Alpha --pick=1 --listen=1 > $L/a.log 2>&1 &
timeout 520 ./gd run -- $C --name=Bravo --pick=2 > $L/b.log 2>&1 &
for i in $(seq 1 900); do grep -q "LATE-NOW" $L/server.log 2>/dev/null && break; sleep 0.5; done
timeout 500 ./gd run -- $C --name=Late > $L/late.log 2>&1 &
wait $SP; RS=$?
sleep 1; kill $(jobs -p) 2>/dev/null
grep -ah "\[v3\]" $L/server.log
grep -ah "\[v3c\]" $L/a.log | head -60 | cut -c1-230
echo "--- late client:"; grep -ah "\[v3c\] rv" $L/late.log | head -12 | cut -c1-200
for k in "skystack|tower" "koth|hill" "gungame|rungs"; do grep -aq "\[v3c\] rv $k" $L/late.log || { echo "late client never saw $k"; [ -z "$ONLY" ] && RS=1; }; done
if grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|PagedAllocator" | head -5 | grep -q .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR:" -A3 $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|PagedAllocator" | head -20; RS=1; fi
exit $RS
