#!/bin/bash
# The wardrobe and the store as a new player meets them, with a second client watching, then a rejoin. Pictures: scratch/np_ward/*.png. Usage: tests/np_ward.sh [port]
# SHOT_SIZE=1920x1080 RES="--resolution 1920x1080" tests/np_ward.sh   makes the pictures at that size
cd "$(dirname "$0")/../.." || exit 2
P=${1:-35252}
D="$PWD/scratch/np_ward"; mkdir -p "$D"
T=res://tests/np_ward.gd
rm -f "$PWD/scratch/np_ward/ann_state.txt"
A="$PWD/scratch/appdata_ann_$$"; mkdir -p "$A"
B="$PWD/scratch/appdata_bee_$$"; mkdir -p "$B"
S="$PWD/scratch/appdata_srv_$$"; mkdir -p "$S"
APPDATA="$S" timeout 480 ./gd run -- --server --map=flatgrass --mode=sandbox --port=$P --no-save --test=$T > $D/server.log 2>&1 &
SP=$!
sleep 5
APPDATA="$B" GD_LOG="$(cygpath -w $D/bee.log)" ./gd shot 430 $RES -- --connect=127.0.0.1:$P --name=Bee --no-save --role=bee --test=$T > /dev/null 2>&1 &
BP=$!
sleep 6
APPDATA="$A" GD_LOG="$(cygpath -w $D/ann.log)" ./gd shot 330 $RES -- --connect=127.0.0.1:$P --name=Ann --role=ann --test=$T > /dev/null 2>&1
echo "ann finished; rejoining"
APPDATA="$A" GD_LOG="$(cygpath -w $D/ann2.log)" ./gd shot 40 $RES -- --connect=127.0.0.1:$P --name=Ann --role=ann2 --test=$T > /dev/null 2>&1
wait $BP
kill $SP 2>/dev/null; wait $SP 2>/dev/null
grep -ah "np_ward\|SCRIPT ERROR" $D/ann.log $D/ann2.log $D/bee.log
