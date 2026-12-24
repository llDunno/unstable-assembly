#!/bin/bash
# The suites of the four merged branches (agent/G1, G2, G3, P1) and the new ones of the merge, on ports FIRST .. FIRST+60 (default 33400):
#   tests/gaps_all.sh [first port] [single|net|all]
# single: every one-process suite, three at a time. net: the suites with a dedicated server (g1_net, g2_net, g3_net, g3_dead_net, p1_net), one after the other.
# Pass = exit 0 and no error line in the log (harmless: max channels, leaked at exit, Unreferenced static string, Pages in use / still in use at exit).
# g3_dead can fail once in a while when a dead one that spawns in sight of a player is awake already (the test says "all of them idle"): run it alone before believing it.
cd "$(dirname "$0")/../.." || exit 2
B=${1:-33400}; MODE=${2:-all}; L=scratch/gaps; mkdir -p "$L"
OK_ERR='max channels|leaked at exit|Unreferenced static|Pages in use exist at exit|still in use at exit'
fail=0

# name:kind:extra   kind host = --host --map=void; frontier = --host --map=frontier world of 1024; plain = no host; server = dedicated Frontier
SINGLE="g1_world:host g1_climb:host g1_platform:host g1_soft:host g1_lights:host g1_text:host g1_keys:host g1_smoke:host
 g2_unit:host p1_electric:host p1_taps:host p1_depth2:host p1_perf:host
 g3_plan:plain n0_wide:plain g3_npc:frontier g3_sea:frontier g3_drop:frontier n0_stream:frontier512 g3_dead:deadlands
 gaps_human:host gaps_beds:host gaps_fix:host gaps_fix_large:frontier gaps_move:host gaps_move_large:frontier h1_lag:host c3_motion:host h0_humans:host c1_clothes:host c2_undead:host"
run_one() {
  local spec=$1 port=$2 name kind script wd
  name=${spec%%:*}; kind=${spec#*:}; script=$name
  [ "$name" = gaps_move_large ] && script=gaps_move
  [ "$name" = gaps_fix_large ] && script=gaps_fix
  wd="$(cygpath -m "$PWD/$L/world_$name")"; rm -rf "$wd"
  local args
  case $kind in
    host) args="--host --map=void --port=$port --no-ui --no-save";;
    plain) args="--no-ui --no-save";;
    frontier) args="--host --map=frontier --world-size=1024x128x1024 --world-dir=$wd --seed=4242 --port=$port --no-ui --no-save";;
    frontier512) args="--host --map=frontier --world-size=512x128x512 --world-dir=$wd --seed=4242 --port=$port --no-ui --no-save";;
    deadlands) args="--server --port=$port --no-save --map=frontier --mode=deadlands --world-size=1024x128x1024 --world-dir=$wd --seed=4242 --rule-scale=0.05";;
  esac
  timeout 280 ./gd run -- $args --test=res://tests/$script.gd > $L/$name.log 2>&1; echo $? > $L/$name.rc
}
if [ "$MODE" = single ] || [ "$MODE" = all ]; then
  i=0; running=0
  for s in $SINGLE; do
    run_one "$s" $((B + i)) &
    i=$((i+1)); running=$((running+1)); if [ $running -ge 3 ]; then wait -n; running=$((running-1)); fi
  done
  wait
  for s in $SINGLE; do
    name=${s%%:*}; rc=$(cat $L/$name.rc 2>/dev/null)
    err=$(grep -E "SCRIPT ERROR|^ERROR:|\] FAIL|^FAIL" $L/$name.log | grep -vE "$OK_ERR" | wc -l)
    if [ "$rc" = 0 ] && [ "$err" = 0 ]; then echo "ok   $name"; else echo "FAIL $name (exit $rc, $err error lines)"; fail=1; fi
  done
  # the h1 and shot-only tests need a window (frame_post_draw): run them with ./gd shot (tests/h1_merge.gd), not here
fi
if [ "$MODE" = net ] || [ "$MODE" = all ]; then
  n=0
  for t in g1_net g2_net g3_net g3_dead_net p1_net; do
    if bash game/tests/$t.sh $((B + 40 + n)) > $L/$t.out 2>&1; then echo "ok   $t"; else echo "FAIL $t (see $L/$t.out)"; fail=1; fi
    n=$((n+1))
  done
fi
exit $fail
