#!/bin/bash
# Wave A part one, all tests in a row (ports P to P+19, default 34040; isolated data folders in scratch/). Run from the work folder:  bash game/tests/pl0a_all.sh [P]
# The pictures (./gd shot) are separate: see the header of tests/pl0a_first.gd and tests/pl0a_join_client.gd (--shot=).
cd "$(dirname "$0")/../.."
P=${1:-34040}
mkdir -p scratch
iso() { rm -rf "scratch/$1"; mkdir -p "scratch/$1"; echo "$(cygpath -m "$PWD/scratch/$1")"; }
bad=0
step() { echo "== $1"; shift; "$@" || { echo "   FAILED"; bad=1; }; }
step "unit: graphics check, safe start, quick worlds, first-launch rules, join texts" bash -c "APPDATA=$(iso iso_unit) ./gd run -- --no-ui --test=res://tests/pl0a_unit.gd --start-guard --no-gfx-check --beacon=false --test-port=$((P+1)) 2>&1 | grep -a 'pl0a-unit' | grep -avE 'ok   ' | tee /dev/stderr | grep -aq PASS"
step "ui: Settings graphics choice, Check again, menu order" bash -c "APPDATA=$(iso iso_ui) ./gd run -- --no-first-run --play-port=$((P+7)) --beacon=false --test=res://tests/pl0a_ui.gd 2>&1 | grep -a 'pl0a-ui' | grep -avE 'ok   ' | tee /dev/stderr | grep -aq PASS"
step "toys: the car drives, the stack stands and comes down" bash -c "APPDATA=$(iso iso_toys) ./gd run -- --host --map=yard --port=$P --no-ui --no-save --beacon=false --test=res://tests/pl0a_toys.gd 2>&1 | grep -a 'pl0a-toys' | grep -avE 'ok   |sees' | tee /dev/stderr | grep -aq PASS"
step "start: first launch, crash, Continue, safe start" bash game/tests/pl0a_start.sh $P
step "join: every reason, real processes, the banner" bash game/tests/pl0a_join.sh $P
[ $bad = 0 ] && echo "== pl0a_all PASSED" || echo "== pl0a_all FAILED"
exit $bad
