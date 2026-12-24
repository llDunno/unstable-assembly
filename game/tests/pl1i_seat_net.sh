#!/bin/bash
# Review fix: another player's driver sits in the car as it is drawn (tests/pl1i_seat_net.gd). A dedicated server and two clients, about 40 s.
#   bash game/tests/pl1i_seat_net.sh [port]
# Every process has its own data folder under scratch/pl1i_seat/.
cd "$(dirname "$0")/../.." || exit 2
P=${1:-34436}; L=scratch/pl1i_seat; rm -rf $L; mkdir -p $L/s $L/a $L/b
APPDATA=$(cygpath -w "$PWD/$L/s") timeout 80 ./gd run -- --server --map=flatgrass --mode=sandbox --port=$P --no-save --test=res://tests/pl1i_seat_net.gd --role=server > $L/server.log 2>&1 &
SP=$!
for i in $(seq 1 60); do grep -q "listening" $L/server.log 2>/dev/null && break; sleep 0.5; done
APPDATA=$(cygpath -w "$PWD/$L/a") timeout 70 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=DriverA --test=res://tests/pl1i_seat_net.gd --role=driver --limit=60 > $L/a.log 2>&1 &
APPDATA=$(cygpath -w "$PWD/$L/b") timeout 70 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=ObsB --test=res://tests/pl1i_seat_net.gd --role=observer --limit=55 > $L/b.log 2>&1
RB=$?
wait $SP; RS=$?
kill $(jobs -p) 2>/dev/null
grep -ah "\[pl1i\]" $L/server.log $L/b.log
ERR=$(grep -ahE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels" | wc -l)
echo "server $RS, observer $RB, error lines $ERR"
[ "$RB" = 0 ] && [ "$RS" = 0 ] && [ "$ERR" = 0 ] && echo "== pl1i_seat_net PASSED" || { echo "== pl1i_seat_net FAILED"; exit 1; }
