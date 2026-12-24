# The parts of the polish gate that wave 8 (team gate) added; sourced by tools/polish_gate.sh (it uses its variables: BASE D G OUT LOGS GATE QUICK PIDS PA).
# Steps (names for --only=...):
#   world        refusals and steps (items 34, 54, 55)           1 process, headless, about 35 s
#   reload_real  a real reload in an ammo mode, 0 and 100 ms (3, 6)  server + client twice, about 45 s
#   hold         the held prop (20, 21, 22, 27)                     host, then server + client, about 150 s
#   feel         what the player sees and hears (13, 43, 47, 96)    a window of the invisible desktop, about 270 s
#   net          walker and late joiner at 150 ms, 2 % loss (82, 84, 85, 86, 88)   3 processes, about 85 s
#   shell        loading, cancel, leaving (89, 94)                  server + client, and a host in a window, about 90 s
#   layout_rest  the layout test for the modes pl1m_layout.sh does not run (75), 1 process at a time, about 1 minute a mode
#   gun          refused shots, hit markers, crosshair (14, 41, 42, 43, 44; gate_gun.gd, from team gun)    1 process, headless
#   block        refused edits, pop, ghost, effect storm, flash, beam start (29, 34, 35, 38, 96, 98, 100; teams block)   3 headless, 2 in a window, about 6 minutes
#   beams        where the tool beams start, the flash others see (19, 29; pl2_beams.gd, from team tool)   1 process, headless
#   surv         one round of each of five survival modes from the player's seat (pl9s_play.sh, pending rule surv.*)   five windows one after the other, about 6 minutes
# The full run does all of them; the fast lane starts world and reload_real beside the response test (see gate_bg_start).
# Every test writes values.<name>.json into $D (read by tests/gate/gate_report.gd, rules in polish_gate_rules.json).

ser() { [ -n "$GATE_SERIAL" ] && wait ${PA[-1]}; return 0; }   # GATE_SERIAL=1: the test just started in group A is waited for before the next one starts

# the interface layer: slots, announcement queue, motion, refusals, tips (game/tests/pl1u_screen.gd; port N+3 is free until the hitch runs); the panels of two front-row modes
gate_ui() {
  rm -f "$D"/values.ui.json
  log "A2: interface probe"
  timeout 170 ./gd run -- --host --map=flatgrass --mode=sandbox --port=$((BASE+3)) --no-save --no-first-run --out=$OUT --test=res://tests/pl1u_screen.gd > "$LOGS/ui.log" 2>&1
  grep -q "\[pl1u\] PASS" "$LOGS/ui.log" && echo "interface probe: pass" || echo "interface probe: FAILED (see $LOGS/ui.log)"
  for mm in "town barricade" "tidewater flood"; do   # the panels of two front-row modes sit in the slots (tests/pl1u_modes.gd), one after the other on the same port
    read -r mmap mmode <<< "$mm"
    timeout 120 ./gd run -- --host --map=$mmap --mode=$mmode --port=$((BASE+3)) --no-save --no-first-run --test=res://tests/pl1u_modes.gd > "$LOGS/ui_$mmode.log" 2>&1
    grep -q "\[pl1u_modes\] PASS" "$LOGS/ui_$mmode.log" && echo "$mmode screen in slots: pass" || echo "$mmode screen in slots: FAILED (see $LOGS/ui_$mmode.log)"
  done
  # Barricade on Town (the first map offered for the mode): the Beacon stands on the ground and every gate has a walkers path to it (tests/l5_barricade.gd)
  rm -f "$D"/values.barricade_map.json
  timeout 100 ./gd run -- --server --map=town --mode=barricade --port=$((BASE+3)) --no-save --out=$OUT --test=res://tests/l5_barricade.gd > "$LOGS/l5_barricade.log" 2>&1
  grep -aq "\[l5b\] PASS" "$LOGS/l5_barricade.log" && echo "Barricade on Town, gates to Beacon: pass" || echo "Barricade on Town, gates to Beacon: FAILED (see $LOGS/l5_barricade.log)"
}

