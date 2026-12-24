#!/bin/bash
# The polish gate: scores the 100 items of docs/POLISH.md and writes scratch/gate/report.md and report.json.
#   tools/polish_gate.sh [--quick] [--only=sounds,probe,resp0,resp100,ui,rounds,cues,layout,hitch,storm,report] [--ports=34000] [--cold-cache] [--prev=<report.json or .md>]
#   more parts (tools/polish_gate_steps.sh, wave 8): world, reload_real, hold, feel, net, shell, layout_rest; of the other teams: gun, block, beams, surv (full run or --only)
# Ports: N to N+13 (--ports=N, default 34000). Run it from the root of a worktree. About 25 minutes; --quick is the fast lane: one trial per action, no tool matrix or
# weapon table, and only the parts that break first when somebody changes a mode, a tool or the interface: the sound table, the response at 0 and 100 ms, a real reload
# (reload_real), the server's refusals and the steps (world), the interface probe. Left out of it (add with --only=...): probe, storm, hitch, rounds, cues, layout, layout_rest,
# hold, feel, net, shell, gun, block, beams, surv. The report says what newly passes and newly fails against the last report (--prev, else the one this worktree made before, else GATE_AFTER_WAVE_1.md). --only=... redoes some parts and keeps the rest.
# The hitch runs keep their shader cache between gate runs (warm, steady state); --cold-cache empties it first (a first launch).
#   A  (parallel)  sound table, probes without a window, response with no delay and with 100 ms delay (server + client each): six game processes
#      (the fast lane adds the interface probe there; world and the real reload follow when those are over: never more than six at once; GATE_SERIAL=1: one test at a time)
#      A part whose number was a pass before and fails now is run once more, alone (--quick; GATE_RETRY=0 turns it off): "Unstable" in the report is a value that moved on a busy PC.
#   B  (alone)     hitch runs, a busy scripted run, graphics Medium, no VSync
#   C              effect storm per graphics level
#   D              report: tools/polish_gate_rules.json + the measurements -> verdict per item
# The game never opens on a real monitor (./gd run is headless, ./gd shot uses the invisible desktop). Settings, saves and
# blueprints live in an own data folder (APPDATA points into scratch/gate), never in the player's real one.
# Per-item rules are data: tools/polish_gate_rules.json. Measurements are written by game/tests/gate/*.gd.
cd "$(dirname "$0")/.." || exit 2
ROOT=$PWD
QUICK=0; ONLY=""; BASE=34000; COLD=0; PREV=""
export GATE_RETRY=${GATE_RETRY:-1}
for a in "$@"; do
  case $a in
    --quick) QUICK=1 ;;
    --only=*) ONLY=${a#--only=} ;;
    --ports=*) BASE=${a#--ports=} ;;
    --cold-cache) COLD=1 ;;
    --prev=*) PREV=${a#--prev=} ;;
    *) echo "usage: tools/polish_gate.sh [--quick] [--only=a,b] [--ports=N] [--cold-cache] [--prev=file]"; exit 2 ;;
  esac
done
want() {   # a part runs when --only names it, or when there is no --only (the fast lane leaves out the slow parts)
  [ -n "$ONLY" ] && { [[ ",$ONLY," == *",$1,"* ]]; return; }
  [ $QUICK = 1 ] && [[ ",probe,storm,hitch,rounds,cues,layout,layout_rest,hold,feel,net,shell,gun,block,beams,surv," == *",$1,"* ]] && return 1
  return 0
}
G=$ROOT/scratch/gate; D=$G/data; LOGS=$G/logs
mkdir -p "$D" "$LOGS" "$G/appdata"
# own data folders: a clean one (first-launch settings) and one that starts on graphics Medium
APP_CLEAN=$(cygpath -w "$G/appdata"); APP_MED=$(cygpath -w "$G/appdata_medium")
MEDDIR="$G/appdata_medium/Godot/app_userdata/Unstable Assembly"; mkdir -p "$MEDDIR"
printf '[user]\n\nquality=1\n' > "$MEDDIR/settings.cfg"
OUT=$(cygpath -m "$D")
[ -z "$ONLY" ] && [ $QUICK = 0 ] && rm -rf "$D" && mkdir -p "$D"   # a whole run starts from nothing; --only and the fast lane keep the numbers of the parts they do not run
# ... and the report says from which run those numbers are (meta.json: kept_from)
KEPT=""; [ -f "$D/meta.json" ] && [ -z "$GATE_RETRIED" ] && KEPT=$(sed -n 's/.*"date": "\([^"]*\)", "commit": "\([^"]*\)", "mode": "\([^"]*\)".*/commit \2, mode \3, \1/p' "$D/meta.json")
[ -n "$GATE_RETRIED" ] && KEPT=$GATE_KEPT; export GATE_KEPT=$KEPT
T0=${GATE_T0:-$(date +%s)}; export GATE_T0=$T0
PIDS=()
cleanup() { for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done; }
trap cleanup EXIT
log() { echo "[gate $(( $(date +%s) - T0 )) s] $*"; }
source "$ROOT/tools/polish_gate_steps.sh"   # world, reload_real, hold, feel, net, shell, layout_rest and what goes with them (wave 8)

