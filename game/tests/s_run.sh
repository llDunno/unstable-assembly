#!/bin/bash
# Runs one Slipstream scenario: tests/s_run.sh <full|anticheat|forge> [map]. Logs go to ../s_logs/. Exit 0 = pass.
cd "$(dirname "$0")/../.."
scn=$1; map=${2:-surf_light}; mode=slipstream
[ "$scn" = lab ] && { map=flatgrass; mode=sandbox; }
declare -A PORT=([full]=26500 [anticheat]=26501 [forge]=26502 [soak]=26503 [lab]=26504 [practice]=26505)
declare -A BOTS=([full]="Runner:runner" [anticheat]="Legit:legit Speedy:speedy Tele:tele Flyer:flyer" [forge]="Forger:forger" [lab]="Builder:builder" [practice]="Racer:racer Practicer:practicer Watcher:watcher")
declare -A LIMIT=([full]=58 [anticheat]=30 [forge]=24 [lab]=30 [practice]=30)
port=${SPORT:-${PORT[$scn]}}   # SPORT: another port (teams that own other ports)
mkdir -p s_logs; rm -f s_logs/$scn.*.log
timeout $((LIMIT[$scn]+22)) ./gd run -- --server --port=$port --no-save --map=$map --mode=$mode --rule-scale=0.12 --test=res://tests/s_game.gd --scn=$scn --limit=${LIMIT[$scn]} > s_logs/$scn.server.log 2>&1 &
sleep 4
pids=()
for b in ${BOTS[$scn]}; do
  n=${b%%:*}; r=${b##*:}
  timeout $((LIMIT[$scn]+4)) ./gd run -- --no-ui --no-save --connect=127.0.0.1:$port --name=$n --test=res://tests/s_game.gd --scn=$scn --role=$r --limit=${LIMIT[$scn]} > s_logs/$scn.$n.log 2>&1 &
  pids+=($!)
done
if [ "$scn" = lab ]; then
  sleep 9
  timeout 20 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$port --name=Viewer --test=res://tests/s_game.gd --scn=$scn --role=viewer --limit=18 > s_logs/$scn.Viewer.log 2>&1 &
fi
if [ "$scn" = full ]; then
  sleep 22
  timeout $((LIMIT[$scn]-20)) ./gd run -- --no-ui --no-save --connect=127.0.0.1:$port --name=Late --test=res://tests/s_game.gd --scn=$scn --role=late --limit=$((LIMIT[$scn]-24)) > s_logs/$scn.Late.log 2>&1 &
fi
wait
fail=0
for f in s_logs/$scn.*.log; do
  grep -E "SCRIPT ERROR|ERROR:|FAIL" $f > /dev/null && { echo "!! problems in $f"; grep -E "SCRIPT ERROR|ERROR:|FAIL" -A3 $f | head -20; fail=1; }
  grep -E "\[test\]|\[surf\]" $f
  grep -q "\[test\] PASS" $f || { echo "!! no PASS in $f"; fail=1; }
done
[ $fail = 0 ] && echo "== $scn PASSED" || echo "== $scn FAILED"
exit $fail
