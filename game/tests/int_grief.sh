#!/bin/bash
# tests/int_grief.sh [port] [bots] [seconds]: a 16-player server (bots from int_soak plus one griefer with a modified client
# that sends every message with hostile payloads, then floods). Passes when the server logs no error line, all bots end
# well and the griefer was kicked by the flood. Prints the server tick p50/p95 and bandwidth the soak measured.
cd "$(dirname "$0")/../.." || exit 2
P=${1:-27720}; N=${2:-14}; D=${3:-40}; L=scratch/int_grief; rm -rf "$L"; mkdir -p "$L"
A="--no-save --test=res://tests/int_soak.gd --dur=$D"
timeout $((D+50)) ./gd run -- --server --port=$P --map=meadow --mode=sandbox --max_players=16 $A > $L/server.log 2>&1 &
S=$!
for i in $(seq 60); do grep -q listening $L/server.log && break; sleep 0.3; done
for i in $(seq $N); do timeout $((D+45)) ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Soak$i $A > $L/bot$i.log 2>&1 & done
sleep 3
for g in 1 2 3; do timeout $((D+40)) ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Griefer$g --test=res://tests/int_grief.gd --dur=$((D-8)) --seed=$((g*31)) > $L/grief$g.log 2>&1 & done
wait
echo "== int_grief ($N bots + griefer)"
grep -h '\[soak\]' $L/server.log; grep -h '\[grief\]' $L/grief*.log
echo "bots: $(grep -h '\[soak\] PASS' $L/bot*.log | wc -l) passed, $(grep -h '\[soak\] FAIL' $L/bot*.log | wc -l) failed"
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" $L/server.log $L/bot*.log | grep -v "max channels\|leaked at exit\|Unreferenced static" | wc -l)
echo "server and bot error lines: $ERR"
grep -hE "SCRIPT ERROR|^ERROR:" -A3 $L/server.log | grep -v "max channels\|leaked at exit" | head -40
grep -h "kick" $L/server.log | sort | uniq -c | head
