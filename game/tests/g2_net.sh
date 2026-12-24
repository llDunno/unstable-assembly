#!/bin/bash
# The comfort layer over the network: a dedicated server, a client and a late client. Usage: tests/g2_net.sh [port]
# Passes when all three ended with the fingerprint (hour, held emotes, blocks) and every role said PASS.
cd "$(dirname "$0")/../.."
P=${1:-32945}
mkdir -p scratch
rm -f scratch/g2_net_*.log
timeout 100 ./gd run -- --server --map=void --port=$P --no-save --test=res://tests/g2_net.gd --role=server > scratch/g2_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/g2_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 90 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=GClient --test=res://tests/g2_net.gd --role=client > scratch/g2_net_c.log 2>&1 &
C=$!
sleep 22
timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=GLate --test=res://tests/g2_net.gd --role=late > scratch/g2_net_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "g2_net" scratch/g2_net_s.log scratch/g2_net_c.log scratch/g2_net_l.log | grep -v FINGERPRINT
FS=$(grep -h "FINGERPRINT" scratch/g2_net_s.log | head -1 | sed 's/.*FINGERPRINT //')
FC=$(grep -h "FINGERPRINT" scratch/g2_net_c.log | head -1 | sed 's/.*FINGERPRINT //')
FL=$(grep -h "FINGERPRINT" scratch/g2_net_l.log | head -1 | sed 's/.*FINGERPRINT //')
SAME=0; [ -n "$FS" ] && [ "$FS" = "$FC" ] && [ "$FS" = "$FL" ] && SAME=1
echo "server: $FS"; echo "client: $FC"; echo "late:   $FL"; echo "same view: $SAME"
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/g2_net_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string\|RID allocations\|Pages in use" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$SAME" = 1 ] && [ "$ERR" = 0 ] && echo "== g2_net PASSED" || { echo "== g2_net FAILED"; exit 1; }
