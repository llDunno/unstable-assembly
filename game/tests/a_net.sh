#!/bin/bash
# Multi-process voxel test: dedicated server on meadow, a client that edits, a client that drops mid-download,
# and a late client that joins during an edit storm. Run from the work folder (the one containing ./gd):
#   bash game/tests/a_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-25110}
mkdir -p scratch
timeout 100 ./gd run -- --server --port=$P --no-save --test=res://tests/a_net_server.gd > scratch/net_server.log 2>&1 &
SERVER=$!
for i in $(seq 1 60); do grep -q "listening" scratch/net_server.log 2>/dev/null && break; sleep 0.5; done
client() { timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=$1 --role=$2 --test=res://tests/a_net_client.gd > scratch/net_client_$2.log 2>&1; echo "client $2 exit $?"; }
client Edit edit &
A=$!
sleep 1.5
client Drop drop &
C=$!
wait $A
client Late late
wait $C
wait $SERVER
echo "server exit $?"
grep -h "a_net" scratch/net_server.log scratch/net_client_edit.log scratch/net_client_drop.log scratch/net_client_late.log | grep -v "^$"
if grep -l -E "SCRIPT ERROR|ERROR:|FAIL" scratch/net_*.log; then echo "== a_net FAILED"; exit 1; fi
echo "== a_net PASSED"
