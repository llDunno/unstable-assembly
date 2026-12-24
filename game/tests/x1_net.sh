#!/bin/bash
# Dedicated server plus client for the wardrobe content check. Run from the work folder: bash game/tests/x1_net.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-27610}
mkdir -p scratch
timeout 90 ./gd run -- --server --port=$P --no-save --test=res://tests/x1_net_server.gd > scratch/x1_server.log 2>&1 &
SERVER=$!
for i in $(seq 1 60); do grep -q "listening" scratch/x1_server.log 2>/dev/null && break; sleep 0.5; done
timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Wearer --test=res://tests/x1_net_client.gd > scratch/x1_client.log 2>&1
echo "client exit $?"
wait $SERVER
echo "server exit $?"
grep -h "x1_net" scratch/x1_server.log scratch/x1_client.log
if grep -E "SCRIPT ERROR|ERROR:|FAIL" scratch/x1_server.log scratch/x1_client.log | grep -v "BUG: Unref\|leaked\|PagedAlloc"; then echo "== x1_net FAILED"; exit 1; fi
echo "== x1_net PASSED"
