#!/bin/bash
# The depth layers together (docs/DEPTH.md section 4): a dedicated server, two players who act (A, B) and a late joiner.
# Usage: tests/int_depth.sh [port]
# Passes when the server's checks all passed, all three clients ended, and the server, A, B and the late joiner printed
# the same fingerprint of the frozen world (also a player who joined while the stories ran) (blocks, burning cells, water, props by kind) with no error lines.
cd "$(dirname "$0")/../.." || exit 2
P=${1:-27590}
L=scratch/int_depth; rm -rf "$L"; mkdir -p "$L"
timeout 130 ./gd run -- --server --map=void --port=$P --no-save --test=res://tests/int_depth.gd --role=server > $L/server.log 2>&1 &
S=$!
for i in $(seq 1 100); do grep -q "floor ready" $L/server.log 2>/dev/null && break; sleep 0.4; done
timeout 110 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=DepthA --test=res://tests/int_depth.gd --role=a > $L/a.log 2>&1 &
A=$!
timeout 110 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=DepthB --test=res://tests/int_depth.gd --role=b > $L/b.log 2>&1 &
B=$!
# a player who joins while the stories run (fire, water and falling sand are going on), then one after the world froze
for i in $(seq 1 300); do grep -q "ok   S8: B cannot open it" $L/server.log 2>/dev/null && break; sleep 0.3; done
timeout 100 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=DepthM --test=res://tests/int_depth.gd --role=mid > $L/mid.log 2>&1 &
M=$!
for i in $(seq 1 300); do grep -q "FROZEN" $L/server.log 2>/dev/null && break; sleep 0.4; done
timeout 60 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=DepthL --test=res://tests/int_depth.gd --role=late > $L/late.log 2>&1
LR=$?
wait $M; MR=$?
wait $A; AR=$?
wait $B; BR=$?
wait $S; SR=$?
echo "server $SR, A $AR, B $BR, mid-run joiner $MR, late $LR"
grep -h "\[int:" $L/server.log | grep -v FINGERPRINT | grep -E "FAIL|PASS|load|sim:" 
echo "stories: $(grep -h '\[int:server\] ok' $L/server.log | sed 's/.*ok   //; s/:.*//' | sort -u | tr '\n' ' ')"
echo "checks: $(grep -c '\[int:server\] ok' $L/server.log) ok, $(grep -c '\[int:server\] FAIL ' $L/server.log) failed"
FS=$(grep -h FINGERPRINT $L/server.log | head -1 | sed 's/.*FINGERPRINT //')
FA=$(grep -h FINGERPRINT $L/a.log | head -1 | sed 's/.*FINGERPRINT //')
FB=$(grep -h FINGERPRINT $L/b.log | head -1 | sed 's/.*FINGERPRINT //')
FM=$(grep -h FINGERPRINT $L/mid.log | head -1 | sed 's/.*FINGERPRINT //')
FL=$(grep -h FINGERPRINT $L/late.log | head -1 | sed 's/.*FINGERPRINT //')
SAME=0; [ -n "$FS" ] && [ "$FS" = "$FA" ] && [ "$FS" = "$FB" ] && [ "$FS" = "$FM" ] && [ "$FS" = "$FL" ] && SAME=1
echo "server: $FS"; echo "A:      $FA"; echo "B:      $FB"; echo "mid:    $FM"; echo "late:   $FL"; echo "same view: $SAME"
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" $L/*.log | grep -v "max channels\|leaked at exit\|Unreferenced static" | wc -l)
echo "error lines: $ERR"
[ "$SR" = 0 ] && [ "$AR" = 0 ] && [ "$BR" = 0 ] && [ "$MR" = 0 ] && [ "$LR" = 0 ] && [ "$SAME" = 1 ] && [ "$ERR" = 0 ] && echo "== int_depth PASSED" || { echo "== int_depth FAILED"; exit 1; }
