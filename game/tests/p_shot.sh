#!/bin/bash
# tests/p_shot.sh <map> <mode> <port>   screenshots into the work folder as shot_p_<scn>_*.png
cd "$(dirname "$0")/../.." || exit 2
M=$1; O=$2; P=$3; L=.pshot; mkdir -p $L
for i in 1 2 3; do
  (sleep $((8+i)); timeout 80 ./gd run -- --no-ui --no-save --connect=127.0.0.1:$P --name=Rival$i --test=res://tests/p_real_bot.gd > $L/bot$i.log 2>&1) &
done
./gd shot 95 -- --host --map=$M --mode=$O --no-save --port=$P --rule-scale=0.5 --scn=$O --test=res://tests/p_shot.gd
wait
grep -h "\[shot\]\|\[test\]\|SCRIPT ERROR" shot.log | head -20
