#!/bin/bash
# tests/l5_lesson_net.sh [port]: a dedicated server in lesson 1, one client from the start and one that joins late.
cd "$(dirname "$0")/../.." || exit 2
P=${1:-31430}; L=.soak/l5-lesson; rm -rf "$L"; mkdir -p "$L"
timeout 80 ./gd run -- --server --port=$P --map=lesson_physics --mode=sandbox --no-save --test=res://tests/l5_lesson_server.gd > $L/server.log 2>&1 &
for i in $(seq 40); do grep -q listening $L/server.log && break; sleep 0.3; done
timeout 60 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Early --role=early --test=res://tests/l5_lesson_client.gd > $L/early.log 2>&1 &
sleep 12
timeout 60 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Late --role=late --test=res://tests/l5_lesson_client.gd > $L/late.log 2>&1 &
wait
grep -h "\[l5net\]" $L/*.log
grep -hE "SCRIPT ERROR|ERROR:" -A2 $L/*.log | grep -v "max channels" | head -10
grep -h "\[l5net\]" $L/*.log | grep -q FAIL && exit 1
[ $(grep -h "PASS" $L/*.log | wc -l) -eq 3 ] || exit 1
