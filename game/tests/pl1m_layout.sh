#!/bin/bash
# The layout test (tests/pl1m_layout.gd) for every mode with rounds (the 12 of team m2 and the 10 of m1 and m3), two at a time, in the real interface (headless).
#   game/tests/pl1m_layout.sh [port] [outdir] [mode ...]
cd "$(dirname "$0")/../.." || exit 1
BASE=${1:-34360}; OUTD=${2:-scratch/layout}; shift 2 2>/dev/null
declare -A MAP=([skystack]=stackpads [brawl]=arena [gungame]=arena [koth]=arena [slipstream]=surf_light [racecircuit]=race_ring [racedownhill]=race_switchback [racerelay]=race_ring [robots]=robot_arena [millrace]=millrace [telephone]=whisper_hall [heist]=vault_row [fortwars]=arena [prophunt]=town [traitor]=town [hideseek]=town [deadlands]=wasteland [lastzone]=wasteland [laststand]=bunker [timeloop]=echo_works [barricade]=town [flood]=tidewater)
modes=("$@"); [ ${#modes[@]} -eq 0 ] && modes=(slipstream racecircuit racedownhill racerelay robots millrace telephone heist gungame brawl koth skystack fortwars prophunt traitor hideseek deadlands lastzone laststand timeloop barricade flood)
# LAYOUT_VARIANT=1: the modes with a round variant run with it on (its rules card must not push anything off the screen)
declare -A VAR=([fortwars]=fortwars_swap [koth]=koth_grows [brawl]=brawl_rearrange [gungame]=gungame_rungs [skystack]=skystack_tower [prophunt]=prophunt_spot [hideseek]=hideseek_walls)
mkdir -p "$OUTD"; OUTA="$(cygpath -m "$(cd "$OUTD" && pwd)")"
slot_pid=(0 0)
for m in "${modes[@]}"; do
  while true; do slot=-1
    for k in 0 1; do if [ "${slot_pid[$k]}" = 0 ] || ! kill -0 "${slot_pid[$k]}" 2>/dev/null; then slot=$k; break; fi; done
    [ $slot -ge 0 ] && break; sleep 1
  done
  ad="$PWD/scratch/appdata_lay_$m"; rm -rf "$ad"; mkdir -p "$ad"
  ( for try in 0 1 2; do
      APPDATA=$(cygpath -w "$ad") ./gd run -- --host --map=${MAP[$m]} --mode=$m --port=$((BASE + slot + 2 * try)) --no-save --no-first-run --rule-scale=0.06 --seed=4242 ${LAYOUT_VARIANT:+${VAR[$m]:+--${VAR[$m]}=true}} --out=$OUTA --test=res://tests/pl1m_layout.gd > "$OUTD/$m.log" 2>&1
      grep -aq "Couldn't create an ENet host" "$OUTD/$m.log" || break
      sleep 3
    done
    grep -a "\[pl1m\] PASS\|\[pl1m\] FAIL" "$OUTD/$m.log" | tail -1 | sed "s/^/$m: /" ) &
  slot_pid[$slot]=$!
done
wait
