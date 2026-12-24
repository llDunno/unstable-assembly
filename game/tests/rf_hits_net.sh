#!/bin/bash
# What you see is what you hit, undead: one dedicated server and one shooter (see tests/rf_hits_net.gd).
# Usage: tests/rf_hits_net.sh <port> <lag ms> [shots per combination, default 100] [loss percent, default 2] [part: undead (default) or grenade]   (own APPDATA per process, nothing real is touched)
cd "$(dirname "$0")/../.." || exit 2
P=${1:-35780}; LAG=${2:-0}; SHOTS=${3:-100}; LOSS=${4:-2}; PART=${5:-undead}
T=res://tests/rf_hits_net.gd
D=scratch/rf_logs; mkdir -p $D scratch/ud_s scratch/ud_c
APPDATA="$PWD/scratch/ud_s" timeout 900 ./gd run -- --server --map=flatgrass --port=$P --no-save --lag=$LAG --sim-rtt=$LAG --loss=$LOSS --part=$PART --test=$T > $D/server_$LAG.log 2>&1 &
SP=$!
sleep 6
APPDATA="$PWD/scratch/ud_c" timeout 850 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Rf --lag=$LAG --loss=$LOSS --shots=$SHOTS --part=$PART --test=$T > $D/client_$LAG.log 2>&1
kill $SP 2>/dev/null; wait $SP 2>/dev/null
grep -E "^\[rf\]|SCRIPT ERROR|Parse Error" $D/client_$LAG.log $D/server_$LAG.log
