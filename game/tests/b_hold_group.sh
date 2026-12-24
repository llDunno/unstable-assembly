#!/bin/bash
# Welded group held by a remote client: stretch between the held prop and the props welded to it.
# Usage: tests/b_hold_group.sh <label> [lag_ms] [port] [members]
cd "$(dirname "$0")/../.." || exit 2
LABEL=${1:-run}; LAG=${2:-60}; PORT=${3:-30110}; N=${4:-2}
OUT=$PWD/deliver/curves; mkdir -p "$OUT"; LOG=$PWD/.b_hold_logs; mkdir -p "$LOG"
T=res://tests/b_hold.gd
timeout 150 ./gd run -- --server --map=void --port=$PORT --no-save --lag=$LAG --test=$T > "$LOG/gserver.log" 2>&1 &
SP=$!
sleep 4
timeout 140 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Hold --label=$LABEL --lag=$LAG --group=$N --out=$OUT --test=$T > "$LOG/gclient.log" 2>&1
kill $SP 2>/dev/null; wait $SP 2>/dev/null
grep -E "^\[hold\]|SCRIPT ERROR|^ERROR" "$LOG/gclient.log" "$LOG/gserver.log"