# 3 and 6: the reload of the blaster in Barricade (it has ammo): two shots, then R. The run writes into its own folder (the file names of the response
# test are the same as the main run's), the values are copied to values.response.reload.lag<lag>.json.
gate_reload_run() { # lag ms, port
  local LAG=$1 P=$2 X="" TMP="$G/reload$1"
  [ $QUICK = 1 ] && X="--quick"
  rm -rf "$TMP"; mkdir -p "$TMP"
  timeout 220 ./gd run -- --server --map=town --mode=barricade --port=$P --no-save --lag=$LAG --test=$GATE/gate_response.gd > "$LOGS/reload${LAG}_server.log" 2>&1 &
  local SP=$!; PIDS+=($SP)
  sleep 7
  APPDATA=$APP_CLEAN ./gd shot 160 --log-file "$(cygpath -w "$LOGS/reload${LAG}_client.log")" -- --no-ui --no-save --no-vsync --connect=127.0.0.1:$P --name=Gate --lag=$LAG --out=$(cygpath -m "$TMP") $X --only=reload_real --test=$GATE/gate_response.gd > "$LOGS/reload${LAG}_shot.txt" 2>&1
  kill $SP 2>/dev/null
  cp "$TMP/values.response.lag$LAG.json" "$D/values.response.reload.lag$LAG.json" 2>/dev/null
  cp "$TMP/md.response.lag$LAG.md" "$D/md.response.reload.lag$LAG.md" 2>/dev/null
  grep -q "RESULT DONE" "$LOGS/reload${LAG}_client.log" && echo "reload_real lag $LAG: done" || echo "reload_real lag $LAG: DID NOT FINISH (see $LOGS/reload${LAG}_client.log)"
}
gate_reload() {   # both delays side by side; GATE_SERIAL=1 one after the other (a shared PC)
  if [ -n "$GATE_SERIAL" ]; then gate_reload_run 0 $((BASE+12)); gate_reload_run 100 $((BASE+13)); return; fi
  gate_reload_run 0 $((BASE+12)) & local a=$!
  gate_reload_run 100 $((BASE+13)) & wait $a; wait $!
}

# 34, 54, 55
gate_world() {
  timeout 120 ./gd run -- --host --map=void --port=$((BASE+5)) --no-ui --no-save --out=$OUT --test=$GATE/gate_world.gd > "$LOGS/world.log" 2>&1
  grep -aq "gate_world RESULT" "$LOGS/world.log" && echo "world: done" || echo "world: DID NOT FINISH (see $LOGS/world.log)"
}

# 20, 21, 22, 27: no delay on a listen server, then 100 ms with a server and a client
gate_hold() {
  timeout 150 ./gd run -- --host --map=void --port=$((BASE+6)) --no-ui --no-save --out=$OUT --test=$GATE/gate_hold.gd > "$LOGS/hold_host.log" 2>&1
  timeout 190 ./gd run -- --server --map=void --port=$((BASE+7)) --no-save --lag=100 --test=$GATE/gate_hold.gd > "$LOGS/hold_server.log" 2>&1 &
  local SP=$!; PIDS+=($SP)
  sleep 5
  timeout 150 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$((BASE+7)) --name=Hold --lag=100 --out=$OUT --test=$GATE/gate_hold.gd > "$LOGS/hold_client.log" 2>&1
  kill $SP 2>/dev/null
  [ -f "$D/values.hold.client.lag100.json" ] && echo "hold: done" || echo "hold: DID NOT FINISH (see $LOGS/hold_client.log)"
}

