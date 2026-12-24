#!/bin/bash
# Server + two clients over loopback. Usage: tests/b_net.sh [port]
cd "$(dirname "$0")/../.." || exit 2
PORT=${1:-25210}
LOG=$PWD/.b_net_logs
mkdir -p "$LOG"
find "$LOG" -name '*.log' -delete
T=res://tests/b_net.gd
timeout 90 ./gd run -- --server --map=void --port=$PORT --no-save --max_props_per_player=34 --disconnect_cleanup=3 --force_sleep=4 --test=$T > "$LOG/server.log" 2>&1 &
SP=$!
sleep 4
timeout 80 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot1 --test=$T > "$LOG/bot1.log" 2>&1 &
for i in $(seq 1 600); do grep -q "phase2-ready" "$LOG/server.log" 2>/dev/null && break; sleep 0.1; done
timeout 70 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot2 --test=$T > "$LOG/bot2.log" 2>&1 &
wait $SP; RC=$?
sleep 1
grep -E "^\[b\]" "$LOG/server.log"
echo "--- bot1"; grep -E "^\[b\]" "$LOG/bot1.log"
echo "--- bot2"; grep -E "^\[b\]" "$LOG/bot2.log"
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" "$LOG"/*.log | wc -l)
echo "server exit code $RC, error lines: $ERR"
FAILS=$(grep -h "^\[b\] FAIL" "$LOG"/*.log | wc -l)
echo "failed checks: $FAILS"
[ "$RC" = 0 ] && [ "$ERR" = 0 ] && [ "$FAILS" = 0 ]
