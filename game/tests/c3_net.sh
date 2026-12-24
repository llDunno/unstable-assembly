#!/bin/bash
# C3: what other players see of an actor, over a real connection.
#   dedicated: dedicated server, actor, late joiner (joins during the actor's emote)     usage: bash game/tests/c3_net.sh dedicated [port]
#   listen:    listen host (also the observer) and the actor
cd "$(dirname "$0")/../.." || exit 2
SCN=${1:-dedicated}
PORT=${2:-32061}
LOG=$PWD/scratch/c3_$SCN
mkdir -p "$LOG"; rm -f "$LOG"/*.log
T=res://tests/c3_net.gd
COMMON="--no-save --map=void --mode=sandbox --sandbox_damage=1 --test=$T --scn=$SCN"
if [ "$SCN" = dedicated ]; then
  timeout 130 ./gd run -- --server --port=$PORT $COMMON > "$LOG/server.log" 2>&1 &
  SP=$!
  sleep 4
else
  timeout 130 ./gd run -- --no-ui --host --port=$PORT --name=Host $COMMON --role=host --deadline=118 > "$LOG/host.log" 2>&1 &
  SP=$!
  sleep 6
fi
timeout 125 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$PORT --name=Actor --test=$T --scn=$SCN --role=actor > "$LOG/actor.log" 2>&1 &
AP=$!
if [ "$SCN" = dedicated ]; then
  sleep 10
  timeout 110 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$PORT --name=Late --test=$T --scn=$SCN --role=late > "$LOG/late.log" 2>&1 &
  LP=$!
  wait $LP; RL=$?
else RL=0; fi
wait $AP; RA=$?
wait $SP; RS=$?
for f in "$LOG"/*.log; do echo "--- $f"; grep -aE "^\[c3net\]|^\[test\]" "$f"; done
ERR=$(grep -ahE "SCRIPT ERROR|^ERROR:" "$LOG"/*.log | grep -avE "leaked at exit|still in use at exit|max channels" | wc -l)
echo "exit codes server/host $RS actor $RA late $RL, error lines: $ERR"
[ "$RS" = 0 ] && [ "$RA" = 0 ] && [ "$RL" = 0 ] && [ "$ERR" = 0 ]
