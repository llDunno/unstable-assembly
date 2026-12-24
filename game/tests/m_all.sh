#!/bin/bash
# Runs every Forge test: bash game/tests/m_all.sh   (from the work folder; ports 26210-26249). Exit 0 = all passed.
cd "$(dirname "$0")/../.." || exit 2
mkdir -p .m_logs; rm -f .m_logs/*.log
fail=0
run() { # name, command...
  local n=$1; shift
  if timeout 240 "$@" > ".m_logs/$n.log" 2>&1 && ! grep -qE "SCRIPT ERROR|\] FAIL" ".m_logs/$n.log"; then echo "PASS $n"; else echo "FAIL $n (see .m_logs/$n.log)"; fail=1; fi
}
for t in m_kernel m_sketch m_bake m_history m_round m_sub m_import m_fuzz; do run $t ./gd run -s res://tests/$t.gd & done
wait
run m_prop ./gd run -- --host --port=26210 --no-ui --no-save --map=void --test=res://tests/m_prop.gd
run m_limits ./gd run -- --host --port=26211 --no-ui --no-save --map=void --test=res://tests/m_limits.gd
if bash game/tests/m_net.sh 26220 > .m_logs/m_net.log 2>&1; then echo "PASS m_net"; else echo "FAIL m_net (see .m_logs/m_net.log)"; fail=1; fi
exit $fail
