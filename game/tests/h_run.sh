#!/bin/bash
# H multi-process tests: tests/h_run.sh privacy  (ports 26150 and 26151). Exit 0 = pass.
cd "$(dirname "$0")/../.." || exit 2
mkdir -p .h_logs; rm -f .h_logs/*.log
fail=0
case $1 in
privacy)
  timeout 60 ./gd run -- --server --port=26150 --no-save --map=void --password=pw-secret-9 --allow_recording=false --test=res://tests/h_privacy.gd --scn=denied > .h_logs/denied.server.log 2>&1 &
  timeout 60 ./gd run -- --server --port=26151 --no-save --map=void --password=pw-secret-9 --test=res://tests/h_privacy.gd --scn=open > .h_logs/open.server.log 2>&1 &
  sleep 3
  timeout 50 ./gd run -- --no-ui --no-save --connect=127.0.0.1:26150 --password=pw-secret-9 --name=Denied --test=res://tests/h_privacy.gd --scn=denied > .h_logs/denied.bot.log 2>&1 &
  timeout 50 ./gd run -- --no-ui --no-save --connect=127.0.0.1:26151 --password=pw-secret-9 --port=26151 --name=Opener --test=res://tests/h_privacy.gd --scn=open > .h_logs/open.bot.log 2>&1 &
  wait
  for f in .h_logs/denied.bot.log .h_logs/open.bot.log; do
    grep -E "SCRIPT ERROR|ERROR:" $f > /dev/null && { echo "!! errors in $f"; grep -E "SCRIPT ERROR|ERROR:" -A3 $f | head; fail=1; }
    grep -E "\[test\]" $f; grep -q "\[test\] PASS" $f || fail=1
  done ;;
*) echo "usage: h_run.sh privacy"; exit 2 ;;
esac
[ $fail = 0 ] && echo "== $1 PASSED" || echo "== $1 FAILED"
exit $fail
