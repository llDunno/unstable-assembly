#!/bin/bash
# Team V5, real-network suites: a dedicated server and headless clients for Time Loop Co-op, Build Telephone and Heist Night. Ports 33730 to 33739.
# Run from the work folder: bash game/tests/v5_net.sh [timeloop|telephone|heist|all]
cd "$(dirname "$0")/../.."
WHICH=${1:-all}; L=scratch/v5_net; mkdir -p $L; RS=0
run() {   # suite port map mode players client...   (client: "name|expect|extra args")
  local suite=$1 port=$2 map=$3 mode=$4 players=$5; shift 5
  : > $L/$suite-server.log
  timeout 120 ./gd run -- --server --port=$port --no-save --beacon=false --mode=$mode --map=$map --test=res://tests/v5_server.gd --suite=$suite --players=$players --limit=100 > $L/$suite-server.log 2>&1 &
  local sp=$!
  for i in $(seq 1 60); do grep -q "listening" $L/$suite-server.log 2>/dev/null && break; sleep 0.5; done
  local pids=()
  for c in "$@"; do
    IFS='|' read -r name expect extra delay <<< "$c"
    ( sleep ${delay:-0}; exec timeout 115 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$port --stay=1 --limit=100 --test=res://tests/v5_client.gd --name=$name --expect=$expect $extra ) > $L/$suite-$name.log 2>&1 &
    pids+=($!)
  done
  wait $sp; local rc=$?
  sleep 1; kill "${pids[@]}" 2>/dev/null
  grep -ah "\[v5\]" $L/$suite-server.log | cut -c1-200
  for c in "$@"; do
    IFS='|' read -r name expect extra delay <<< "$c"
    grep -ah "\[v5c\] OK\|\[v5c\] FAIL" $L/$suite-$name.log | cut -c1-200 | head -2
    grep -aq "\[v5c\] OK" $L/$suite-$name.log || { echo "client $name did not see what it expected"; rc=1; }
  done
  if grep -aE "SCRIPT ERROR|^ERROR:" $L/$suite-*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels|PagedAllocator" | head -3 | grep -q .; then
    echo "log errors in $suite:"; grep -aE "SCRIPT ERROR|^ERROR:" -A2 $L/$suite-*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|still in use|max channels" | head -8; rc=1
  fi
  return $rc
}
if [[ $WHICH == timeloop || $WHICH == all ]]; then
  run timeloop 33730 echo_works timeloop 2 "P1|tlstate,ghosts:2|--act=skip" "P2|tlstate,ghosts:2|--act=skip" "P3|tlstate,ghosts:4||9" || RS=1
fi
if [[ $WHICH == telephone || $WHICH == all ]]; then
  run telephone 33732 whisper_hall telephone 3 "P1|reveal,stage|--play=tele" "P2|reveal,stage|--play=tele" "P3|reveal,stage|--play=tele" "P4|reveal,stage||9" || RS=1
fi
if [[ $WHICH == heist || $WHICH == all ]]; then
  run heist 33734 vault_row heist 2 "P1|heist:attack|" "P2|heist:attack|" "P3|heist:attack||3" || RS=1
fi
exit $RS
