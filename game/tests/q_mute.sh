#!/bin/bash
# Q 0.3: mute / block / chat switch / vote kick / report with one dedicated server and three clients.
# Run from the work folder: bash game/tests/q_mute.sh
cd "$(dirname "$0")/../.."
mkdir -p scratch
P=26010
timeout 110 ./gd run -- --server --port=$P --no-save --beacon=false --admin_password=secret --votekick_min_age=0 > scratch/q_mute_srv.log 2>&1 &
S=$!
for i in $(seq 1 60); do grep -q "listening" scratch/q_mute_srv.log 2>/dev/null && break; sleep 0.5; done
RC=0
for r in ann:Ann bee:Bee cee:Cee; do
  timeout 100 ./gd run -- --no-ui --no-save --name=${r#*:} --role=${r%%:*} --connect=127.0.0.1:$P --test=res://tests/q_mute_client.gd > scratch/q_mute_${r%%:*}.log 2>&1 &
  sleep 1.2
done
wait $(jobs -p | grep -v "^$S$") 2>/dev/null
kill $S 2>/dev/null; wait $S 2>/dev/null
grep -ah "FAIL\|PASS" scratch/q_mute_ann.log scratch/q_mute_bee.log scratch/q_mute_cee.log
grep -ah "\[report\]" scratch/q_mute_srv.log || { echo "FAIL no [report] line in the server log"; RC=1; }
grep -aq "FAIL" scratch/q_mute_ann.log scratch/q_mute_bee.log scratch/q_mute_cee.log && RC=1
if grep -aE "SCRIPT ERROR|^ERROR:" scratch/q_mute_*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use" | head -5 | grep -q .; then echo "log errors"; RC=1; fi
for r in ann bee cee; do grep -aq "PASS q_mute $r" scratch/q_mute_$r.log || { echo "FAIL $r did not pass"; RC=1; }; done
exit $RC
