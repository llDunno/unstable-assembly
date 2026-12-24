#!/bin/bash
# Item 75 for the modes that tests/pl1m_layout.sh (the 12 modes of team m2) does not run: the same test (tests/pl1m_layout.gd), the same
# measurements, in the real interface with the real mode running, for the 11 other modes of Registry.MODES.
#   game/tests/gate/gate_layout_rest.sh [port] [outdir] [mode ...]      JOBS=2 runs two at a time (ports <port> and <port>+1), default 1
cd "$(dirname "$0")/../../.." || exit 1
BASE=${1:-34360}; OUTD=${2:-scratch/layout}; shift 2 2>/dev/null
JOBS=${JOBS:-1}
declare -A MAP=([sandbox]=flatgrass [fortwars]=arena [prophunt]=town [traitor]=town [hideseek]=town [deadlands]=wasteland [lastzone]=wasteland [barricade]=town [laststand]=bunker [flood]=tidewater [timeloop]=echo_works)
modes=("$@"); [ ${#modes[@]} -eq 0 ] && modes=(sandbox fortwars prophunt traitor hideseek deadlands lastzone barricade laststand flood timeloop)
mkdir -p "$OUTD"; OUTA="$(cygpath -m "$(cd "$OUTD" && pwd)")"
slot_pid=(0 0)
for m in "${modes[@]}"; do
  while true; do slot=-1
    for ((k=0; k<JOBS; k++)); do if [ "${slot_pid[$k]}" = 0 ] || ! kill -0 "${slot_pid[$k]}" 2>/dev/null; then slot=$k; break; fi; done
    [ $slot -ge 0 ] && break; sleep 1
  done
  ad="$PWD/scratch/appdata_lay_$m"; rm -rf "$ad"; mkdir -p "$ad"
  ( for try in 0 1 2; do
      APPDATA=$(cygpath -w "$ad") ./gd run -- --host --map=${MAP[$m]:-meadow} --mode=$m --port=$((BASE + slot + 2 * try)) --no-save --no-first-run --rule-scale=0.06 --seed=4242 --out=$OUTA --test=res://tests/pl1m_layout.gd > "$OUTD/$m.log" 2>&1
      grep -aq "Couldn't create an ENet host" "$OUTD/$m.log" || break
      sleep 3
    done
    grep -a "\[pl1m\] PASS\|\[pl1m\] FAIL" "$OUTD/$m.log" | tail -1 | sed "s/^/$m: /" ) &
  slot_pid[$slot]=$!
done
wait
