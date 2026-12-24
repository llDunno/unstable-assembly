#!/bin/bash
# V3: the same scenarios with a listen host: the host process plays (no window, no UI drawn), one client picks and listens, one joins late.
# Run from the work folder: bash game/tests/v3_listen.sh [port] [only=a,b]   Log in scratch/v3_listen/.
cd "$(dirname "$0")/../.."
P=${1:-33670}; ONLY=${2:-}; L=scratch/v3_listen; rm -rf $L; mkdir -p $L
S="--no-ui --host --no-save --beacon=false --port=$P --rule-scale=0.1 --mode=fortwars --map=arena --players=2"
[ -n "$ONLY" ] && S="$S --only=${ONLY#only=}"
timeout 560 ./gd run -- $S --test=res://tests/v3_server.gd > $L/host.log 2>&1 &
HP=$!
for i in $(seq 1 60); do grep -q "listening\|session map" $L/host.log 2>/dev/null && break; sleep 0.5; done
C="--no-ui --no-save --connect=127.0.0.1:$P --limit=500 --test=res://tests/v3_client.gd"
timeout 520 ./gd run -- $C --name=Alpha --pick=1 --listen=1 > $L/a.log 2>&1 &
for i in $(seq 1 900); do grep -q "LATE-NOW" $L/host.log 2>/dev/null && break; sleep 0.5; done
timeout 500 ./gd run -- $C --name=Late > $L/late.log 2>&1 &
wait $HP; RS=$?
sleep 1; kill $(jobs -p) 2>/dev/null
grep -ah "\[v3\]" $L/host.log
echo "--- late client:"; grep -ah "\[v3c\] rv" $L/late.log | head -6 | cut -c1-200
for k in "skystack|tower" "koth|hill" "gungame|rungs"; do grep -aq "\[v3c\] rv $k" $L/late.log || { echo "late client never saw $k"; [ -z "$ONLY" ] && RS=1; }; done
if grep -aE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|PagedAllocator" | head -5 | grep -q .; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR:" -A3 $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|PagedAllocator" | head -20; RS=1; fi
exit $RS
