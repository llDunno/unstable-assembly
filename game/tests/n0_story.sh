#!/bin/bash
# The two-run story (tests/n0_story.gd): the first run builds, travels, returns and saves; the second run is the server after a restart.
#   tests/n0_story.sh [port]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-32896}
D="$PWD/scratch/n0/story_world"; rm -rf "$D" scratch/n0/story_state.json; mkdir -p "$D" scratch/n0
A="--host --map=frontier --mode=millrace --world-size=512x128x512 --world-dir=$D --seed=4242 --no-ui --no-save --persist=true"
timeout 200 ./gd run -- $A --port=$P --test=res://tests/n0_story.gd --phase=a > scratch/n0/story_a.log 2>&1; RA=$?
timeout 200 ./gd run -- $A --port=$((P+1)) --test=res://tests/n0_story.gd --phase=b > scratch/n0/story_b.log 2>&1; RB=$?
for f in a b; do echo "== phase $f"; grep -E "^\[b\] (ok|FAIL|info)|RESULT" scratch/n0/story_$f.log | cut -c1-230; grep -E "SCRIPT ERROR|^ERROR:" scratch/n0/story_$f.log | grep -v "max channels\|leaked at exit\|still in use" | head -5; done
echo "exit a=$RA b=$RB"; [ $RA = 0 ] && [ $RB = 0 ]
