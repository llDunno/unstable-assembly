#!/bin/bash
# The maker leaves while another player wears the item: a late joiner must still get it. Run from the work folder:
#   bash game/tests/x4_orphan.sh [port]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-27950}
mkdir -p scratch
W=$(cygpath -m "$PWD")/scratch
rm -rf "${W:?}/x4o" "${W:?}/x4o_s"
mkdir -p "$W/x4o"
LOG=scratch/x4o_logs
mkdir -p "$LOG"
find "$LOG" -name '*.log' -delete
common="--no-ui --no-save --flags=$W/x4o"
timeout 170 ./gd run -- --server --port=$P --no-save --beacon=false --expect=2 --share-dir=$W/x4o_s --custom_looks=open --map=void --mode=sandbox --test=res://tests/x4_server.gd > $LOG/srv.log 2>&1 &
S=$!
for i in $(seq 1 80); do grep -q "listening" $LOG/srv.log 2>/dev/null && break; sleep 0.5; done
cli() { timeout 150 ./gd run -- $common --identity=$1 --name=$2 --role=$1 --connect=127.0.0.1:$P --wardrobe-dir=user://x4o_$1 --test=res://tests/x4_client.gd > $LOG/$1.log 2>&1 & }
cli ada Ada; PA=$!
cli ben Ben; PB=$!
RC=0
for i in $(seq 1 240); do [ -f "$W/x4o/ada_left" ] && break; sleep 0.5; done
sleep 3
cli dan Dan; PD=$!
for p in $PA $PB $PD; do wait $p || RC=1; done
wait $S || RC=1
cat $LOG/*.log | grep -E "^\[x4\]" | grep -E "FAIL|PASS|ok "
grep -hE "SCRIPT ERROR" $LOG/*.log | head
echo "x4_orphan exit $RC"
exit $RC
