#!/bin/bash
# Wardrobe end to end: character, made item, Store, sharing, files and codes, block, restart. Run from the work folder:
#   bash game/tests/x0_e2e.sh [port]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-27900}
mkdir -p scratch
W=$(cygpath -m "$PWD")/scratch
rm -rf "${W:?}/x0" "${W:?}/x0_s1"
mkdir -p "$W/x0"
LOG=scratch/x0_logs
mkdir -p "$LOG"
find "$LOG" -name '*.log' -delete
common="--no-ui --no-save --flags=$W/x0"
srv() { # name port expect
  timeout 170 ./gd run -- --server --port=$2 --no-save --beacon=false --srole=$1 --expect=$3 --share-dir=$W/x0_s1 --custom_looks=open --admin_password=secret --map=void --mode=sandbox --test=res://tests/x0_e2e_server.gd > $LOG/$1.srv.log 2>&1 &
  for i in $(seq 1 80); do grep -q "listening" $LOG/$1.srv.log 2>/dev/null && break; sleep 0.5; done
}
cli() { # role name [port]
  timeout 160 ./gd run -- $common --identity=$1 --name=$2 --role=$1 ${3:+--connect=127.0.0.1:$3} --wardrobe-dir=user://x0_$1 --test=res://tests/x0_e2e_client.gd > $LOG/$1.log 2>&1 &
}
waitflag() { for i in $(seq 1 400); do [ -f "$W/x0/$1" ] && return 0; sleep 0.5; done; return 1; }
srv s1 $P 4; S1=$!
cli ben Ben $P; PB=$!
sleep 3
cli ada Ada $P; PA=$!
cli boss Boss $P; PS=$!
cli cy Cy; PC=$!
waitflag ben_worn || echo "no ben_worn"
cli dan Dan $P; PD=$!
RC=0
for p in $PA $PB $PS $PD $PC; do wait $p || RC=1; done
wait $S1 || RC=1
# restart on the same folder: the block must still be there
srv s2 $((P+1)) 1; S2=$!
cli eve Eve $((P+1)); PE=$!
wait $PE || RC=1
wait $S2 || RC=1
cat $LOG/*.log | grep -E "^\[e2e\]" | grep -E "FAIL|PASS"
grep -hE "SCRIPT ERROR" $LOG/*.log | head
echo "x0_e2e exit $RC"
exit $RC
