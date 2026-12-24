#!/bin/bash
# One run of tests/pl1b_mirror.gd: a dedicated server and a headless client. Usage:
#   tests/pl1b_mirror.sh <port> <scene> <old|new> <fps> [lag_ms] [loss_percent] [secs]
# Prints the client's "[m] RESULT {...}" line. Needs APPDATA to point at an own folder (the game never touches the player's real data).
cd "$(dirname "$0")/../.." || exit 2
P=$1; SCENE=$2; MODE=$3; FPS=$4; LAG=${5:-0}; LOSS=${6:-0}; SECS=${7:-6}
T=res://tests/pl1b_mirror.gd
mkdir -p scratch/mirror
timeout $((SECS + 70)) ./gd run -- --server --map=flatgrass --mode=sandbox --port=$P --no-save --scene=$SCENE --test=$T > scratch/mirror/server_$P.log 2>&1 &
SP=$!
sleep 6
timeout $((SECS + 50)) ./gd run -- --connect=127.0.0.1:$P --no-ui --no-save --name=Meter --scene=$SCENE --mirror=$MODE --fps=$FPS --lag=$LAG --loss=$LOSS --secs=$SECS $EXTRA --test=$T > scratch/mirror/client_$P.log 2>&1
kill $SP 2>/dev/null; wait $SP 2>/dev/null
grep -a "\[m\] RESULT\|\[m\] client\|\[m\] timeout\|SCRIPT ERROR\|Parse Error" scratch/mirror/client_$P.log | head -8
grep -a "SCRIPT ERROR\|Parse Error\|corrected" scratch/mirror/server_$P.log | head -3
