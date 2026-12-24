#!/bin/bash
# Wave A, it starts: the first launch, a crash, Continue, and the safe start, with real processes and isolated data folders
# (APPDATA is set per process, the player's own folder is never used). Run from the work folder:  bash game/tests/pl0a_start.sh [port, default 34050]
cd "$(dirname "$0")/../.."
P=${1:-34050}
ISO="$PWD/scratch/start_iso"; LOG="$PWD/scratch/start_logs"
rm -rf "$ISO" "$LOG"; mkdir -p "$ISO" "$LOG"
bad=0
run() { # folder name limit args...   (foreground)
  local d=$1 n=$2 limit=$3; shift 3
  mkdir -p "$ISO/$d"
  APPDATA="$(cygpath -m "$ISO/$d")" timeout $limit ./gd run -- --beacon=false "$@" > "$LOG/$n.log" 2>&1
  local rc=$?
  grep -a "\[pl0a" "$LOG/$n.log" | grep -avE "ok   " | sed "s/^/  [$n] /"
  echo "  [$n] exit $rc, $(grep -ac 'ok   ' "$LOG/$n.log") checks ok"
  return $rc
}
echo "== first launch (no menu, Yard, physgun, toys), then a crash right after a build"
run first first 150 --play-port=$P --first-launch --crash --test=res://tests/pl0a_first.gd --stage=first || true
grep -aq "PASS before the crash" "$LOG/first.log" || { echo "  FAIL: first launch"; bad=1; }
grep -aq "killing myself" "$LOG/first.log" || { echo "  FAIL: no crash happened"; bad=1; }
grep -a "data folder" "$LOG/first.log" | head -1
echo "== second start: the menu offers Continue, it brings the build back"
run first menu 150 --play-port=$P --test=res://tests/pl0a_first.gd --stage=menu || bad=1
echo "== first launch while the port is taken: the menu comes back with the reason"
mkdir -p "$ISO/busy" "$ISO/fail"
APPDATA="$(cygpath -m "$ISO/busy")" ./gd run -- --server --port=$((P+8)) --no-save --beacon=false > "$LOG/busy_server.log" 2>&1 &
BUSY=$!
for i in $(seq 1 60); do grep -aq "listening" "$LOG/busy_server.log" 2>/dev/null && break; sleep 0.5; done
run fail failure 120 --play-port=$((P+8)) --first-launch --stage=failure --test=res://tests/pl0a_first.gd || bad=1
kill $BUSY 2>/dev/null; wait $BUSY 2>/dev/null
echo "== a start by joining does not use up the first launch (the settings stay untouched)"
run join join 90 --connect=127.0.0.1:$((P+1)) --limit=30 --stage=dialog --expect="Nobody answered" --test=res://tests/pl0a_join_client.gd || bad=1
test -f "$ISO/join/Godot/app_userdata/Unstable Assembly/settings.cfg" && grep -aq "launched" "$ISO/join/Godot/app_userdata/Unstable Assembly/settings.cfg" && { echo "  FAIL: a joiner's first start was noted as a launch"; bad=1; } || echo "  ok: no 'launched' note after a start by joining"
echo "== safe start: two starts that never finish (killed a second after they began), then the third is safe"
for i in 1 2; do
  mkdir -p "$ISO/guard"
  APPDATA="$(cygpath -m "$ISO/guard")" ./gd run -- --start-guard --no-first-run --stage=hang --test=res://tests/pl0a_guard.gd > "$LOG/hang$i.log" 2>&1 &
  PID=$!
  for j in $(seq 1 120); do grep -aq "counted, now hanging" "$LOG/hang$i.log" 2>/dev/null && break; sleep 0.5; done
  sleep 1; kill $PID 2>/dev/null; wait $PID 2>/dev/null   # one second after the start was counted: it never gets to "running"
  echo "  start $i killed before it finished: counter $(grep -a pending "$ISO/guard/Godot/app_userdata/Unstable Assembly/start_guard.cfg" | tr -d '\r')"
done
run guard safe3 90 --start-guard --no-first-run --stage=check --expect=safe --test=res://tests/pl0a_guard.gd || bad=1
echo "== the start after a safe one that finished is normal again"
run guard normal4 90 --start-guard --no-first-run --stage=check --expect=normal --test=res://tests/pl0a_guard.gd || bad=1
echo "== the Quit button after a second counts as a finished start: two quick quits do not make the next start safe"
for i in 1 2; do
  mkdir -p "$ISO/quit"
  APPDATA="$(cygpath -m "$ISO/quit")" timeout 60 ./gd run -- --start-guard --no-first-run --stage=quit --test=res://tests/pl0a_guard.gd > "$LOG/quit$i.log" 2>&1
  c=$(grep -a pending "$ISO/quit/Godot/app_userdata/Unstable Assembly/start_guard.cfg" | tr -d '\r')
  echo "  quit $i: $(grep -a 'counter before' "$LOG/quit$i.log"), after Quit: $c"
  [ "$c" = "pending=0" ] || { echo "  FAIL: Quit left the start counted"; bad=1; }
done
run quit normal3 90 --start-guard --no-first-run --stage=check --expect=normal --test=res://tests/pl0a_guard.gd || bad=1
echo "== a settings.cfg with values of the wrong kind still reaches the menu, without script errors"
BC="$ISO/badcfg/Godot/app_userdata/Unstable Assembly"; mkdir -p "$BC"
printf '[user]\n\nquality="loud"\nname=[1, 2]\npalette=[]\nmusic_on=3\nfov="wide"\nsensitivity="x"\nui_scale="big"\nbind_jump="Q"\nvol_master=[]\nflash_level="a"\nshake_level={}\nhints_done="yes"\nlast_world=5\nhost_port="abc"\nmax_fps="fast"\nfullscreen="no"\nvsync=7\nview_bob="maybe"\nreduced_motion=[1]\nlaunched=true\n' > "$BC/settings.cfg"
run badcfg badcfg 90 --start-guard --no-first-run --stage=check --expect=normal --test=res://tests/pl0a_guard.gd || bad=1
echo "== --safe-graphics by hand"
run guard2 flag 90 --start-guard --no-first-run --safe-graphics --stage=check --expect=safe --test=res://tests/pl0a_guard.gd || bad=1
echo
if grep -aE "SCRIPT ERROR|^ERROR" "$LOG"/*.log | grep -aqvE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|Couldn't create an ENet host"; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR" "$LOG"/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|Couldn't create an ENet host" | head; bad=1; fi
[ $bad = 0 ] && echo "== pl0a_start PASSED" || echo "== pl0a_start FAILED"
exit $bad
