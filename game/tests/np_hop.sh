#!/bin/bash
# Hop speed over a real connection with 150 ms and 2 % loss. Cases: run (a long curve), ledges (six one-block ledges), crouch (crouch while hopping at speed), crouchjump (one crouch jump keeps its speed),
# turn (hard turns in the air, rule on only), each with the rule on and off. Usage: tests/np_hop.sh [port] [case...]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-35244}
shift
CASES=${*:-run ledges crouch crouchjump turn}
export APPDATA="$PWD/scratch/appdata"; mkdir -p "$APPDATA" scratch/np_hop
T=res://tests/np_hop.gd
RC=0
for CASE in $CASES; do
for MODE in on off; do
  [ $CASE = turn ] && [ $MODE = off ] && continue
  if [ $MODE = on ]; then SRV=""; else SRV="--rule_bhop=off"; fi
  timeout 240 ./gd run -- --server --map=flatgrass --mode=sandbox --port=$P --no-save $SRV --test=$T > scratch/np_hop/server_${CASE}_$MODE.log 2>&1 &
  SP=$!
  sleep 5
  timeout 220 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Hop --test=$T --expect=$MODE --case=$CASE > scratch/np_hop/client_${CASE}_$MODE.log 2>&1
  R=$?
  kill $SP 2>/dev/null; wait $SP 2>/dev/null
  echo "--- $CASE, rule $MODE (client exit $R)"
  grep -a "np_hop\|SCRIPT ERROR" scratch/np_hop/client_${CASE}_$MODE.log | grep -av "t=.*speed.*hop"
  grep -a "corrected" scratch/np_hop/server_${CASE}_$MODE.log | head -3
  grep -ac "corrected" scratch/np_hop/server_${CASE}_$MODE.log | sed 's/^/server corrections logged: /'
  [ $R = 0 ] || RC=1
  P=$((P+1))
done
done
exit $RC
