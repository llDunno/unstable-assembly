#!/bin/bash
# World and modes regressions (X_world_modes). Ports 28500-28549. Run from the work folder: game/tests/x_run_all.sh
# Heavy: run on a quiet machine, or rerun a single failing line alone.
cd "$(dirname "$0")/../.."
rc=0
step() { name=$1; shift; out=$("$@" 2>&1); r=$?; if [ $r != 0 ] || echo "$out" | grep -qE "FAIL|SCRIPT ERROR"; then echo "FAIL $name"; echo "$out" | grep -E "FAIL|SCRIPT ERROR" | head -5; rc=1; else echo "PASS $name"; fi; }
gd() { ./gd run -- "$@"; }
step yard_car gd --host --no-ui --map=yard --mode=sandbox --no-save --port=28501 --test=res://tests/x_yard_car.gd
step misc gd --host --no-ui --map=meadow --mode=sandbox --no-save --port=28505 --test=res://tests/x_misc.gd
step replay_extras gd --host --no-ui --map=arena --mode=sandbox --no-save --port=28506 --test=res://tests/x_replay_extras.gd
step spawn_stack gd --host --no-ui --map=meadow --mode=sandbox --no-save --port=28510 --test=res://tests/x_spawn_stack.gd
n=$(./gd run -- --host --no-ui --map=meadow --mode=sandbox --no-save --port=28509 --test=res://tests/x_fx_lambda.gd 2>&1 | grep -c "Lambda capture")
if [ "$n" != 0 ]; then echo "FAIL fx_lambda ($n errors)"; rc=1; else echo "PASS fx_lambda"; fi
out=$(./gd run -- --no-save --test=res://tests/x_loading.gd 2>&1); if echo "$out" | grep -q "^\[x\] PASS"; then echo "PASS loading"; else echo "FAIL loading"; rc=1; fi   # the headless UI prints harmless texture errors
step logic_sync game/tests/t_gad.sh 28503 gadX "--map2=yard"
step turncoat game/tests/x_tr.sh 28504
step spawns game/tests/x_spawns.sh 28530
exit $rc
