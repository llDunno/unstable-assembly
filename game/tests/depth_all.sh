#!/bin/bash
# Runs every single-process suite of the depth layer and its neighbours, six at a time, each on its own port:
#   tests/depth_all.sh [first port]
# A suite passes when it exits 0 and its log has no error line (known harmless: max channels, leaked at exit, Unreferenced static
# string). The networked ones (s_net.sh, t_net.sh, u_net.sh, v_net.sh, k_net.sh, int_depth.sh, int_grief.sh) are run by hand.
cd "$(dirname "$0")/../.." || exit 2
B=${1:-28100}; L=scratch/all; rm -rf "$L"; mkdir -p "$L"
SUITES="int_review t_thrown s_loose s_water s_hit s_fire s_ice s_rights:--mode=fortwars s_tools t_states t_float t_fire t_review t_sound u_carry u_chest u_door u_eat u_review u_seat u_swim v_unit k_foundation k_adv m_limits m_prop b_tools"
i=0; running=0
for s in $SUITES; do
  name=${s%%:*}; extra=""; [[ "$s" == *:* ]] && extra=${s#*:}
  i=$((i+1)); port=$((B+1+i%24))
  ( timeout 100 ./gd run -- --host --map=void --port=$port --no-ui --no-save $extra --test=res://tests/$name.gd > $L/$name.log 2>&1; echo $? > $L/$name.rc ) &
  running=$((running+1)); if [ $running -ge 6 ]; then wait -n; running=$((running-1)); fi
done
wait
fail=0
for s in $SUITES; do
  name=${s%%:*}; rc=$(cat $L/$name.rc 2>/dev/null)
  err=$(grep -E "SCRIPT ERROR|^ERROR:" $L/$name.log | grep -v "max channels\|leaked at exit\|Unreferenced static\|Pages in use exist at exit" | wc -l)
  if [ "$rc" = 0 ] && [ "$err" = 0 ]; then echo "ok   $name"; else echo "FAIL $name (exit $rc, $err error lines)"; fail=1; fi
done
exit $fail
