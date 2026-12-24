#!/bin/bash
# Forge wearables end to end: a dedicated server and four clients (three with a window on the hidden desktop). Run from the work folder:
#   bash game/tests/j1_e2e.sh [port]        pictures go to deliver/j1/
cd "$(dirname "$0")/../.." || exit 2
P=${1:-32210}
mkdir -p scratch deliver/j1
W=$(cygpath -m "$PWD")/scratch
rm -rf "${W:?}/j1" "${W:?}/j1_s"
mkdir -p "$W/j1" scratch/j1_logs
LOG=scratch/j1_logs
find "$LOG" -name '*.log' -delete
find deliver/j1 -name '*.png' -delete
srv() {
  timeout 460 ./gd run -- --server --port=$P --no-save --beacon=false --expect=4 --share-dir=$W/j1_s --custom_looks=open --map=flatgrass --mode=sandbox --flags=$W/j1 --deadline=450 --test=res://tests/j1_e2e_server.gd > $LOG/server.log 2>&1 &
  for i in $(seq 1 80); do grep -q "listening" $LOG/server.log 2>/dev/null && break; sleep 0.5; done
}
shot_cli() { # role name extra...
  local r=$1 n=$2; shift 2
  ./gd shot 440 --log-file $W/j1_logs/$r.godot.log -- --no-save --identity=$r --name=$n --role=$r --flags=$W/j1 --connect=127.0.0.1:$P --deadline=430 --test=res://tests/j1_e2e_client.gd "$@" > $LOG/$r.log 2>&1 &
}
srv; S=$!
shot_cli ada Ada
sleep 6
shot_cli ben Ben --bake-skew=1
shot_cli cy Cy
timeout 440 ./gd run -- --no-ui --no-save --identity=dee --name=Dee --role=dee --flags=$W/j1 --connect=127.0.0.1:$P --bake-ms=0 --deadline=430 --test=res://tests/j1_e2e_client.gd > $LOG/dee.log 2>&1 &
D=$!
RC=0
wait $D || RC=1
wait $S || RC=1
sleep 3
for r in ada ben cy dee; do grep -aqE "PASS j1_e2e $r:" $LOG/$r.log $LOG/$r.godot.log 2>/dev/null || { echo "no PASS from $r"; RC=1; }; done
grep -aq "PASS j1_e2e server" $LOG/server.log || RC=1
grep -ahE "^\[j1\]" $LOG/*.log | grep -aE "FAIL|PASS" | sort | uniq
grep -ahE "SCRIPT ERROR|^ERROR:" $LOG/*.log | grep -avE "leaked at exit|still in use|max channels|BUG: Unreferenced" | head
echo "j1_e2e exit $RC"
exit $RC
