#!/bin/bash
# Polish wave 9, survival and suspicion modes: one round of each played from the player's seat on the invisible desktop, with pictures and checks
# (tests/pl9s_play.gd). One mode at a time (the pictures need a window). About 70 s a mode.
#   game/tests/pl9s_play.sh <out dir> [port] [mode ...]      modes: laststand lastzone deadlands traitor timeloop (default: all five)
# Writes <out dir>/<mode>_<moment>.png and <out dir>/values.surv.<mode>.json (gate: surv.<mode>.<name> = 1); log in scratch/surv/<mode>.log.
cd "$(dirname "$0")/../.." || exit 2
OUT=${1:?out dir}; PORT=${2:-34545}; shift 2 2>/dev/null
declare -A MAP=([laststand]=bunker [lastzone]=wasteland [deadlands]=wasteland [traitor]=town [timeloop]=echo_works)
modes=("$@"); [ ${#modes[@]} -eq 0 ] && modes=(laststand lastzone deadlands traitor timeloop)
mkdir -p scratch/surv "$OUT"; OUT=$(cd "$OUT" && pwd)
for m in "${modes[@]}"; do
  ad="$PWD/scratch/surv_appdata/$m"; rm -rf "$ad"; mkdir -p "$ad"
  export APPDATA="$(cygpath -w "$ad")"
  GD_LOG="$(cygpath -w "$PWD/scratch/surv/$m.log")" ./gd shot 170 --resolution 1920x1080 -- --no-vsync --no-save --no-first-run --seed=4242 --name=Player100 --rule-scale=0.4 \
    --port=$PORT --host --map=${MAP[$m]} --mode=$m --test=res://tests/pl9s_play.gd --out="$(cygpath -m "$OUT")" > "scratch/surv/$m.out" 2>&1
  if grep -aq "\[pl9s\] PASS" "scratch/surv/$m.log"; then echo "surv $m: pass ($(grep -ac '\[pl9s\] ok ' "scratch/surv/$m.log") checks)"; else echo "surv $m: FAILED (see scratch/surv/$m.log)"; grep -a "\[pl9s\] FAIL\|SCRIPT ERROR" "scratch/surv/$m.log" | head -5; fi
done
