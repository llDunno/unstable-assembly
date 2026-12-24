#!/bin/bash
# Gate items 91 and 92: start, end, win, lose and the last ten seconds of every round mode (or the modes named). Two game processes at a time,
# on the ports <port> and <port>+1 (a port that is taken: <port>+2, +3, +4, +5).
#   game/tests/pl1m_cues.sh [port] [outdir] [mode ...]
cd "$(dirname "$0")/../.." || exit 1
BASE=${1:-34360}; OUTD=${2:-scratch/cues}; shift 2 2>/dev/null
declare -A MAP=([fortwars]=arena [skystack]=stackpads [prophunt]=town [brawl]=arena [traitor]=town [hideseek]=town [gungame]=arena [koth]=arena [deadlands]=wasteland [lastzone]=wasteland [barricade]=town [laststand]=bunker [slipstream]=surf_light [flood]=tidewater [racecircuit]=race_ring [racedownhill]=race_switchback [racerelay]=race_ring [robots]=robot_arena [timeloop]=echo_works [telephone]=whisper_hall [heist]=vault_row)
modes=("$@"); [ ${#modes[@]} -eq 0 ] && modes=(fortwars skystack prophunt brawl traitor hideseek gungame koth deadlands lastzone barricade laststand slipstream flood racecircuit racedownhill racerelay robots timeloop telephone heist)   # every mode with rounds
mkdir -p "$OUTD"; OUTA="$(cygpath -m "$(cd "$OUTD" && pwd)")"
slot_pid=(0 0)
for m in "${modes[@]}"; do
  while true; do   # a free one of the two ports
    slot=-1
    for k in 0 1; do if [ "${slot_pid[$k]}" = 0 ] || ! kill -0 "${slot_pid[$k]}" 2>/dev/null; then slot=$k; break; fi; done
    [ $slot -ge 0 ] && break
    sleep 1
  done
  ad="$PWD/scratch/appdata_cues_$m"; rm -rf "$ad"; mkdir -p "$ad"
  ( for try in 0 1 2; do   # a port that is still held by the process before (or by somebody else): try the next one
      APPDATA=$(cygpath -w "$ad") ./gd run -- --host --map=${MAP[$m]:-meadow} --mode=$m --port=$((BASE + slot + 2 * try)) --no-ui --no-save --no-first-run --rule-scale=0.04 --seed=4242 --out=$OUTA --test=res://tests/pl1m_cues.gd > "$OUTD/$m.log" 2>&1
      grep -aq "Couldn't create an ENet host" "$OUTD/$m.log" || break
      sleep 3
    done
    grep -a "\[pl1m\] PASS\|\[pl1m\] FAIL" "$OUTD/$m.log" | tail -1 | sed "s/^/$m: /" ) &
  slot_pid[$slot]=$!
done
wait
