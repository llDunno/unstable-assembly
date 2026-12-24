#!/bin/bash
# A listen host (also a player) and one guest over loopback. Usage: tests/l2_listen.sh [port]
cd "$(dirname "$0")/../.." || exit 2
PORT=${1:-31140}
LOG=$PWD/.l2_listen_logs
mkdir -p "$LOG"
find "$LOG" -name '*.log' -delete
T=res://tests/l2_listen.gd
timeout 90 ./gd run -- --no-ui --host --map=flatgrass --port=$PORT --no-save --rule-scale=0.1 --test=$T > "$LOG/host.log" 2>&1 &
HP=$!
sleep 5
timeout 80 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Guest --test=$T > "$LOG/guest.log" 2>&1 &
wait $HP; RC=$?
sleep 1
grep -E "^\[b\]" "$LOG/host.log" | grep -v "ok  "
echo "--- guest"; grep -E "^\[b\] (FAIL|.*RESULT)" "$LOG/guest.log"
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" "$LOG"/*.log | grep -vE "max channels|leaked at exit|still in use at exit|Unreferenced static string|Pages in use" | wc -l)
echo "host exit code $RC, error lines: $ERR"
FAILS=$(grep -h "^\[b\] FAIL" "$LOG"/*.log | wc -l)
echo "failed checks: $FAILS ($(grep -h '^\[b\] ok' "$LOG"/*.log | wc -l) ok)"
[ "$RC" = 0 ] && [ "$ERR" = 0 ] && [ "$FAILS" = 0 ]
