#!/bin/bash
# Co-editing across processes: a server and two bots. Usage: tests/m_net.sh [port]
cd "$(dirname "$0")/../.." || exit 2
PORT=${1:-26220}
LOG=$PWD/.m_net_logs
mkdir -p "$LOG"; rm -f "$LOG"/*.log
T=res://tests/m_net.gd
timeout 100 ./gd run -- --server --map=flatgrass --port=$PORT --no-save --test=$T > "$LOG/server.log" 2>&1 &
SP=$!
sleep 4
timeout 80 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot1 --test=$T > "$LOG/bot1.log" 2>&1 &
sleep 1
timeout 80 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot2 --test=$T > "$LOG/bot2.log" 2>&1 &
for i in $(seq 1 300); do grep -q "Bot2 DEF forge_.*bake=true" "$LOG/bot2.log" 2>/dev/null && break; sleep 0.2; done
sleep 1
timeout 60 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot3 --test=$T > "$LOG/bot3.log" 2>&1 &
wait $SP; RC=$?
sleep 1
grep -hE "^\[m\]" "$LOG/server.log" "$LOG/bot1.log" "$LOG/bot2.log" "$LOG/bot3.log"
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" "$LOG"/*.log | grep -v "BUG: Unreferenced\|leaked\|Pages in use\|RID alloc" | wc -l)
S=$(grep -h "SERVER HASH" "$LOG/server.log" | sed 's/.*SERVER HASH //')
B1=$(grep -h "Bot1 HASH" "$LOG/bot1.log" | sed 's/.*Bot1 HASH //')
B2=$(grep -h "Bot2 HASH" "$LOG/bot2.log" | sed 's/.*Bot2 HASH //')
B3=$(grep -h "Bot3 HASH" "$LOG/bot3.log" | sed 's/.*Bot3 HASH //')
echo "server: $S"; echo "bot1:   $B1"; echo "bot2:   $B2"; echo "bot3 (joined late): $B3"
echo "server exit code $RC, error lines: $ERR"
FAIL=$(grep -h "\] FAIL" "$LOG"/*.log | wc -l)
[ "$RC" = 0 ] && [ "$ERR" = 0 ] && [ "$FAIL" = 0 ] && [ -n "$S" ] && [ "$S" = "$B1" ] && [ "$S" = "$B2" ] && [ "$S" = "$B3" ] && grep -q "Bot3 DEF forge_.*bake=true" "$LOG/bot3.log" && grep -q "Bot1 DEF forge_" "$LOG/bot1.log" && grep -q "Bot2 DEF forge_.*bake=true" "$LOG/bot2.log" && echo "m_net PASS" && exit 0
echo "m_net FAIL"; exit 1
