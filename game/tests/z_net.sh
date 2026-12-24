#!/bin/bash
# Real client against a Barricade server on UDP 26601. Run from the work folder: bash game/tests/z_net.sh
cd "$(dirname "$0")/../.."
mkdir -p scratch_logs
timeout 70 ./gd run -- --server --port=26601 --no-save --mode=barricade --rule-scale=0.1 --test=res://tests/z_net_server.gd > scratch_logs/net_server.log 2>&1 &
sleep 6
timeout 55 ./gd run -- --no-ui --no-save --connect=127.0.0.1:26601 --name=NetBot --test=res://tests/z_net_client.gd > scratch_logs/net_client.log 2>&1
wait
grep -h "\[test\]" scratch_logs/net_server.log scratch_logs/net_client.log
grep -h "SCRIPT ERROR" scratch_logs/net_*.log | head
