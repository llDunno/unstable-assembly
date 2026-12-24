#!/bin/bash
# Wave 9 pictures of the arena and hiding modes (tests/pl2a_shots.gd), one Godot process at a time, 1920x1080 on the invisible desktop.
#   tools/pl2a_pictures.sh <outdir> [koth gungame brawl fortwars skystack prophunt hideseek]   (no names: all of them; prophunt and hideseek run twice, as hider and as seeker)
# Environment: PL_PORT port of the first run (default 34560), PL_LIMIT seconds a run may take (default 170).
# Every run has its own APPDATA folder under scratch/pl2a_appdata, so the player's real settings and saves are never touched.
cd "$(dirname "$0")/.." || exit 1
[ -n "$1" ] || { sed -n '2,7p' "$0"; exit 2; }
mkdir -p "$1" && OUT="$(cd "$1" && pwd)" || exit 1
shift
case "$OUT" in *" "*) echo "the output folder must not contain spaces: $OUT"; exit 2 ;; esac
PORT=${PL_PORT:-34560}; LIMIT=${PL_LIMIT:-170}
ROOT="$PWD"; mkdir -p "$OUT/logs" scratch/pl2a_appdata
OUTW="$(cygpath -m "$OUT")"
want=("$@"); [ ${#want[@]} -eq 0 ] && want=(koth gungame brawl fortwars skystack prophunt hideseek)
declare -A MAP=([koth]=arena [gungame]=arena [brawl]=arena [fortwars]=arena [skystack]=stackpads [prophunt]=town [hideseek]=town)
n=0
for m in "${want[@]}"; do
	roles=("")
	case "$m" in prophunt|hideseek) roles=(hider seeker) ;; esac
	for r in "${roles[@]}"; do
		name="$m${r:+_$r}"
		ad="$ROOT/scratch/pl2a_appdata/$name"; rm -rf "$ad"; mkdir -p "$ad"
		export APPDATA="$(cygpath -w "$ad")"
		export GD_LOG="$(cygpath -w "$OUT/logs/$name.log")"
		./gd shot "$LIMIT" --resolution 1920x1080 -- --no-vsync --no-save --seed=4242 --name=Player100 --port=$((PORT + n % 10)) --test=res://tests/pl2a_shots.gd \
			--host --map=${MAP[$m]} --mode=$m --out=$OUTW --pl-prefix=$name ${r:+--pl-role=$r} > "$OUT/logs/$name.out" 2>&1
		if grep -aq "\[pl2a\] PASS" "$OUT/logs/$name.log"; then echo "ok    $name ($(grep -ac '\[pl2a\] saved' "$OUT/logs/$name.log") pictures)"; else echo "FAIL  $name (see $OUT/logs/$name.log)"; fi
		n=$((n + 1))
	done
done