# 13, 43, 47, 96: a window of the invisible desktop, the real interface, real input events; the ammo part changes the session (Barricade, Robot League): its own run
gate_feel() {
  ./gd shot 260 --log-file "$(cygpath -w "$LOGS/feel.log")" -- --host --map=flatgrass --mode=sandbox --port=$((BASE+8)) --no-save --no-first-run --no-vsync --out=$OUT --part=far,victim,flash --test=$GATE/gate_feel.gd > "$LOGS/feel_shot.txt" 2>&1
  ./gd shot 150 --log-file "$(cygpath -w "$LOGS/feel_ammo.log")" -- --host --map=town --mode=barricade --port=$((BASE+8)) --no-save --no-first-run --no-vsync --out=$OUT --part=ammo --tag=feel_ammo --test=$GATE/gate_feel.gd > "$LOGS/feel_ammo_shot.txt" 2>&1
  grep -aq "RESULT DONE" "$LOGS/feel.log" && echo "feel: done" || echo "feel: DID NOT FINISH (see $LOGS/feel.log)"
}

# 82, 84, 85, 86, 88: a server, a walker and a late joiner (150 ms and 2 % loss). A loss pattern is chance: the run is made GATE_NET_RUNS times (3) and the worst
# of each number counts (gate_net.gd merges into the file of the run before; the report says "seen in N of M runs"). The walker runs without the interface in the odd runs and with it in the even ones (the real banner of item 86; the interface changes the timing, and the jump of the held prop was seen without it).
gate_net_run() {
  local P=$((BASE+9)) T=$GATE/gate_net.gd
  timeout 120 ./gd run -- --server --map=flatgrass --port=$P --no-save --lag=150 --loss=2 --test=$T > "$LOGS/net_server$1.log" 2>&1 &
  local SP=$!; PIDS+=($SP)
  sleep 6
  local UI="--no-ui"; [ $(( $1 % 2 )) = 0 ] && UI="--no-first-run"   # odd runs without the interface (as the first version ran: the held prop jumped far in 3 of 6 of those), even runs in the real one (the banner of item 86)
  timeout 110 ./gd run -- --no-save $UI --connect=127.0.0.1:$P --name=Walk --role=walker --lag=150 --loss=2 --out=$OUT --test=$T > "$LOGS/net_walker$1.log" 2>&1 &
  local WP=$!; PIDS+=($WP)
  sleep 22
  timeout 90 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Late --role=late --lag=150 --loss=2 --out=$OUT --test=$T > "$LOGS/net_late$1.log" 2>&1
  wait $WP
  kill $SP 2>/dev/null; sleep 2
}
gate_net() {
  local n=${GATE_NET_RUNS:-3} r
  for r in $(seq 1 $n); do gate_net_run $r; done
  cp "$LOGS/net_walker$n.log" "$LOGS/net_walker.log" 2>/dev/null
  [ -f "$D/values.net.late.json" ] && [ -f "$D/values.net.walker.json" ] && echo "net: done ($n runs, worst of each number counts)" || echo "net: DID NOT FINISH (see $LOGS/net_walker$n.log)"
}

# 89, 94: loading with the real interface (chunks let through slowly), cancel, leaving; then a host leaving a full world in a window
gate_shell() {
  local P=$((BASE+10))
  timeout 130 ./gd run -- --server --map=meadow --port=$P --no-save > "$LOGS/shell_server.log" 2>&1 &
  local SP=$!; PIDS+=($SP)
  sleep 6
  timeout 100 ./gd run -- --no-save --no-first-run --connect=127.0.0.1:$P --name=Shell --role=client --out=$OUT --test=$GATE/gate_shell.gd > "$LOGS/shell_client.log" 2>&1
  kill $SP 2>/dev/null
  ./gd shot 90 --log-file "$(cygpath -w "$LOGS/shell_host.log")" -- --host --map=meadow --mode=sandbox --port=$((BASE+11)) --no-save --no-first-run --no-vsync --role=host --out=$OUT --test=$GATE/gate_shell.gd > "$LOGS/shell_host_shot.txt" 2>&1
  [ -f "$D/values.shell.client.json" ] && [ -f "$D/values.shell.host.json" ] && echo "shell: done" || echo "shell: DID NOT FINISH (see $LOGS/shell_client.log)"
}

