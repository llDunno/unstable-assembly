#!/bin/bash
# A client answers a click before the server's reply (the client is windowed on the invisible desktop: real mouse events need a window). Usage: tests/b_feel_net.sh [port]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-30030}
mkdir -p .b_feel_logs
T=res://tests/b_feel_net.gd
timeout 90 ./gd run -- --server --map=void --port=$P --no-save --lag=60 --test=$T > .b_feel_logs/server.log 2>&1 &
SP=$!
sleep 4
./gd shot 60 -- --no-ui --connect=127.0.0.1:$P --name=Feel --lag=60 --test=$T > /dev/null 2>&1
cp shot.log .b_feel_logs/client.log
grep -q 'RESULT PASS' .b_feel_logs/client.log; RC=$?
kill $SP 2>/dev/null; wait $SP 2>/dev/null
grep -E "^\[b\]|SCRIPT ERROR" .b_feel_logs/client.log
exit $RC
