#!/bin/bash
# Runs the suites that must stay green (m_, x0_, x2_, x3_, x4_) one after the other, with their network ports moved into 32200-32249 so that
# they never meet another work folder's servers. Usage: bash game/tests/j1_suites.sh [names...]   (no names: all)
# Each line of the summary is PASS or FAIL; logs are in scratch/j1_suites/. Exit 0 when all passed.
cd "$(dirname "$0")/../.." || exit 2
OUT=scratch/j1_suites
mkdir -p "$OUT"
find "$OUT" -name '*.log' -delete
BASE=${J1_BASE_PORT:-32200}

# remapped NAME SCRIPT [args]: copy the shell script with its 26xxx/27xxx ports shifted so that its lowest one becomes $BASE.
remapped() {
  local name=$1 script=$2; shift 2
  local copy="game/tests/zz_j1_$(basename "$script")"
  python - "$script" "$copy" "$BASE" <<'PY'
import re, sys
src, dst, base = sys.argv[1], sys.argv[2], int(sys.argv[3])
text = open(src, encoding="utf-8").read()
ports = sorted({int(m) for m in re.findall(r"\b(2[67]\d{3})\b", text)})
if ports:
    shift = base - ports[0]
    text = re.sub(r"\b(2[67]\d{3})\b", lambda m: str(int(m.group(1)) + shift), text)
open(dst, "w", encoding="utf-8", newline="\n").write(text)
PY
  timeout 900 bash "$copy" "$@" > "$OUT/$name.log" 2>&1
  local rc=$?
  rm -f "$copy"
  return $rc
}

unit() { # name script
  timeout 300 ./gd run -- --no-ui --no-save --wardrobe-dir=user://j1_$1 --test=res://tests/$1.gd > "$OUT/$1.log" 2>&1
  local rc=$?
  grep -qE "SCRIPT ERROR" "$OUT/$1.log" && rc=1
  return $rc
}

RC=0
want() { [ $# -eq 0 ] && return 0; local n=$1; shift; [ -z "$WANT" ] || [[ " $WANT " == *" $n "* ]]; }
WANT="$*"
report() { # name rc
  if [ "$2" = 0 ] && ! grep -aqE "SCRIPT ERROR|\] FAIL" "$OUT/$1.log"; then echo "PASS $1"; else echo "FAIL $1 (scratch/j1_suites/$1.log)"; RC=1; fi
}

want m_all     && { remapped m_all game/tests/m_all.sh; report m_all $?; }
want x0_load   && { unit x0_load; report x0_load $?; }
want x0_e2e    && { remapped x0_e2e game/tests/x0_e2e.sh; report x0_e2e $?; }
want x0_bw     && { remapped x0_bw game/tests/x0_bw.sh; report x0_bw $?; }
want x2_outfit && { unit x2_outfit; report x2_outfit $?; }
for m in open off teams; do want x2_net_$m && { remapped x2_net_$m game/tests/x2_net.sh $m; report x2_net_$m $?; }; done
want x3_codec  && { unit x3_codec; report x3_codec $?; }
want x3_store  && { unit x3_store; report x3_store $?; }
want x3_net    && { remapped x3_net game/tests/x3_net.sh; report x3_net $?; }
want x3_fuzz   && { remapped x3_fuzz game/tests/x3_fuzz.sh; report x3_fuzz $?; }
want x4_units  && { bash game/tests/x4_units.sh > "$OUT/x4_units.log" 2>&1; report x4_units $?; }
want x4_orphan && { remapped x4_orphan game/tests/x4_orphan.sh; report x4_orphan $?; }
want x4_policy && { remapped x4_policy game/tests/x4_policy.sh; report x4_policy $?; }
want j1_bake   && { unit j1_bake; report j1_bake $?; }
want j1_items  && { unit j1_items; report j1_items $?; }
want j1_fixes  && { unit j1_fixes; report j1_fixes $?; }
echo "j1_suites exit $RC"
exit $RC