# 75: the layout test of the modes that pl1m_layout.sh does not run (its default list is the one in the file; Sandbox has no rounds and was never in it)
gate_layout_rest() {
  local have; have=$(sed -n 's/.*-eq 0 \] && modes=(\(.*\))$/\1/p' game/tests/pl1m_layout.sh)   # the default list of that script (it grows when somebody adds modes to it)
  local todo=()
  for m in sandbox fortwars prophunt traitor hideseek deadlands lastzone barricade laststand flood timeloop; do
    [[ " $have " == *" $m "* ]] || todo+=($m)
  done
  [ ${#todo[@]} -gt 0 ] && game/tests/gate/gate_layout_rest.sh $((BASE+7)) "$D" "${todo[@]}" | sort
}

# 14, 41, 42, 43, 44 (team gun): the 11 weapons x every state in which a shot cannot happen, the crosshair, the hit marker (values.gun.json)
gate_gun() {
  timeout 150 ./gd run -- --host --map=flatgrass --port=$((BASE+5)) --no-ui --no-save --out=$OUT --test=$GATE/gate_gun.gd > "$LOGS/gun.log" 2>&1
  grep -aq "RESULT DONE" "$LOGS/gun.log" && echo "gun: done" || echo "gun: DID NOT FINISH (see $LOGS/gun.log)"
}

# 34, 35, 38, 96, 98, 100 (team block): refusals and pop (listen host with the interface), the effect storm and the flash (windows of the invisible desktop), the beam start
gate_block() {
  local P=$((BASE+5)) t=res://tests
  timeout 150 ./gd run -- --host --map=flatgrass --mode=sandbox --port=$P --no-save --no-first-run --out=$OUT --test=$t/pl2_block.gd > "$LOGS/block.log" 2>&1
  timeout 150 ./gd run -- --host --map=flatgrass --mode=sandbox --port=$P --no-save --no-first-run --out=$OUT --test=$t/pl2_beam.gd > "$LOGS/beam.log" 2>&1
  ./gd shot 270 --log-file "$(cygpath -w "$LOGS/fx.log")" -- --host --map=flatgrass --mode=sandbox --port=$P --no-ui --no-save --no-first-run --no-vsync --out=$OUT --test=$t/pl2_fx.gd > "$LOGS/fx_shot.txt" 2>&1
  ./gd shot 90 --log-file "$(cygpath -w "$LOGS/flash.log")" -- --host --map=flatgrass --mode=sandbox --port=$P --no-save --no-first-run --no-vsync --hour=22.5 --out=$OUT --test=$t/pl2_flash.gd > "$LOGS/flash_shot.txt" 2>&1
  local f; for f in block beam fx flash; do [ -f "$D/values.$f.json" ] && echo "block ($f): done" || echo "block ($f): DID NOT FINISH (see $LOGS/$f.log)"; done
}

# 19, 29 (team tool): where the beam starts against the drawn muzzle, standing, walking, running; the flash message and its rate cap
gate_beams() {
  timeout 200 ./gd run -- --host --map=meadow --port=$((BASE+5)) --no-save --no-ui --out=$OUT --test=res://tests/pl2_beams.gd > "$LOGS/beams.log" 2>&1
  [ -f "$D/values.tool_beams.json" ] && echo "beams: done" || echo "beams: DID NOT FINISH (see $LOGS/beams.log)"
}

# the five survival modes played from the player's seat (team surv), one window at a time, values.surv.<mode>.json
gate_surv() {
  game/tests/pl9s_play.sh "$D" $((BASE+5)) > "$LOGS/surv.log" 2>&1
  ls "$D"/values.surv.*.json > /dev/null 2>&1 && echo "surv: done ($(ls "$D"/values.surv.*.json | wc -l) modes)" || echo "surv: DID NOT FINISH (see $LOGS/surv.log)"
}

# the fast lane runs these two beside the response test (called from group A of polish_gate.sh, before it waits)
gate_bg_start() {
  if want world; then rm -f "$D"/values.world.json; ( gate_world ) & PA+=($!); GATE_DONE_world=1; ser; fi
  if want reload_real; then rm -f "$D"/values.response.reload.* "$D"/md.response.reload.*; ( gate_reload ) & PA+=($!); GATE_DONE_reload_real=1; ser; fi
}

# everything else, one after the other, after group A (called before the report)
gate_new_steps() {
  want world && [ -z "$GATE_DONE_world" ] && { rm -f "$D"/values.world.json; log "world"; gate_world; }
  want reload_real && [ -z "$GATE_DONE_reload_real" ] && { rm -f "$D"/values.response.reload.* "$D"/md.response.reload.*; log "reload_real"; gate_reload; }
  want hold && { rm -f "$D"/values.hold.*; log "hold"; gate_hold; }
  want feel && { rm -f "$D"/values.feel*.json "$D"/md.feel*.md; log "feel"; gate_feel; }
  want net && { rm -f "$D"/values.net.*; log "net"; gate_net; }
  want shell && { rm -f "$D"/values.shell.*; log "shell"; gate_shell; }
  want layout_rest && { log "layout_rest"; gate_layout_rest; }
  want gun && { rm -f "$D"/values.gun.json "$D"/md.gun.md; log "gun"; gate_gun; }
  want beams && { rm -f "$D"/values.tool_beams.json; log "beams"; gate_beams; }
  want block && { rm -f "$D"/values.block.json "$D"/values.beam.json "$D"/values.fx.json "$D"/md.fx.md "$D"/values.flash.json; log "block"; gate_block; }
  want surv && { rm -f "$D"/values.surv.*.json; log "surv"; gate_surv; }
}

# the report of the same kind (fast lane or full) from the last run is what the new one is compared with; else the last full one; else the last report there is; else the wave-1 report
gate_prev() {
  if [ -z "$PREV" ]; then
    local f
    if [ "$ONLY" = "report" ] && [ -f "$G/report.prev.json" ]; then PREV="$G/report.prev.json"   # a re-render of the last numbers: same comparison as before
    else
      for f in "$G/last/report.$NR.json" "$G/last/report.full.json" "$G/report.json"; do
        [ -f "$f" ] && { cp "$f" "$G/report.prev.json"; PREV="$G/report.prev.json"; break; }
      done
    fi
    [ -z "$PREV" ] && PREV="$ROOT/docs/polish/GATE_AFTER_WAVE_1.md"
  fi
}

# The fast lane runs a part once; the PC is shared, and a click that cost 3 ms once is not a regression. Everything that was a pass in the last report and fails now has its
# part (named in retry.json by gate_report.gd) run again, alone, once; the report of that second pass says "Unstable" for what did not fail again. GATE_RETRY=0 turns it off.
gate_retry() {
  [ -z "$GATE_RETRIED" ] && [ $QUICK = 1 ] && { [ -z "$ONLY" ] && [ "$GATE_RETRY" != 0 ] || [ "$GATE_RETRY" = force ]; } || return 0   # force: also for --only runs (to try it)
  local parts; parts=$(sed -n 's/.*"parts":\[\([^]]*\)\].*/\1/p' "$G/retry.json" 2>/dev/null | tr -d '"' | tr -d ' ')
  [ -z "$parts" ] && return 0
  log "a pass that turned into a fail: the parts ($parts) run once more, alone"
  cp "$G/retry.json" "$G/retry.first.json"
  GATE_RETRIED=1 GATE_SERIAL=1 exec "$ROOT/tools/polish_gate.sh" --quick --only=$parts,report --ports=$BASE --prev="$(cygpath -m "$PREV")"
}
