#!/bin/bash
# Large world tests. From the work folder:  bash game/tests/w_large.sh <scn> [bots] [seconds] [port] [extra args]
#   scn: walk | edit1 then edit2 (restart) | pins1 then pins2 (restart) | far (needs 2 bots, second joins late) | contr
# SIZE=1024x128x1024 (default) picks the world size; logs go to scratch/wl_<scn>.*.log
cd "$(dirname "$0")/../.." || exit 2
SCN=$1; N=${2:-1}; D=${3:-30}; P=${4:-26620}; EXTRA=${5:-}
SZ=${SIZE:-1024x128x1024}; MAP=${MAP:-frontier}
mkdir -p scratch
WD="scratch/wl_world_${SCN%[12]}_$SZ"
case $SCN in edit2|pins2) ;; *) rm -rf "$WD";; esac
WDA="$(cygpath -m "$PWD/$WD")"
T="--no-save --test=res://tests/w_large.gd --scn=$SCN --nbots=$N --dur=$D"
timeout $((D+120)) ./gd run -- --server --port=$P --map=$MAP --world-size=$SZ --world-dir="$WDA" --seed=4242 --pin-limit-owner=20 --pin-limit-server=200 $T $EXTRA > scratch/wl_$SCN.server.log 2>&1 &
for i in $(seq 80); do grep -q listening scratch/wl_$SCN.server.log && break; sleep 0.5; done
for i in $(seq $N); do
  if [ "$SCN" = far ] && [ $i = 2 ]; then sleep 12; fi
  timeout $((D+110)) ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Bot$i $T $EXTRA > scratch/wl_$SCN.bot$i.log 2>&1 &
done
wait
grep -h '\[w\]' scratch/wl_$SCN.server.log
grep -hE 'SCRIPT ERROR|ERROR:|WARNING' -A2 scratch/wl_$SCN.*.log | grep -v '^--' | head -12
