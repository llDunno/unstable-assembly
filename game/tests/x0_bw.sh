#!/bin/bash
# Bandwidth of looks: a dedicated server and 16 differently dressed bots. Run from the work folder: bash game/tests/x0_bw.sh [port]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-27945}
mkdir -p scratch
LOG=scratch/x0_bw
mkdir -p "$LOG"
find "$LOG" -name '*.log' -delete
timeout 150 ./gd run -- --server --port=$P --no-save --beacon=false --expect=16 --net-stats --custom_looks=open --map=void --mode=sandbox --test=res://tests/x0_bw_server.gd > $LOG/server.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q "listening" $LOG/server.log 2>/dev/null && break; sleep 0.5; done
for i in $(seq 0 15); do
  timeout 100 ./gd run -- --no-ui --no-save --identity=bw$i --name=Bot$i --idx=$i --connect=127.0.0.1:$P --wardrobe-dir=user://x0_bw$i --test=res://tests/x0_bw_client.gd > $LOG/bot$i.log 2>&1 &
  sleep 0.3
done
wait
grep -h "\[bw\]" $LOG/server.log
grep -hE "SCRIPT ERROR" $LOG/*.log | head -5
grep -h "FAIL" $LOG/*.log | head
