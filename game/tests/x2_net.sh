#!/bin/bash
# Wardrobe network test: dedicated server and two bots over loopback. Usage: tests/x2_net.sh [open|off|teams] [port]
cd "$(dirname "$0")/../.." || exit 2
SCEN=${1:-open}
PORT=${2:-27710}
LOG=$PWD/.x2_net_logs/$SCEN
mkdir -p "$LOG"
find "$LOG" -name '*.log' -delete
T=res://tests/x2_net.gd
EXTRA="--map=void --mode=sandbox"
[ "$SCEN" = teams ] && EXTRA="--map=arena --mode=fortwars"
CL=open; [ "$SCEN" = off ] && CL=off
timeout 85 ./gd run -- --server $EXTRA --port=$PORT --no-save --custom_looks=$CL --wardrobe-dir=user://x2_net_server_$SCEN --scenario=$SCEN --test=$T > "$LOG/server.log" 2>&1 &
SP=$!
sleep 5
timeout 75 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot1 --no-save --wardrobe-dir=user://x2_net_bot1_$SCEN --scenario=$SCEN --test=$T > "$LOG/bot1.log" 2>&1 &
B1=$!
for i in $(seq 1 100); do grep -q "Bot1 sent a look" "$LOG/bot1.log" 2>/dev/null && break; sleep 0.2; done
sleep 4
timeout 60 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot2 --no-save --wardrobe-dir=user://x2_net_bot2_$SCEN --scenario=$SCEN --test=$T > "$LOG/bot2.log" 2>&1 &
B2=$!
wait $B2; R2=$?
wait $B1; R1=$?
wait $SP; RS=$?
for f in server bot1 bot2; do echo "--- $f"; grep -E "^\[x2\]" "$LOG/$f.log"; done
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" "$LOG"/*.log | wc -l)
FAILS=$(grep -h "^\[x2\] FAIL" "$LOG"/*.log | wc -l)
echo "exit codes server $RS bot1 $R1 bot2 $R2, error lines: $ERR, failed checks: $FAILS"
[ "$RS" = 0 ] && [ "$R1" = 0 ] && [ "$R2" = 0 ] && [ "$ERR" = 0 ] && [ "$FAILS" = 0 ]