# the real player data folder is never opened: only its newest file time is compared before and after, to show it was not written by this run
REAL_BASE="$(cygpath -u "$USERPROFILE")/AppData/Roaming/Godot/app_userdata"
REAL_OLD="$REAL_BASE/Blockyard"; REAL_NEW="$REAL_BASE/Unstable Assembly"   # both the old and the new folder name are watched
newest() { local d; for d in "$REAL_OLD" "$REAL_NEW"; do [ -d "$d" ] && find "$d" -type f -printf '%T@\n' 2>/dev/null; done | sort -n | tail -1 | grep . || echo none; }
REAL_BEFORE=${GATE_REAL_BEFORE:-$(newest)}; export GATE_REAL_BEFORE=$REAL_BEFORE

if [ $QUICK = 1 ]; then NR=quick; HS=25; else NR=full; HS=130; fi
SHOT_T=$([ $QUICK = 1 ] && echo 150 || echo 480)
GATE=res://tests/gate

# ---- one response run: dedicated server plus one windowed client ----------------------------------------------
resp() {   # lag ms, port
  local LAG=$1 P=$2 X=""
  [ $QUICK = 1 ] && X="--quick"
  timeout $((SHOT_T + 60)) ./gd run -- --server --map=flatgrass --mode=sandbox --port=$P --no-save --lag=$LAG --test=$GATE/gate_response.gd > "$LOGS/resp${LAG}_server.log" 2>&1 &
  local SP=$!; PIDS+=($SP)
  sleep 7
  APPDATA=$APP_CLEAN ./gd shot $SHOT_T --log-file "$(cygpath -w "$LOGS/resp${LAG}_client.log")" -- --no-ui --no-save --no-vsync --connect=127.0.0.1:$P --name=Gate --lag=$LAG --out=$OUT $X --test=$GATE/gate_response.gd > "$LOGS/resp${LAG}_shot.txt" 2>&1
  kill $SP 2>/dev/null
  grep -q "RESULT DONE" "$LOGS/resp${LAG}_client.log" && echo "response lag $LAG: done" || echo "response lag $LAG: DID NOT FINISH (see $LOGS/resp${LAG}_client.log)"
}

# item 3 (and 6, 65): the reload is measured in a mode with ammo (Last Stand on the Bunker), where R really starts one: dedicated server plus one windowed client, only the reload row
resp_ammo() {   # lag ms, port
  local LAG=$1 P=$2 X=""
  [ $QUICK = 1 ] && X="--quick"
  timeout 150 ./gd run -- --server --map=bunker --mode=laststand --port=$P --no-save --lag=$LAG --test=$GATE/gate_response.gd > "$LOGS/ammo${LAG}_server.log" 2>&1 &
  local SP=$!; PIDS+=($SP)
  sleep 7
  APPDATA=$APP_CLEAN ./gd shot 120 --log-file "$(cygpath -w "$LOGS/ammo${LAG}_client.log")" -- --no-ui --no-save --no-vsync --connect=127.0.0.1:$P --name=Gate --lag=$LAG --out=$OUT $X --only=reload --test=$GATE/gate_response.gd > "$LOGS/ammo${LAG}_shot.txt" 2>&1
  kill $SP 2>/dev/null
  grep -q "RESULT DONE" "$LOGS/ammo${LAG}_client.log" && echo "reload in a mode with ammo, lag $LAG: done" || echo "reload in a mode with ammo, lag $LAG: DID NOT FINISH (see $LOGS/ammo${LAG}_client.log)"
}

