#!/bin/bash
# Wave A, "why joining failed": every reason is tried with real processes (a dedicated server, a client with the real UI, both headless).
# Run from the work folder:  bash game/tests/pl0a_join.sh [first port, default 34040]   (uses ports P to P+9; data folders are isolated in scratch/)
cd "$(dirname "$0")/../.."
P=${1:-34040}
ISO="$PWD/scratch/join_iso"; LOG="$PWD/scratch/join_logs"
rm -rf "$ISO" "$LOG"; mkdir -p "$ISO" "$LOG"
PIDS=()
cleanup() { for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null; done; }
trap cleanup EXIT
bad=0
data() { echo "$(cygpath -m "$ISO/$1")"; }
server() { # name port extra args...
  local n=$1 port=$2; shift 2
  mkdir -p "$ISO/$n"
  APPDATA="$(data $n)" ./gd run -- --server --port=$port --no-save --beacon=false "$@" > "$LOG/srv_$n.log" 2>&1 &
  PIDS+=($!); SRV=$!
  for i in $(seq 1 60); do grep -aq "listening" "$LOG/srv_$n.log" 2>/dev/null && return; sleep 0.5; done
  echo "server $n did not start"; bad=1
}
stop_server() { kill $SRV 2>/dev/null; wait $SRV 2>/dev/null; }
client() { # name limit args...   (runs in the foreground, returns its exit code)
  local n=$1 limit=$2; shift 2
  mkdir -p "$ISO/cli"
  APPDATA="$(data cli)" timeout $((limit + 25)) ./gd run -- --no-save --name=Tester --limit=$limit "$@" --test=res://tests/pl0a_join_client.gd > "$LOG/cli_$n.log" 2>&1
  local rc=$?
  grep -a "pl0a-join" "$LOG/cli_$n.log" | grep -v "^$" | sed "s/^/  [$n] /"
  [ $rc = 0 ] || { echo "  [$n] exit $rc"; bad=1; }
}
echo "== wrong address or code format (no connection)"
client address 30 --stage=address
echo "== nobody answers at that address"
client nobody 40 --connect=127.0.0.1:$((P+9)) --stage=dialog --expect="Nobody answered" --expect-text="127.0.0.1"
echo "== name lookup failed"
client lookup 40 --connect=no-such-name.invalid:24565 --stage=dialog --expect="Name not found" --expect-text="no-such-name.invalid"
echo "== different game version: the player's game is older, then newer; and different content"
server ver $((P+1)); 
client older 40 --connect=127.0.0.1:$((P+1)) --test-proto-shift=-1 --stage=dialog --expect="Different game version" --expect-text="your game"
client newer 40 --connect=127.0.0.1:$((P+1)) --test-proto-shift=1 --stage=dialog --expect="Different game version" --expect-text="the server"
client content 40 --connect=127.0.0.1:$((P+1)) --test-catalog-shift=1 --stage=dialog --expect="Different game content"
stop_server
echo "== wrong password"
server pw $((P+2)) --password=sesame
client password 40 --connect=127.0.0.1:$((P+2)) --stage=dialog --then-password=wrong --expect="Wrong password" --expect-text="not accepted"
stop_server
echo "== server is full"
server full $((P+3)) --max_players=1
mkdir -p "$ISO/hold"; APPDATA="$(data hold)" ./gd run -- --no-ui --no-save --name=Holder --connect=127.0.0.1:$((P+3)) --limit=60 --stage=hold --test=res://tests/pl0a_join_client.gd > "$LOG/cli_hold.log" 2>&1 &
PIDS+=($!); HOLD=$!
sleep 9
client full 40 --connect=127.0.0.1:$((P+3)) --stage=dialog --expect="server is full" --expect-text="Every slot"
kill $HOLD 2>/dev/null; stop_server
echo "== banned (by address)"
mkdir -p "$ISO/ban"; echo '{"127.0.0.1": {"name": "Tester", "time": 1}}' > "$ISO/ban/bans.json"
# the dedicated server reads bans.json from its data folder: Godot's user folder under the isolated APPDATA
UD="$ISO/ban/Godot/app_userdata/Unstable Assembly"; mkdir -p "$UD"; cp "$ISO/ban/bans.json" "$UD/bans.json"
server ban $((P+4))
client banned 40 --connect=127.0.0.1:$((P+4)) --stage=dialog --expect="You are banned" --expect-text="Only the host"
stop_server
echo "== kicked by an admin, after joining"
server kick $((P+5)) --test=res://tests/pl0a_join_server.gd --srv=kick
client kicked 40 --connect=127.0.0.1:$((P+5)) --stage=dialog --expect="You were removed" --expect-text="kicked you"
stop_server
echo "== lost during loading"
server drop $((P+6)) --test=res://tests/pl0a_join_server.gd --srv=drop
client loading 40 --connect=127.0.0.1:$((P+6)) --stage=dialog --expect="lost while loading" --expect-text="still loading"
stop_server
echo "== a running connection is lost: the banner within 2 seconds"
server live $((P+7))
mkdir -p "$ISO/cli"
APPDATA="$(data cli)" timeout 60 ./gd run -- --no-save --name=Tester --connect=127.0.0.1:$((P+7)) --limit=50 --stage=banner --test=res://tests/pl0a_join_client.gd > "$LOG/cli_banner.log" 2>&1 &
PIDS+=($!); BAN=$!
for i in $(seq 1 90); do grep -aq "in game, unix" "$LOG/cli_banner.log" 2>/dev/null && break; sleep 0.5; done
sleep 2
KILLED=$(date +%s%3N)
kill $SRV; wait $SRV 2>/dev/null
wait $BAN; rc=$?
grep -a "pl0a-join" "$LOG/cli_banner.log" | sed 's/^/  [banner] /'
SHOWN=$(grep -a "banner shown, unix" "$LOG/cli_banner.log" | sed 's/.*unix \([0-9]*\),.*/\1/')
if [ -n "$SHOWN" ]; then
  D=$((SHOWN - KILLED)); echo "  banner appeared $D ms after the server was killed"
  [ $D -lt 2000 ] || { echo "  FAIL: more than 2000 ms"; bad=1; }
else echo "  FAIL: no banner"; bad=1; fi
[ $rc = 0 ] || bad=1
echo
if grep -aE "SCRIPT ERROR|^ERROR" "$LOG"/*.log | grep -aqvE "BUG: Unreferenced|leaked at exit|Pages in use|still in use"; then echo "log errors:"; grep -aE "SCRIPT ERROR|^ERROR" "$LOG"/*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use" | head; bad=1; fi
[ $bad = 0 ] && echo "== pl0a_join PASSED" || echo "== pl0a_join FAILED"
exit $bad
