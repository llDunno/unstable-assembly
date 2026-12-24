#!/bin/bash
# Dedicated server + two clients over loopback. Usage: tests/l2_net.sh [port]
cd "$(dirname "$0")/../.." || exit 2
PORT=${1:-31110}
LOG=$PWD/.l2_net_logs
mkdir -p "$LOG"
find "$LOG" -name '*.log' -delete
T=res://tests/l2_net.gd
timeout 100 ./gd run -- --server --map=flatgrass --port=$PORT --no-save --rule-scale=0.1 --test=$T > "$LOG/server.log" 2>&1 &
SP=$!
sleep 4
timeout 90 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot1 --test=$T > "$LOG/bot1.log" 2>&1 &
for i in $(seq 1 600); do grep -q "phase2-ready" "$LOG/server.log" 2>/dev/null && break; sleep 0.1; done
timeout 80 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot2 --test=$T > "$LOG/bot2.log" 2>&1 &
wait $SP; RC=$?
sleep 1
grep -E "^\[b\]" "$LOG/server.log" | grep -v "ok  " 
echo "--- bot1"; grep -E "^\[b\] (FAIL|.*RESULT)" "$LOG/bot1.log"
echo "--- bot2"; grep -E "^\[b\] (FAIL|.*RESULT)" "$LOG/bot2.log"
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" "$LOG"/*.log | grep -vE "max channels|leaked at exit|still in use at exit|Unreferenced static string|Pages in use" | wc -l)
echo "server exit code $RC, error lines: $ERR"
FAILS=$(grep -h "^\[b\] FAIL" "$LOG"/*.log | wc -l)
echo "failed checks: $FAILS ($(grep -h '^\[b\] ok' "$LOG"/*.log | wc -l) ok)"
[ "$RC" = 0 ] && [ "$ERR" = 0 ] && [ "$FAILS" = 0 ]
