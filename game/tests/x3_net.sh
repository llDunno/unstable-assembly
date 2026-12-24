#!/bin/bash
# X3: item sharing on a dedicated server with real clients. Run from the work folder: bash game/tests/x3_net.sh
#   s1 (27921) open + admin: sign, share, late join, shelf, pin, report, block by id and by shape, export, hostile messages, flood kick
#   s2 (27922) open, no admin, item limit 100: auto-hide after three reports, limit, decompression bomb, wrong id
#   s5 (27925) shelf with a trusted maker: policy refusals are no strikes   s6 (27926) a full outfit of ten at join
#   s3 (27923) same lists as s1 after a restart, policy "shelf"   s4 (27924) policy "settled"
cd "$(dirname "$0")/../.."
mkdir -p scratch; W=$(cygpath -m "$PWD")/scratch
rm -rf $W/x3_s1 $W/x3_s2 $W/x3_s4 $W/x3_s5 $W/x3_s6
mkdir -p $W/x3_s5
printf '{"format":"blockyard-looks-lists","v":1,"trusted_makers":{"%s":{"tag":"ABCD","name":"Ada"}}}' $(printf 'ab%.0s' $(seq 1 32)) > $W/x3_s5/lists.json
RUN="./gd run -- --no-ui --no-save"
srv() { # name port expect extra...
  local n=$1 p=$2 e=$3; shift 3
  timeout 100 ./gd run -- --server --port=$p --no-save --beacon=false --srole=$n --expect=$e --share-dir=$W/x3_${DIRNAME:-$n} "$@" --test=res://tests/x3_net_server.gd > scratch/x3_$n.srv.log 2>&1 &
  for i in $(seq 1 60); do grep -q "listening" scratch/x3_$n.srv.log 2>/dev/null && break; sleep 0.5; done
}
cli() { # logname role name port
  timeout 90 ./gd run -- --no-ui --no-save --identity=$2 --name=$3 --role=$2 --connect=127.0.0.1:$4 --test=res://tests/x3_net_client.gd > scratch/x3_$1.log 2>&1 &
}
srv s1 27921 3 --admin_password=secret --custom_looks=open; S1=$!
srv s2 27922 4 --custom_looks=open --looks_item_tris=100; S2=$!
srv s5 27925 1 --custom_looks=shelf; S5=$!
srv s6 27926 1 --custom_looks=open; S6=$!
cli ada ada Ada 27921; P1=$!
cli ben ben Ben 27921; P2=$!
cli boss boss Boss 27921; P3=$!
cli a2 a2 Aaa 27922; P4=$!
cli b2 b2 Bbb 27922; P5=$!
cli c2 c2 Ccc 27922; P6=$!
cli d2 d2 Ddd 27922; P10=$!
cli eve eve Eve 27925; P11=$!
cli ten ten Ten 27926; P12=$!
RC=0
for p in $P1 $P2 $P3 $P4 $P5 $P6 $P10 $P11 $P12; do wait $p || RC=1; done
wait $S1 || RC=1; wait $S2 || RC=1; wait $S5 || RC=1; wait $S6 || RC=1
DIRNAME=s1 srv s3 27923 2 --custom_looks=shelf; S3=$!
srv s4 27924 1 --custom_looks=settled --custom_looks_settle=0.1; S4=$!
cli ben3 ben3 Ben3 27923; P7=$!
cli dan dan Dan 27924; P8=$!
# s3 needs a second player so the expect count is met
cli ada3 ada3 Ben4 27923; P9=$!
for p in $P7 $P8 $P9; do wait $p || RC=1; done
wait $S3 || RC=1; wait $S4 || RC=1
grep -ah "FAIL\|PASS" scratch/x3_*.log | sort | uniq -c | sort -rn | head -60
if grep -aE "SCRIPT ERROR|^ERROR:" scratch/x3_*.log | grep -avE "BUG: Unreferenced|leaked at exit|Pages in use|max channels" | head -5 | grep -q .; then echo "log errors"; grep -aE "SCRIPT ERROR|^ERROR:" scratch/x3_*.log | head; RC=1; fi
exit $RC
