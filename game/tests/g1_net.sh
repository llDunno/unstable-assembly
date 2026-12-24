#!/bin/bash
# Depth wave 2 over the network: a dedicated server, a client who climbs, walks through a bush and rides a plank, a late joiner.
# Usage: tests/g1_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-32920}
mkdir -p scratch
timeout 100 ./gd run -- --server --map=void --port=$P --no-save --test=res://tests/g1_net.gd --role=server > scratch/g1_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/g1_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 85 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=GClient --test=res://tests/g1_net.gd --role=client > scratch/g1_net_c.log 2>&1 &
C=$!
for i in $(seq 1 120); do grep -q "waiting for the late joiner" scratch/g1_net_c.log 2>/dev/null && break; sleep 0.5; done
timeout 40 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=GLate --test=res://tests/g1_net.gd --role=late > scratch/g1_net_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "g1_net" scratch/g1_net_s.log scratch/g1_net_c.log scratch/g1_net_l.log
FS=$(grep -h "FINGERPRINT" scratch/g1_net_s.log | head -1 | sed 's/.*FINGERPRINT //')
FC=$(grep -h "FINGERPRINT" scratch/g1_net_l.log | head -1 | sed 's/.*FINGERPRINT //')
SAME=0; [ -n "$FS" ] && [ "$FS" = "$FC" ] && SAME=1
echo "server: $FS"; echo "late:   $FC"; echo "same view: $SAME"
# a correction while the test itself teleports the player into place does not count; none may follow once the climb has begun
CORR=$(awk '/the player stands at the ladder|ladder climbed/{f=1} f && /corrected/' scratch/g1_net_s.log | wc -l)
echo "corrections by the server after the climb: $CORR"
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/g1_net_*.log | grep -v "max channels\|leaked at exit\|Unreferenced static\|BUG: Unreferenced" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$SAME" = 1 ] && [ "$ERR" = 0 ] && [ "$CORR" = 0 ] && echo "== g1_net PASSED" || { echo "== g1_net FAILED"; exit 1; }
