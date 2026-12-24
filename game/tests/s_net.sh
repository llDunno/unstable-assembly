#!/bin/bash
# The simulation over the network: a dedicated server, a client and a late client. Usage: tests/s_net.sh [port]
# Passes when both clients ended with the fingerprint (burning cells, water, sand) the server froze with.
cd "$(dirname "$0")/../.."
P=${1:-27140}
mkdir -p scratch
timeout 90 ./gd run -- --server --map=void --port=$P --no-save --test=res://tests/s_net.gd --role=server > scratch/s_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/s_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 70 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=SClient --test=res://tests/s_net.gd --role=client > scratch/s_net_c.log 2>&1 &
C=$!
sleep 18
timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=SLate --test=res://tests/s_net.gd --role=late > scratch/s_net_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "s_net" scratch/s_net_s.log scratch/s_net_c.log scratch/s_net_l.log
FS=$(grep -h "FINGERPRINT" scratch/s_net_s.log | head -1 | sed 's/.*FINGERPRINT //')
FC=$(grep -h "FINGERPRINT" scratch/s_net_c.log | head -1 | sed 's/.*FINGERPRINT //')
FL=$(grep -h "FINGERPRINT" scratch/s_net_l.log | head -1 | sed 's/.*FINGERPRINT //')
SAME=0; [ -n "$FS" ] && [ "$FS" = "$FC" ] && [ "$FS" = "$FL" ] && SAME=1
echo "server: $FS"; echo "client: $FC"; echo "late:   $FL"; echo "same view: $SAME"
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/s_net_*.log | grep -v "max channels\|leaked at exit" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$SAME" = 1 ] && [ "$ERR" = 0 ] && echo "== s_net PASSED" || { echo "== s_net FAILED"; exit 1; }
