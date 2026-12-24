#!/bin/bash
# Physgun handling measurement. Usage: tests/b_hold.sh <label> [lag_ms] [port]  (host run, then dedicated server + one client)
cd "$(dirname "$0")/../.." || exit 2
LABEL=${1:-run}; LAG=${2:-60}; PORT=${3:-30010}
OUT=$PWD/deliver/curves; mkdir -p "$OUT"; LOG=$PWD/.b_hold_logs; mkdir -p "$LOG"; rm -f "$LOG"/*.log
T=res://tests/b_hold.gd
timeout 120 ./gd run -- --host --map=void --port=$PORT --no-ui --no-save --label=$LABEL --out=$OUT --test=$T > "$LOG/host.log" 2>&1
grep -E "^\[hold\]|SCRIPT ERROR|^ERROR" "$LOG/host.log"
PORT=$((PORT+1))
timeout 150 ./gd run -- --server --map=void --port=$PORT --no-save --lag=$LAG --test=$T > "$LOG/server.log" 2>&1 &
SP=$!
sleep 4
timeout 140 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Hold --label=$LABEL --lag=$LAG --out=$OUT --test=$T > "$LOG/client.log" 2>&1
kill $SP 2>/dev/null; wait $SP 2>/dev/null
grep -E "^\[hold\]|SCRIPT ERROR|^ERROR" "$LOG/client.log" "$LOG/server.log"
