#!/bin/bash
# Multi-process n_net scenarios (weapons, late): tests/n_net.sh [weapons|late]. Logs in n_logs/. Exit 0 = pass.
cd "$(dirname "$0")/../.."
mkdir -p n_logs
PB=${PB:-25810}   # PB=33500 keeps a run inside a port range
declare -A PORT=([weapons]=$PB [late]=$((PB+1)))
declare -A BOTS=([weapons]="Shooter:shooter Target:target" [late]="Early:early Late:late")
list=${@:-weapons late}
for scn in $list; do
  rm -f n_logs/$scn.*.log
  port=${PORT[$scn]}
  timeout 160 ./gd run -- --server --port=$port --no-save --map=void --sandbox_damage=1 --test=res://tests/n_net.gd --scn=$scn > n_logs/$scn.server.log 2>&1 &
  sleep 3
  for b in ${BOTS[$scn]}; do
    n=${b%%:*}; r=${b##*:}
    timeout 150 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$port --name=$n --test=res://tests/n_net.gd --scn=$scn --role=$r > n_logs/$scn.$n.log 2>&1 &
    [ $scn = late ] && [ $n = Early ] && sleep 12
  done
done
wait
fail=0
for scn in $list; do
  for f in n_logs/$scn.*.log; do
    grep -E "SCRIPT ERROR|ERROR:" $f | grep -v "max channels\|BUG: Unref\|leaked at exit\|Pages in use" > /dev/null && { echo "!! errors in $f"; grep -E "SCRIPT ERROR|ERROR:" -A2 $f | grep -v "BUG: Unref\|leaked at exit\|Pages in use" | head -10; fail=1; }
    grep -E "^\[n\]" $f | grep -E "FAIL|RESULT|ok " 
    grep -q "RESULT PASS" $f || fail=1
  done
done
[ $fail = 0 ] && echo "== n_net PASSED" || echo "== n_net FAILED"
exit $fail
