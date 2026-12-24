#!/bin/bash
# The Base Turns On You over the network: dedicated server, three clients and a late client on the Bunker.
# Passes when every client shows lights out and locked doors as the server does and only the saboteur's client opened the console. Usage: tests/v4_base_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-33698}
mkdir -p scratch
A="--no-save --map=bunker --mode=traitor --turncoat_variant=1 --rule-scale=0.12 --test=res://tests/v4_base_net.gd"
timeout 100 ./gd run -- --server --port=$P $A --role=server > scratch/v4b_s.log 2>&1 &
for i in $(seq 1 60); do grep -q listening scratch/v4b_s.log 2>/dev/null && break; sleep 0.5; done
for n in 1 2 3; do timeout 90 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Bot$n $A --role=client --report_at=36 > scratch/v4b_c$n.log 2>&1 & done
sleep 20
timeout 80 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Late $A --role=late --report_at=14 > scratch/v4b_l.log 2>&1
wait
FS=$(grep -h " FP " scratch/v4b_s.log | tail -1 | sed 's/.* FP //')
SAME=1
for f in scratch/v4b_c1.log scratch/v4b_c2.log scratch/v4b_c3.log scratch/v4b_l.log; do
	FC=$(grep -h " FP " $f | tail -1 | sed 's/.* FP //')
	echo "$f: $FC"
	[ -n "$FS" ] && [ "$FS" = "$FC" ] || SAME=0
done
echo "server: $FS"
OPENED=$(grep -h "CONSOLE_OPEN" scratch/v4b_c*.log scratch/v4b_l.log | grep -c "my role saboteur")
OTHER=$(grep -h "CONSOLE_OPEN" scratch/v4b_c*.log scratch/v4b_l.log | grep -vc "my role saboteur")
CLOSED=$(grep -h "CONSOLE_CLOSED_FAR" scratch/v4b_c*.log scratch/v4b_l.log | wc -l)
echo "panels that closed when the player walked away: $CLOSED"
echo "console opened by saboteur clients: $OPENED, by others: $OTHER"
grep -h "v4_basenet" scratch/v4b_*.log | grep -v " FP " | sort | uniq -c
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/v4b_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string\|PagedAllocator\|Pages in use" | wc -l)
echo "same view: $SAME, error lines: $ERR"
[ "$SAME" = 1 ] && [ "$OPENED" = 1 ] && [ "$OTHER" = 0 ] && [ "$CLOSED" = 1 ] && [ "$ERR" = 0 ] && echo "== v4_base_net PASSED" || { echo "== v4_base_net FAILED"; exit 1; }
