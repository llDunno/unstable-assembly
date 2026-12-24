#!/bin/bash
# Runs one C scenario: tests/c_run.sh <move|anticheat|combat|fall|explode>. Writes logs to ../c_logs/. Exit 0 = pass.
cd "$(dirname "$0")/../.."
scn=$1
PB=${PB:-25300}   # PB=32140 keeps a run inside a team's port range
declare -A PORT=([move]=$((PB+1)) [anticheat]=$((PB+2)) [combat]=$((PB+3)) [fall]=$((PB+4)) [explode]=$((PB+5)))
declare -A BOTS=([move]="BotA:a BotB:b" [anticheat]="Speedy:speed Tele:tele Flood:flood" [combat]="Shooter:shooter Target:target" [fall]="Faller:idle" [explode]="Boom:idle")
port=${PORT[$scn]}
mkdir -p c_logs; rm -f c_logs/$scn.*.log
timeout 50 ./gd run -- --server --port=$port --no-save --map=void --sandbox_damage=1 --test=res://tests/c_game.gd --scn=$scn > c_logs/$scn.server.log 2>&1 &
sleep 3
pids=()
for b in ${BOTS[$scn]}; do
  n=${b%%:*}; r=${b##*:}
  timeout 45 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$port --name=$n --test=res://tests/c_game.gd --scn=$scn --role=$r > c_logs/$scn.$n.log 2>&1 &
  pids+=($!)
done
wait
fail=0
for f in c_logs/$scn.*.log; do
  grep -E "SCRIPT ERROR|ERROR:|FAIL" $f > /dev/null && { echo "!! problems in $f"; grep -E "SCRIPT ERROR|ERROR:|FAIL" -A3 $f | head -20; fail=1; }
  grep -E "\[test\]" $f
  grep -q "\[test\] PASS" $f || { echo "!! no PASS in $f"; fail=1; }
done
[ $fail = 0 ] && echo "== $scn PASSED" || echo "== $scn FAILED"
exit $fail
