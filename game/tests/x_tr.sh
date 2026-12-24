#!/bin/bash
# Regression: Turncoat must not leak the killer (DEATH attacker, kills/score blip, replay events). usage: game/tests/x_tr.sh [port]
cd "$(dirname "$0")/../.."
P=${1:-28304}; L=scratch/xtr; rm -rf $L; mkdir -p $L
timeout 120 ./gd run -- --server --port=$P --no-save --beacon=false --mode=traitor --map=town --test=res://tests/x_tr_server.gd > $L/srv.log 2>&1 &
S=$!
for i in $(seq 60); do grep -q listening $L/srv.log && break; sleep 0.5; done
for n in Obs B1 B2; do
  timeout 100 ./gd run -- --no-ui --no-save --name=$n --connect=127.0.0.1:$P --test=res://tests/x_tr_client.gd > $L/$n.log 2>&1 &
  sleep 2
done
wait $S; sleep 2; wait
cat $L/srv.log | grep "^\[x\]"
rc=0
grep -q "WIRE DEATH" $L/Obs.log || { echo "FAIL the observer never saw a death (scenario did not run)"; rc=1; }
for n in Obs B1 B2; do
  if grep -E "WIRE DEATH victim=[0-9]+ attacker=[1-9]|WIRE KILLS|REPLAY death victim=[0-9]+ attacker=[1-9]" $L/$n.log; then echo "FAIL $n learned the killer"; rc=1; fi
done
grep -q "PASS server credit hidden" $L/srv.log || rc=1
[ $rc = 0 ] && echo "PASS turncoat hides the killer"
exit $rc
