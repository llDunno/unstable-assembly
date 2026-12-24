#!/bin/bash
# The Ground Leaves over the network: dedicated server, two clients and a late client on the Wasteland.
# Passes when every client holds the voxel world the server froze with and no log has an error. Usage: tests/v4_ground_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-33692}
mkdir -p scratch
A="--no-save --map=wasteland --mode=lastzone --lastzone_variant=1 --rule-scale=0.12 --test=res://tests/v4_ground_net.gd"
timeout 110 ./gd run -- --server --port=$P $A --role=server > scratch/v4g_s.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q listening scratch/v4g_s.log 2>/dev/null && break; sleep 0.5; done
for n in 1 2; do timeout 100 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Bot$n $A --role=client > scratch/v4g_c$n.log 2>&1 & done
sleep 14
timeout 90 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Late $A --role=late > scratch/v4g_l.log 2>&1
L=$?
wait
FS=$(grep -h "FINGERPRINT" scratch/v4g_s.log | head -1 | sed 's/.*FINGERPRINT \([0-9]*\).*/\1/')
SAME=1
for f in scratch/v4g_c1.log scratch/v4g_c2.log scratch/v4g_l.log; do
	FC=$(grep -h "FINGERPRINT" $f | head -1 | sed 's/.*FINGERPRINT \([0-9]*\).*/\1/')
	echo "$f: $FC (server $FS)"
	[ -n "$FS" ] && [ "$FS" = "$FC" ] || SAME=0
done
grep -h "v4_gnet" scratch/v4g_*.log | sort | uniq -c | head -20
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/v4g_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string\|PagedAllocator" | wc -l)
echo "same world: $SAME, error lines: $ERR"
[ "$SAME" = 1 ] && [ "$ERR" = 0 ] && echo "== v4_ground_net PASSED" || { echo "== v4_ground_net FAILED"; exit 1; }