export APPDATA=$APP_CLEAN
if want sounds || want probe || want resp0 || want resp100 || { [ $QUICK = 1 ] && want storm; }; then
  log "A: sound table, probes, response (no delay, 100 ms delay) in parallel"
  PA=()
  want sounds && rm -f "$D"/values.sounds.json "$D"/md.sounds.md "$D"/values.snd.json
  want probe && rm -f "$D"/values.probe.json "$D"/md.probes.md "$D"/values.anim.json
  { want resp0 || want resp100; } && rm -f "$D"/values.response.lag$(want resp0 && echo 0 || echo X).json "$D"/md.response.lag$(want resp0 && echo 0 || echo X).md
  want resp100 && rm -f "$D"/values.response.lag100.json "$D"/md.response.lag100.md
  want storm && [ $QUICK = 1 ] && rm -f "$D"/values.storm.json "$D"/md.caps.md
  # the sound table (static) and the sound behaviour test (tests/snd_wave3.gd: loops, variation, distance, ducking, storm; no world, no port) run one after the other
  if want sounds; then { timeout 200 ./gd run -- --no-ui --no-save --test=res://tests/snd_wave3.gd --out=$OUT > "$LOGS/snd.log" 2>&1; ./gd run -s $GATE/gate_sounds.gd -- --out=$OUT > "$LOGS/sounds.log" 2>&1; } & PA+=($!); ser; fi
  if want probe; then timeout 200 ./gd run -- --host --map=flatgrass --port=$((BASE+2)) --no-ui --no-save --out=$OUT $([ $QUICK = 1 ] && echo --quick) --test=$GATE/gate_probe.gd > "$LOGS/probe.log" 2>&1 & PA+=($!); ser; fi
  if want resp0; then resp 0 $BASE & PA+=($!); ser; fi
  if want resp100; then sleep 1; resp 100 $((BASE+1)) & PA+=($!); ser; fi
  if [ $QUICK = 1 ] && want ui; then gate_ui & PA+=($!); GATE_DONE_ui=1; ser; fi   # the fast lane: the interface probe in this group (it needs no quiet), world and the real reload when this group is over
  if [ $QUICK = 1 ] && want storm; then
    # starts when the sound-table run is over: never more than 6 game processes at once
    { for i in $(seq 1 60); do [ -f "$D/values.sounds.json" ] && break; sleep 1; done
      timeout 150 ./gd shot 120 --log-file "$(cygpath -w "$LOGS/storm.log")" -- --host --map=flatgrass --port=$((BASE+4)) --no-ui --no-save --no-vsync --quick --out=$OUT --test=$GATE/gate_storm.gd > "$LOGS/storm_shot.txt" 2>&1; } & PA+=($!)
  fi
  for p in "${PA[@]}"; do wait $p; done
  # the reload row, in a mode with ammo, one run after the other (never more than 6 game processes)
  want resp0 && { rm -f "$D"/values.response.ammo0.json "$D"/md.response.ammo0.md; resp_ammo 0 $BASE; }
  want resp100 && { rm -f "$D"/values.response.ammo100.json "$D"/md.response.ammo100.md; resp_ammo 100 $((BASE+1)); }
  PA=(); gate_bg_start   # world and reload_real: after the response runs (ten game processes at once was too much for the frame counts); never more than six at a time
  for p in "${PA[@]}"; do wait $p; done
  # wave 7 (animation): where every gun and tool points, where the muzzle is and what a fight costs, no window (items 19, 29); about two minutes
  want probe && timeout 400 ./gd run -- --no-ui --no-save --out=$OUT --part=aim,muzzle,crowd --test=res://tests/pl1_anim.gd > "$LOGS/anim.log" 2>&1
  log "A done"
fi

want ui && [ -z "$GATE_DONE_ui" ] && gate_ui   # the interface layer (steps file); the fast lane runs it in group A

if want rounds; then   # gate items 91 and 92: one real round per mode, countdown, start, last ten seconds, end (game/tests/pl1m1_rounds.gd, two at a time, ports N+2 and N+3)
  rm -f "$D"/values.rounds.*.json
  log "A3: rounds of the modes (about 4 minutes)"
  game/tests/pl1m1_rounds.sh "$D" $((BASE+2)) $((BASE+3)) | tee -a "$LOGS/rounds.txt"
fi

if want cues; then   # start, end, win, lose and the last ten seconds of every mode with rounds (items 91, 92; game/tests/pl1m_cues.sh, ports N+3 and N+4, about 6 minutes)
  rm -f "$D"/values.cues.*.json
  log "A3: cues of every mode with rounds"
  [ $QUICK = 1 ] && CUEMODES="brawl skystack racecircuit heist" || CUEMODES=""
  game/tests/pl1m_cues.sh $((BASE+3)) "$D" $CUEMODES | sort
fi

if want layout; then   # no overlap in the screen of each converted mode (item 75; game/tests/pl1m_layout.sh, ports N+3 and N+4, about 12 minutes for the 22 modes)
  rm -f "$D"/values.layout.*.json
  log "A4: layout of the converted modes"
  [ $QUICK = 1 ] && LAYMODES="racecircuit heist" || LAYMODES=""
  game/tests/pl1m_layout.sh $((BASE+3)) "$D" $LAYMODES | sort
fi

if want hitch; then
  rm -f "$D"/values.hitch* "$D"/md.hitches.* 2>/dev/null
  # the first run after the shader cache was emptied is what a new player gets: --cold-cache wipes the cache of the Medium data folder
  [ $COLD = 1 ] && rm -rf "$MEDDIR/shader_cache"
  RUNS=$([ $QUICK = 1 ] && echo 1 || echo 2)
  for r in $(seq 1 $RUNS); do
    log "B: hitch run $r of $RUNS ($HS s, graphics Medium)"
    APPDATA=$APP_MED ./gd shot $((HS + 60)) --log-file "$(cygpath -w "$LOGS/hitch$r.log")" -- --host --map=meadow --mode=sandbox --port=$((BASE+3)) --no-save --no-vsync --run=$r --seconds=$HS --out=$OUT --test=$GATE/gate_hitch.gd > "$LOGS/hitch${r}_shot.txt" 2>&1
    grep -q "RESULT DONE" "$LOGS/hitch$r.log" && echo "hitch run $r: done" || echo "hitch run $r: DID NOT FINISH (see $LOGS/hitch$r.log)"
  done
fi

if want storm && [ $QUICK = 0 ]; then
  rm -f "$D"/values.storm.json "$D"/md.caps.md 2>/dev/null
  log "C: effect storm (High, Medium, Low)"
  ./gd shot 200 --log-file "$(cygpath -w "$LOGS/storm.log")" -- --host --map=flatgrass --port=$((BASE+4)) --no-ui --no-save --no-vsync --out=$OUT --test=$GATE/gate_storm.gd > "$LOGS/storm_shot.txt" 2>&1
  grep -q "RESULT DONE" "$LOGS/storm.log" && echo "storm: done" || echo "storm: DID NOT FINISH (see $LOGS/storm.log)"
fi

gate_new_steps   # world and reload_real when they were not started above, hold, feel, net, shell, layout_rest

if want report; then
  REAL_AFTER=$(newest)
  # names and times only, never contents. Written during this run = by a program that was not given the folder of this gate (every game process here has APPDATA=scratch/gate); the names say which
  [ "$REAL_BEFORE" = "$REAL_AFTER" ] && REALNOTE="unchanged (newest file time $REAL_BEFORE before and after)" || REALNOTE="NEWEST FILE TIME CHANGED ($(date -d "@${REAL_BEFORE%.*}" +%H:%M:%S 2>/dev/null) -> $(date -d "@${REAL_AFTER%.*}" +%H:%M:%S 2>/dev/null)); files there newer than the start of this run: $(find "$REAL_OLD" "$REAL_NEW" -type f -newermt "@$T0" -printf '%P ' 2>/dev/null | head -c 300); every game process of this run had APPDATA=scratch/gate, so another program wrote there (not shown untouched)"
  if [ "$ONLY" != "report" ] || [ ! -f "$D/meta.json" ]; then   # --only=report only rebuilds the report of the last measurements
  printf '{"date": "%s", "commit": "%s", "mode": "%s", "seconds": "%s", "branch": "%s", "real_data_folder": "%s", "kept_from": "%s"}\n' "$(date +%F)" "$(git rev-parse --short HEAD)$(git diff --quiet HEAD -- game tools docs 2>/dev/null || echo '+changes')" "$NR" "$(( $(date +%s) - T0 ))" "$(git rev-parse --abbrev-ref HEAD)" "$REALNOTE" "$GATE_KEPT" > "$D/meta.json"
  fi
  log "D: report"
  gate_prev
  RETRYARG=""; [ -n "$GATE_RETRIED" ] && RETRYARG="--retry=$(cygpath -m "$G/retry.first.json")"
  ./gd run -s $GATE/gate_report.gd -- --dir=$OUT --rules=$(cygpath -m "$ROOT/tools/polish_gate_rules.json") --out=$(cygpath -m "$G") --prev=$(cygpath -m "$PREV") --judge=$(cygpath -m "$ROOT/docs/polish/JUDGE_ANSWERS.json") --sheet=$(cygpath -m "$ROOT/docs/polish/JUDGE_SHEET.md") $RETRYARG 2>&1 | grep -E "^\[gate\]|SCRIPT ERROR|Parse Error"
  gate_retry "$@"   # the fast lane: a pass that turned into a fail is measured once more, alone (steps file); this call does not return when it has
  { [ -z "$ONLY" ] || [ -n "$GATE_RETRIED" ]; } && mkdir -p "$G/last" && cp "$G/report.json" "$G/last/report.$NR.json"   # the next run compares with the last report of its own kind
  echo "report: $G/report.md   $G/report.json   (total time $(( $(date +%s) - T0 )) s)"
fi
