#!/bin/bash
# Runs every Q (wave 0) test; the independent ones in parallel on ports 26000-26099. About 70 seconds.
# Run from the work folder: bash game/tests/q_run_all.sh
cd "$(dirname "$0")/../.."
mkdir -p scratch
out=$(mktemp -d)
job() { name=$1; shift; ("$@" > "$out/$name.log" 2>&1; echo $? > "$out/$name.rc") & }
job identity bash game/tests/q_identity.sh
job mute bash game/tests/q_mute.sh
job yard timeout 100 ./gd run -- --server --map=yard --port=26020 --no-save --rule-scale=0.02 --test=res://tests/q_yard.gd
job records timeout 60 ./gd run -- --server --port=26040 --no-save --test=res://tests/q_records.gd
job menu timeout 60 ./gd run -- --no-ui --no-save --test=res://tests/q_menu_layout.gd
job discovery timeout 60 ./gd run -- --no-ui --no-save --test=res://tests/d_discovery.gd
job brawl timeout 80 ./gd run -- --server --port=26045 --no-save --rule-scale=0.03 --mode=brawl --test=res://tests/e_mode_round.gd
wait
bad=0
for l in "$out"/*.log; do
	n=$(basename "$l" .log)
	if [ "$(cat "$out/$n.rc")" != 0 ] || grep -aE "SCRIPT ERROR|^ERROR:" "$l" | grep -avqE "BUG: Unreferenced|leaked at exit|Pages in use|RID allocations"; then echo "FAIL $n"; grep -aE "FAIL|SCRIPT ERROR|^ERROR:" "$l" | head -5; bad=1; else echo "PASS $n"; fi
done
# the round timing test needs normal speed and runs alone; the screenshot tests need ./gd shot
bash game/tests/q_round.sh > "$out/round.log" 2>&1 && echo "PASS round ($(grep -a 'round end' "$out/round.log"))" || { echo "FAIL round"; cat "$out/round.log" | head; bad=1; }
exit $bad
