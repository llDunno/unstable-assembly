#!/bin/bash
# Team V6: s_run.sh on this team's ports (33762-33767) and logs in scratch/v6s_*: tests/v6_surf_run.sh <full|anticheat|forge|lab|practice> [map]. Exit 0 = pass.
cd "$(dirname "$0")/../.."
scn=$1; map=${2:-surf_light}; mode=slipstream
[ "$scn" = lab ] && { map=flatgrass; mode=sandbox; }
declare -A PORT=([full]=33762 [anticheat]=33763 [forge]=33764 [soak]=33765 [lab]=33766 [practice]=33767)
declare -A BOTS=([full]="Runner:runner" [anticheat]="Legit:legit Speedy:speedy Tele:tele Flyer:flyer" [forge]="Forger:forger" [lab]="Builder:builder" [practice]="Racer:racer Practicer:practicer Watcher:watcher")
declare -A LIMIT=([full]=58 [anticheat]=30 [forge]=24 [lab]=30 [practice]=30)
port=${PORT[$scn]}
mkdir -p scratch; rm -f scratch/v6s_$scn.*.log
timeout $((LIMIT[$scn]+8)) ./gd run -- --server --port=$port --no-save --map=$map --mode=$mode --rule-scale=0.12 --test=res://tests/s_game.gd --scn=$scn --limit=${LIMIT[$scn]} > scratch/v6s_$scn.server.log 2>&1 &
sleep 4
pids=()
for b in ${BOTS[$scn]}; do
  n=${b%%:*}; r=${b##*:}
  timeout $((LIMIT[$scn]+4)) ./gd run -- --no-ui --no-save --connect=127.0.0.1:$port --name=$n --test=res://tests/s_game.gd --scn=$scn --role=$r --limit=${LIMIT[$scn]} > scratch/v6s_$scn.$n.log 2>&1 &
  pids+=($!)
done
if [ "$scn" = lab ]; then
  sleep 9
  timeout 20 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$port --name=Viewer --test=res://tests/s_game.gd --scn=$scn --role=viewer --limit=18 > scratch/v6s_$scn.Viewer.log 2>&1 &
fi
if [ "$scn" = full ]; then
  sleep 22
  timeout $((LIMIT[$scn]-20)) ./gd run -- --no-ui --no-save --connect=127.0.0.1:$port --name=Late --test=res://tests/s_game.gd --scn=$scn --role=late --limit=$((LIMIT[$scn]-24)) > scratch/v6s_$scn.Late.log 2>&1 &
fi
wait
fail=0
for f in scratch/v6s_$scn.*.log; do
  grep -E "SCRIPT ERROR|ERROR:|FAIL" $f > /dev/null && { echo "!! problems in $f"; grep -E "SCRIPT ERROR|ERROR:|FAIL" -A3 $f | head -20; fail=1; }
  grep -E "\[test\]|\[surf\]" $f
  grep -q "\[test\] PASS" $f || { echo "!! no PASS in $f"; fail=1; }
done
[ $fail = 0 ] && echo "== $scn PASSED" || echo "== $scn FAILED"
exit $fail
