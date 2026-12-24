#!/bin/bash
# Runs every Y test in parallel and greps the logs. From the work folder: game/tests/y_run_all.sh
cd "$(dirname "$0")/../.."
out=$(mktemp -d)
run() { name=$1; shift; (timeout 100 ./gd run "$@" > "$out/$name.log" 2>&1; echo $? > "$out/$name.rc") & }
run unit -- --no-ui --no-save --test=res://tests/y_unit.gd
run maps -- --no-ui --no-save --test=res://tests/a_maps.gd
run lz -- --server --port=26420 --no-save --rule-scale=0.05 --map=wasteland --mode=lastzone --test=res://tests/y_round.gd
run lz_solo -- --server --port=26421 --no-save --rule-scale=0.05 --map=wasteland --mode=lastzone --solo=1 --test=res://tests/y_round.gd
run dl -- --server --port=26422 --no-save --rule-scale=0.05 --map=wasteland --mode=deadlands --test=res://tests/y_round.gd
i=0
for sc in radio overrun survive pvp; do i=$((i+1)); run dl_$sc -- --server --port=2643$i --no-save --rule-scale=0.05 --map=wasteland --mode=deadlands --scenario=$sc $( [ $sc = pvp ] && echo --deadlands_pvp=1 ) --test=res://tests/y_round.gd; done
run dl_days -- --server --port=26439 --no-save --rule-scale=0.05 --map=wasteland --mode=deadlands --scenario=days --deadlands_days=2 --test=res://tests/y_round.gd
wait
bad=0
for l in "$out"/*.log; do
	n=$(basename "$l" .log)
	if [ "$(cat "$out/$n.rc")" != 0 ] || grep -E "SCRIPT ERROR|^ERROR:" "$l" | grep -qv "BUG\|leaked\|Pages in use"; then echo "FAIL $n"; grep -E "FAIL|SCRIPT ERROR|^ERROR:" "$l" | grep -v "BUG\|leaked\|Pages in use" | head -6; bad=1; else echo "PASS $n"; fi
done
exit $bad
