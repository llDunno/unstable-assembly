#!/bin/bash
# Script UI over loopback: a dedicated server and two clients (Bot1 first, Bot2 late). Usage: tests/sui_net.sh [port]. Ports 35010-35019.
cd "$(dirname "$0")/../.." || exit 2
PORT=${1:-35010}
LOG=$PWD/scratch/sui_net_logs
mkdir -p "$LOG" scratch/appdata_sui_net
find "$LOG" -name '*.log' -delete
export APPDATA="$PWD/scratch/appdata_sui_net"
T=res://tests/sui_net.gd
timeout 110 ./gd run -- --server --map=flatgrass --port=$PORT --no-save --rule-scale=0.2 --test=$T > "$LOG/server.log" 2>&1 &
SP=$!
sleep 5
timeout 100 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot1 --test=$T > "$LOG/bot1.log" 2>&1 &
for i in $(seq 1 600); do grep -q "phase2-ready" "$LOG/server.log" 2>/dev/null && break; sleep 0.1; done
timeout 90 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot2 --test=$T > "$LOG/bot2.log" 2>&1 &
wait $SP; RC=$?
sleep 1
grep -aE "^\[b\]" "$LOG/server.log" | grep -av "ok  "
echo "--- bot1"; grep -aE "^\[b\] (FAIL|.*RESULT)" "$LOG/bot1.log"
echo "--- bot2"; grep -aE "^\[b\] (FAIL|.*RESULT)" "$LOG/bot2.log"
ERR=$(grep -ahE "SCRIPT ERROR|^ERROR:|Parse Error" "$LOG"/*.log | grep -avE "max channels|leaked at exit|still in use at exit|Unreferenced static string|Pages in use" | wc -l)
echo "server exit code $RC, error lines: $ERR"
FAILS=$(grep -ah "^\[b\] FAIL" "$LOG"/*.log | wc -l)
echo "failed checks: $FAILS ($(grep -ah '^\[b\] ok' "$LOG"/*.log | wc -l) ok)"
[ "$RC" = 0 ] && [ "$ERR" = 0 ] && [ "$FAILS" = 0 ]
