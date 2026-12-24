#!/bin/bash
# Runs every E test in parallel and greps the logs. Run from the work folder: game/tests/e_run_all.sh
cd "$(dirname "$0")/../.."
out=$(mktemp -d)
run() { name=$1; shift; (timeout 100 ./gd run "$@" > "$out/$name.log" 2>&1; echo $? > "$out/$name.rc") & }
run veh_physics -- --no-ui --test=res://tests/e_vehicle_physics.gd
run veh_manager -- --server --port=25560 --no-save --test=res://tests/e_vehicle_manager.gd
port=25570
for spec in sandbox fortwars "fortwars --solo=1" skystack "skystack --solo=1" prophunt "prophunt --solo=1" brawl "brawl --solo=1"; do
	port=$((port+1)); m=${spec%% *}
	run "mode_${spec// /_}" -- --server --port=$port --no-save --rule-scale=0.03 --mode=$m ${spec#$m} --test=res://tests/e_mode_round.gd
done
wait
bad=0
for l in "$out"/*.log; do
	n=$(basename "$l" .log)
	if [ "$(cat "$out/$n.rc")" != 0 ] || grep -qE "SCRIPT ERROR|^ERROR:" "$l"; then echo "FAIL $n"; grep -E "FAIL|SCRIPT ERROR|^ERROR:" "$l" | head -5; bad=1; else echo "PASS $n"; fi
done
exit $bad
