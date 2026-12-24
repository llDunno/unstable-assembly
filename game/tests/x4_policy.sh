#!/bin/bash
# Settled server, block and unblock, and a hostile client. Run from the work folder:   bash game/tests/x4_policy.sh [port]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-27960}
mkdir -p scratch
W=$(cygpath -m "$PWD")/scratch
rm -rf "${W:?}/x4p" "${W:?}/x4p_s"
mkdir -p "$W/x4p"
LOG=scratch/x4p_logs
mkdir -p "$LOG"
find "$LOG" -name '*.log' -delete
common="--no-ui --no-save --flags=$W/x4p"
timeout 175 ./gd run -- --server --port=$P --no-save --beacon=false --expect=3 --share-dir=$W/x4p_s --custom_looks=settled --custom_looks_settle=0.1 --admin_password=secret --map=void --mode=sandbox --test=res://tests/x4_server.gd > $LOG/srv.log 2>&1 &
S=$!
for i in $(seq 1 80); do grep -q "listening" $LOG/srv.log 2>/dev/null && break; sleep 0.5; done
cli() { timeout 165 ./gd run -- $common --identity=$1 --name=$2 --role=$1 --connect=127.0.0.1:$P --wardrobe-dir=user://x4p_$1 --test=res://tests/x4_client.gd > $LOG/$1.log 2>&1 & }
cli sue Sue; P1=$!
cli boss Boss; P2=$!
cli evil Evil; P3=$!
RC=0
for p in $P1 $P2 $P3; do wait $p || RC=1; done
wait $S || RC=1
cat $LOG/*.log | grep -E "^\[x4\]" | grep -E "FAIL|PASS|ok "
grep -hE "SCRIPT ERROR|ERROR:" $LOG/*.log | head
echo "x4_policy exit $RC"
exit $RC
