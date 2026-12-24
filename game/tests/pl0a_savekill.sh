#!/bin/bash
# Saves are written next to the old file and moved in: killing the game at any moment leaves a whole world (or the copy from the
# save before). N trials: a process saves in a loop, is killed after a random time, and the save is loaded again.
#   bash game/tests/pl0a_savekill.sh [port, default 34110] [trials, default 12]
cd "$(dirname "$0")/../.."
P=${1:-34110}; N=${2:-12}
ISO="$PWD/scratch/savekill"; rm -rf "$ISO"; mkdir -p "$ISO"
bad=0; recovered=0; empty=0
for i in $(seq 1 $N); do
  D="$(cygpath -m "$ISO/t$i")"; mkdir -p "$ISO/t$i"
  APPDATA="$D" ./gd run -- --no-ui --beacon=false --test=res://tests/pl0a_savekill.gd --stage=loop --test-port=$P > "$ISO/loop$i.log" 2>&1 &
  PID=$!
  for j in $(seq 1 100); do grep -aq "savekill\] saving" "$ISO/loop$i.log" 2>/dev/null && break; sleep 0.2; done
  sleep $(awk -v r=$RANDOM 'BEGIN { printf "%.2f", 0.1 + (r % 190) / 100 }')   # 0.1 to 2 seconds after saving began
  # the game is a console wrapper and the real process under it: kill the ones started with this test's own port and stage
  powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { \$_.CommandLine -like '*pl0a_savekill.gd*--stage=loop*--test-port=$P*' } | ForEach-Object { Stop-Process -Id \$_.ProcessId -Force }" > /dev/null 2>&1
  wait $PID 2>/dev/null
  APPDATA="$D" timeout 60 ./gd run -- --no-ui --beacon=false --test=res://tests/pl0a_savekill.gd --stage=check --test-port=$P > "$ISO/check$i.log" 2>&1
  rc=$?
  line=$(grep -a "RESULT" "$ISO/check$i.log" | head -1)
  echo "trial $i: exit $rc  ${line#*RESULT }"
  [ $rc = 0 ] || bad=$((bad + 1))
  echo "$line" | grep -q "recovered_from_bak=true" && recovered=$((recovered + 1))
  echo "$line" | grep -q "saved_before=false" && empty=$((empty + 1))
done
echo "== $N trials: $bad lost a world or left a whole file empty, $recovered came back from the .bak copy, $empty were killed before the first save finished"
[ $bad = 0 ] && echo "== pl0a_savekill PASSED" || echo "== pl0a_savekill FAILED"
exit $bad
