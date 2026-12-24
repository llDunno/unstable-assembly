#!/bin/bash
# Keep The Lights On over the network: dedicated server, two clients and a late client on the Bunker.
# Passes when every client shows the same lit lamps and gaps as the server. Usage: tests/v4_grid_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-33694}
mkdir -p scratch
A="--no-save --map=bunker --mode=laststand --laststand_variant=1 --rule-scale=0.12 --test=res://tests/v4_grid_net.gd"
timeout 90 ./gd run -- --server --port=$P $A --role=server > scratch/v4n_s.log 2>&1 &
for i in $(seq 1 60); do grep -q listening scratch/v4n_s.log 2>/dev/null && break; sleep 0.5; done
for n in 1 2; do timeout 80 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Bot$n $A --role=client --report_at=30 > scratch/v4n_c$n.log 2>&1 & done
sleep 18
timeout 70 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Late $A --role=late --report_at=12 > scratch/v4n_l.log 2>&1
wait
FS=$(grep -h " FP " scratch/v4n_s.log | tail -1 | sed 's/.* FP //')
SAME=1
for f in scratch/v4n_c1.log scratch/v4n_c2.log scratch/v4n_l.log; do
	FC=$(grep -h " FP " $f | tail -1 | sed 's/.* FP //')
	echo "$f: $FC"
	[ -n "$FS" ] && [ "$FS" = "$FC" ] || SAME=0
done
echo "server: $FS"
grep -h "v4_gridnet" scratch/v4n_*.log | grep -v " FP " | sort | uniq -c
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/v4n_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string\|PagedAllocator\|Pages in use" | wc -l)
echo "same view: $SAME, error lines: $ERR"
[ "$SAME" = 1 ] && [ "$ERR" = 0 ] && echo "== v4_grid_net PASSED" || { echo "== v4_grid_net FAILED"; exit 1; }
