#!/bin/bash
# tests/q2_stale_deny.sh [port]: a late BLOCK_DENY of an earlier session must not change the new world. Run from the work folder (the one with ./gd).
cd "$(dirname "$0")/../.." || exit 2
P=${1:-33836}; mkdir -p scratch
timeout 100 ./gd run -- --server --port=$P --no-save --map=flatgrass --mode=sandbox --test=res://tests/q2_stale_deny.gd > scratch/q2_deny_server.log 2>&1 &
S=$!
for i in $(seq 60); do grep -q listening scratch/q2_deny_server.log && break; sleep 0.5; done
timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Deny --test=res://tests/q2_stale_deny.gd > scratch/q2_deny_client.log 2>&1 &
C=$!
wait $S; echo "server exit $?"; wait $C; echo "client exit $?"
grep -h "q2_deny" scratch/q2_deny_server.log scratch/q2_deny_client.log
grep -q "q2_deny\] PASS" scratch/q2_deny_server.log && echo "== q2_stale_deny PASSED" || { echo "== q2_stale_deny FAILED"; exit 1; }
