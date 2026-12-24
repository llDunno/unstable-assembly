#!/bin/bash
# The tests that no script, no other test and no document names (docs/polish/UNRUN_TESTS.md has the list and why each is here or not here), run once,
# one after the other, each in an own data folder under scratch/, headless, with a time limit. Prints one line per test and writes scratch/unrun/summary.txt.
#   game/tests/gate/gate_unrun.sh [port] [name ...]        port: the first of up to 20 ports (default 34575)
cd "$(dirname "$0")/../../.." || exit 1
BASE=${1:-34575}; shift 2>/dev/null
LIMIT=${LIMIT:-75}
OUTD=scratch/unrun; mkdir -p "$OUTD"; : > "$OUTD/summary.txt"
# name | arguments after "--" (P is replaced by a port of ours) | limit in seconds (optional)
TESTS=(
  "b_hold_unit|--host --port=P --no-ui --no-save --map=void"
  "d_audio_len|--no-ui --no-save"
  "d_join_code|--no-ui --no-save"
  "d_load_all|--no-ui --no-save"
  "f0_classify|--host --map=void --port=P --no-ui --no-save"
  "f_compile|--no-ui"
  "f_lang|--no-ui"
  "f_perf|--server --port=P --no-save|90"
  "g_mats|--no-ui --no-save"
  "h_load|--no-ui --no-save"
  "h_overhead|--no-ui --no-save --host --map=meadow --port=P --secs=15|90"
  "l1_options|--no-ui --no-save"
  "l5_lessons|--no-ui --host --no-save --port=P --map=lesson_physics"
  "l5_maps|--no-ui --no-save"
  "l5_yard|--no-ui --host --no-save --port=P --map=yard"
  "n0_host_fit|--host --map=void --port=P --no-ui --no-save"
  "p2_race_foot|--host --map=race_ring --mode=racecircuit --port=P --no-ui --no-save --rule-scale=0.1"
  "p2_relay_leave|--host --map=race_ring --mode=racerelay --port=P --no-ui --no-save --rule-scale=0.1"
  "p_load|--no-save"
  "pl1d_load|--no-ui --no-save|90"
  "q3_probe|--host --map=flatgrass --mode=barricade --barricade_variant=1 --no-ui --no-save --port=P"
  "r_weapon_ids|--host --no-ui --map=arena --mode=gungame --no-save --rule-scale=0.05 --port=P"
  "snd_wave3_world|--host --map=void --mode=hideseek --port=P --no-ui --no-save"
  "v2_scale|--host --map=flatgrass --port=P --no-ui --no-save"
  "v5_vote|--host --map=arena --mode=brawl --port=P --no-ui --no-save"
  "x1_classic|--no-ui --no-save"
  "x1_outfit|--no-ui --no-save"
  "x_aabb|--no-ui --no-save"
  "x_net_unit|--no-ui"
  "y_soak|--server --port=P --no-save --map=wasteland --mode=deadlands --rule-scale=0.5|90"
  "z_load|--server --port=P --no-save"
)
i=0
for e in "${TESTS[@]}"; do
  IFS='|' read -r name args lim <<< "$e"
  if [ $# -gt 0 ]; then [[ " $* " == *" $name "* ]] || continue; fi
  port=$((BASE + i % 20)); i=$((i + 1))
  args=${args//P/$port}
  ad="$PWD/scratch/unrun_appdata/$name"; rm -rf "$ad"; mkdir -p "$ad"
  t0=$(date +%s)
  APPDATA=$(cygpath -w "$ad") timeout ${lim:-$LIMIT} ./gd run -- $args --test=res://tests/$name.gd > "$OUTD/$name.log" 2>&1
  rc=$?
  secs=$(( $(date +%s) - t0 ))
  if [ $rc = 124 ]; then verdict="TIMEOUT (${lim:-$LIMIT} s)"
  elif grep -aq "SCRIPT ERROR\|Parse Error\|Compile Error" "$OUTD/$name.log"; then verdict="SCRIPT ERROR"
  elif grep -aiq "FAIL" "$OUTD/$name.log" && ! grep -aiq "PASS\|ok \|RESULT PASS" "$OUTD/$name.log"; then verdict="FAIL"
  elif grep -aq "FAIL" "$OUTD/$name.log"; then verdict="some checks FAIL"
  else verdict="ran (exit $rc)"; fi
  last=$(grep -aE "PASS|passed|RESULT|ok$|DONE|FAIL|done|failures" "$OUTD/$name.log" | tail -1 | cut -c1-140)
  echo "$name: $verdict, ${secs} s | $last" | tee -a "$OUTD/summary.txt"
done
