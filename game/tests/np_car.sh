#!/bin/bash
# Every way into a car as a client of a server with 100 ms round trip, with pictures (scratch/np_car/*.png). Usage: tests/np_car.sh [port]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-35240}; shift; EXTRA="$*"
export APPDATA="$PWD/scratch/appdata"; mkdir -p "$APPDATA" scratch/np_car
T=res://tests/np_car.gd
timeout 460 ./gd run -- --server --map=flatgrass --mode=sandbox --port=$P --no-save --test=$T > scratch/np_car/server.log 2>&1 &
SP=$!
sleep 5
timeout 450 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Bee > scratch/np_car/bee.log 2>&1 &
BP=$!
sleep 4
GD_LOG="$(cygpath -w "$PWD/scratch/np_car/ann.log")" ./gd shot 420 -- --no-ui --no-save --connect=127.0.0.1:$P --name=Ann --role=ann --test=$T $EXTRA > /dev/null 2>&1
kill $BP $SP 2>/dev/null; wait $BP $SP 2>/dev/null
grep -a "np_car\|SCRIPT ERROR" scratch/np_car/ann.log scratch/np_car/server.log | sed 's/^.*scratch\/np_car\///'
grep -aq 'RESULT PASS' scratch/np_car/ann.log
