#!/bin/bash
# tests/p_real.sh <map> <mode> <port> [bots] [scn]   run from the work folder or anywhere
cd "$(dirname "$0")/../.." || exit 2
M=$1; O=$2; P=$3; N=${4:-4}; SCN=${5:-}; L=.preal/$O-$P; rm -rf "$L"; mkdir -p "$L"
SC=""; [ -n "$SCN" ] && SC="--scn=$SCN"
timeout 105 ./gd run -- --server --port=$P --no-save --rule-scale=0.2 --map=$M --mode=$O --bots=$N $SC --test=res://tests/p_real_server.gd > $L/server.log 2>&1 &
for i in $(seq 60); do grep -q listening $L/server.log && break; sleep 0.3; done
for i in $(seq $N); do
  X=""; [ "$SCN" = leave ] && [ $i = $N ] && X="--leave_after=10"
  timeout 100 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=PBot$i $X --test=res://tests/p_real_bot.gd > $L/bot$i.log 2>&1 &
done
wait
grep -h "\[test\]" $L/server.log | grep -v "ok   " 
grep -hE "SCRIPT ERROR|ERROR:" -A2 $L/*.log | grep -v "max channels" | grep -v enet_packet_peer | grep -vE "^--" | head -12
for i in $(seq $N); do grep -h "\[bot\]" $L/bot$i.log | tail -1; done | sort | uniq -c
