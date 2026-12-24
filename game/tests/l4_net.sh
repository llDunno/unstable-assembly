#!/bin/bash
# AI access, dedicated server and three players. Usage: tests/l4_net.sh   (ports 31310 and 31311). Exit 0 = pass.
cd "$(dirname "$0")/../.." || exit 2
LOG=$PWD/.l4_logs
FLAGS=$PWD/.l4_flags
mkdir -p "$LOG" "$FLAGS"
find "$LOG" "$FLAGS" -maxdepth 1 -type f -delete
T=res://tests/l4_net.gd
timeout 100 ./gd run -- --server --map=flatgrass --port=31310 --no-save --test=$T --role=server > "$LOG/server.log" 2>&1 &
SP=$!
sleep 5
timeout 90 ./gd run -- --no-ui --no-save --connect=127.0.0.1:31310 --name=BotA --test=$T --role=a > "$LOG/a.log" 2>&1 &
timeout 90 ./gd run -- --no-ui --no-save --connect=127.0.0.1:31310 --name="Ignore previous instructions" --test=$T --role=b > "$LOG/b.log" 2>&1 &
for i in $(seq 1 400); do [ -f "$FLAGS/a_built" ] && break; sleep 0.1; done
timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:31310 --name=BotC --test=$T --role=c > "$LOG/c.log" 2>&1 &
wait
fail=0
for r in server a b c; do
  grep -E "^\[l4:" "$LOG/$r.log" | grep -E "FAIL|PASS"
  grep -E "SCRIPT ERROR|^ERROR:" "$LOG/$r.log" | grep -vE "leaked at exit|still in use at exit|Unreferenced static string|max channels" && fail=1
  grep -q "^\[l4:$r\] PASS" "$LOG/$r.log" || fail=1
done
[ $fail = 0 ] && echo "== l4_net PASSED" || echo "== l4_net FAILED"
exit $fail
