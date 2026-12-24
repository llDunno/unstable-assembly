#!/bin/bash
# Falling debris over the network: a dedicated server, a client and a late client. Usage: tests/p4_net.sh [port] [stream]
# With a second argument "stream" the server runs the streamed Frontier world (512x128x512).
# Passes when both clients ended with the debris and blocks the server froze with.
cd "$(dirname "$0")/../.."
P=${1:-32660}
MAP="--map=void"; ST=0
if [ "$2" = "stream" ]; then
  rm -rf scratch/p4_net_world; MAP="--map=frontier --world-size=512x128x512 --world-dir=$(cygpath -m "$PWD/scratch/p4_net_world") --seed=4242"; ST=1
fi
mkdir -p scratch
timeout 100 ./gd run -- --server $MAP --port=$P --no-save --test=res://tests/p4_net.gd --role=server --stream=$ST > scratch/p4_net_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/p4_net_s.log 2>/dev/null && break; sleep 0.5; done
timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=PClient --test=res://tests/p4_net.gd --role=client --stream=$ST > scratch/p4_net_c.log 2>&1 &
C=$!
sleep 24
timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=PLate --test=res://tests/p4_net.gd --role=late --stream=$ST > scratch/p4_net_l.log 2>&1
L=$?
wait $C; CR=$?
wait $S; SR=$?
echo "client $CR, late $L, server $SR"
grep -h "p4_net" scratch/p4_net_s.log scratch/p4_net_c.log scratch/p4_net_l.log
FS=$(grep -h "FINGERPRINT" scratch/p4_net_s.log | head -1 | sed 's/.*FINGERPRINT //')
FC=$(grep -h "FINGERPRINT" scratch/p4_net_c.log | head -1 | sed 's/.*FINGERPRINT //')
FL=$(grep -h "FINGERPRINT" scratch/p4_net_l.log | head -1 | sed 's/.*FINGERPRINT //')
SAME=0; [ -n "$FS" ] && [ "$FS" = "$FC" ] && [ "$FS" = "$FL" ] && SAME=1
echo "server: $FS"; echo "client: $FC"; echo "late:   $FL"; echo "same view: $SAME"
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/p4_net_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static" | wc -l)
echo "error lines: $ERR"
[ "$CR" = 0 ] && [ "$L" = 0 ] && [ "$SR" = 0 ] && [ "$SAME" = 1 ] && [ "$ERR" = 0 ] && echo "== p4_net PASSED" || { echo "== p4_net FAILED"; exit 1; }
