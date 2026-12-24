#!/bin/bash
# Gate items 91 and 92 for the modes of team m1: one real round per mode (tests/pl1m1_rounds.gd), two at a time.
#   game/tests/pl1m1_rounds.sh <out dir> <port a> <port b> [mode ...]
# Writes <out dir>/values.rounds.<mode>.json (read by the gate) and scratch/rounds/<mode>.log; prints one line per mode.
# Every process has its own data folder under scratch/, never the player's. About 45 s a mode.
cd "$(dirname "$0")/../.." || exit 2
OUT=${1:?out dir}; PA=${2:?port a}; PB=${3:?port b}; shift 3
LIST=(laststand:bunker barricade:town flood:tidewater lastzone:wasteland traitor:town deadlands:wasteland prophunt:town hideseek:town fortwars:arena timeloop:echo_works)
[ $# -gt 0 ] && LIST=("$@")
mkdir -p scratch/rounds "$OUT"; OUT=$(cd "$OUT" && pwd)   # the game wants an absolute folder
lane() { # port, then entries
  local port=$1; shift
  for e in "$@"; do
    local m=${e%%:*} map=${e##*:}
    [ "$m" = "$map" ] && map=town
    local ad="$PWD/scratch/rounds_appdata/$m"; rm -rf "$ad"; mkdir -p "$ad"
    APPDATA="$(cygpath -w "$ad")" timeout 170 ./gd run -- --host --map=$map --mode=$m --port=$port --no-save --no-first-run --out="$(cygpath -m "$OUT")" --test=res://tests/pl1m1_rounds.gd > "scratch/rounds/$m.log" 2>&1
    if grep -aq "\[pl1m1\] PASS" "scratch/rounds/$m.log"; then echo "rounds $m: pass"; else echo "rounds $m: FAILED (see scratch/rounds/$m.log)"; fi
  done
}
A=(); B=()
for i in "${!LIST[@]}"; do if [ $((i % 2)) = 0 ]; then A+=("${LIST[$i]}"); else B+=("${LIST[$i]}"); fi; done
lane "$PA" "${A[@]}" &
lane "$PB" "${B[@]}" &
wait
