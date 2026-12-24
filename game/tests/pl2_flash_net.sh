#!/bin/bash
# Server + two headless clients over loopback: Actor paints, Watch must see the flash (tests/pl2_flash_net.gd). Usage: tests/pl2_flash_net.sh [port]
cd "$(dirname "$0")/../.." || exit 2
PORT=${1:-34460}
LOG=$PWD/scratch/pl2_flash_net; mkdir -p "$LOG"; rm -f "$LOG"/*.log
T=res://tests/pl2_flash_net.gd
timeout 120 ./gd run -- --server --map=flatgrass --mode=sandbox --port=$PORT --no-save --net-stats --test=$T > "$LOG/server.log" 2>&1 &
SP=$!
sleep 6
timeout 100 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$PORT --name=Actor --test=$T > "$LOG/actor.log" 2>&1 &
sleep 4
timeout 100 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$PORT --name=Watch --test=$T > "$LOG/watch.log" 2>&1 &
wait
grep -ah "^\[pl2n\]" "$LOG/server.log" "$LOG/actor.log" "$LOG/watch.log"
grep -ahE "SCRIPT ERROR|^ERROR:" "$LOG"/*.log | head -5
