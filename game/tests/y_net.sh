#!/bin/bash
# tests/y_net.sh <mode> <port> : dedicated server + 3 bots, one of which leaves, and one late joiner. From the work folder.
cd "$(dirname "$0")/../.." || exit 2
MODE=${1:-lastzone}; PORT=${2:-26450}; L=.ynet/$MODE; rm -rf "$L"; mkdir -p "$L"
A="--no-save --mode=$MODE --map=wasteland --rule-scale=0.12 --test=res://tests/y_net.gd"
timeout 90 ./gd run -- --server --port=$PORT $A --limit=60 > $L/server.log 2>&1 &
for i in $(seq 40); do grep -q listening $L/server.log && break; sleep 0.3; done
for i in 1 2 3 4; do timeout 80 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Bot$i $A --limit=70 $( [ $i = 4 ] && echo --leave-at=12 ) > $L/bot$i.log 2>&1 & done
sleep 11
timeout 60 ./gd run -- --no-ui --connect=127.0.0.1:$PORT --name=Late $A --limit=45 > $L/late.log 2>&1 &
wait
grep -h "\[ynet\]" $L/*.log | sort | uniq -c
grep -hE "SCRIPT ERROR|^ERROR:" -A2 $L/*.log | grep -v "BUG\|leaked\|Pages" | head -20
grep -q "PASS server" $L/server.log
