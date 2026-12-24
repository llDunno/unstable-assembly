#!/bin/bash
# The Yard's grenade at 100 ms round trip on Low graphics, with pictures (scratch/rfw/net_low_throw_*.png). Usage: tests/rf_yard_wreck_net.sh [port] [extra args for the client]
cd "$(dirname "$0")/../.." || exit 2
P=${1:-35712}; shift; EXTRA="$*"
export APPDATA="$PWD/scratch/ad_net"; rm -rf "$APPDATA"; mkdir -p "$APPDATA" scratch/rfw
T=res://tests/rf_yard_wreck_net.gd
timeout 150 ./gd run -- --server --map=yard --mode=sandbox --port=$P --no-save --beacon=false --test=$T --out=$(cygpath -m "$PWD/scratch/rfw") > scratch/rfw/net_server.log 2>&1 &
SP=$!
sleep 6
GD_LOG="$(cygpath -w "$PWD/scratch/rfw/net_client.log")" ./gd shot 110 --resolution 1280x720 -- --no-ui --no-save --connect=127.0.0.1:$P --name=Ann --test=$T --out=$(cygpath -m "$PWD/scratch/rfw") $EXTRA > /dev/null 2>&1
kill $SP 2>/dev/null; wait $SP 2>/dev/null
grep -a "rfwn\|SCRIPT ERROR" scratch/rfw/net_client.log scratch/rfw/net_server.log | sed 's/^.*scratch\/rfw\///'
grep -aq '\[rfwn-cl\] PASS' scratch/rfw/net_client.log
