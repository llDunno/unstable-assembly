#!/bin/bash
# Wave 0 before-pictures: 1920x1080 on the invisible desktop, same seed, same camera and same clock every run, so that the
# after-pictures of wave 10 compare one to one. Needs the import done (./gd import). About 10 minutes for everything.
#   tools/polish_pictures.sh <outdir> [mode ...]
# With no mode: every mode of Registry.MODES (play, round start, countdown, round end), the first-launch screens ("ui": main menu, join,
# host, settings pages, loading, the Yard with the first-run hints, spawn menu, pause, scoreboard), six views of the Yard ("yard") and
# the Machine Zoo with AI notes pinned on machines ("zoo").
# Words after <outdir> pick some: mode ids (brawl barricade ...), "modes" (all modes), "ui", "yard", "zoo".
# Environment: PL_JOBS parallel Godot processes (default 3, at most 6), PL_PORT first port (default 34020, the job i uses PL_PORT+i),
#              PL_LIMIT seconds a job may take (default 170), PL_SHEETS=0 skips the contact sheets.
# Every job runs with its own APPDATA folder under scratch/pl_appdata, so the player's real settings, saves and blueprints are never
# read or written and every run starts as a first launch. Pictures: <outdir>/<mode>_<moment>.png; log of each job: <outdir>/logs/.
cd "$(dirname "$0")/.." || exit 1
[ -n "$1" ] || { sed -n '2,12p' "$0"; exit 2; }
mkdir -p "$1" && OUT="$(cd "$1" && pwd)" || exit 1
shift
case "$OUT" in *" "*) echo "the output folder must not contain spaces: $OUT"; exit 2 ;; esac
JOBS=${PL_JOBS:-3}; [ "$JOBS" -gt 6 ] && JOBS=6
PORT=${PL_PORT:-34020}; LIMIT=${PL_LIMIT:-170}
ROOT="$PWD"; mkdir -p "$OUT/logs" scratch/pl_appdata
OUTW="$(cygpath -m "$OUT")"

export APPDATA="$(cygpath -w "$ROOT/scratch/pl_appdata/_list")"; mkdir -p "$ROOT/scratch/pl_appdata/_list"
# which map each mode is pictured on comes from the test script (one list, with the modes of Registry.MODES)
plan=$(./gd run -- --no-ui --no-save --test=res://tests/pl0_shots.gd --pl-list 2>&1 | grep -a '^\[pl0\] plan ' | sed 's/^\[pl0\] plan //')
[ -n "$plan" ] || { echo "could not read the mode list (is the import done? ./gd import)"; exit 1; }
want=("$@")
if [ ${#want[@]} -eq 0 ]; then want=(modes ui yard zoo); fi
jobs_list=()   # "kind name map"
for w in "${want[@]}"; do
	case "$w" in
		ui) jobs_list+=("ui ui yard") ;;
		yard) jobs_list+=("yard yard yard") ;;
		zoo) jobs_list+=("zoo zoo machine_zoo") ;;
		modes) while read -r m map; do jobs_list+=("mode $m $map"); done <<< "$plan" ;;
		*) line=$(echo "$plan" | grep -E "^$w ") || { echo "unknown mode: $w"; exit 2; }
		   set -- $line; jobs_list+=("mode $1 $2") ;;
	esac
done

run_job() { # index kind name map
	local i=$1 kind=$2 name=$3 map=$4 port=$((PORT + $1 % 20))
	local ad="$ROOT/scratch/pl_appdata/$name"; rm -rf "$ad"; mkdir -p "$ad"
	export APPDATA="$(cygpath -w "$ad")"
	export GD_LOG="$(cygpath -w "$OUT/logs/$name.log")"
	local extra="--pl-kind=$kind --pl-prefix=$name --out=$OUTW --port=$port"
	[ "$kind" = mode ] && extra="$extra --host --map=$map --mode=$name"
	[ "$kind" = yard ] && extra="$extra --host --map=yard --mode=sandbox"
	[ "$kind" = zoo ] && extra="$extra --host --map=machine_zoo --mode=sandbox"
	./gd shot "$LIMIT" --resolution 1920x1080 -- --no-vsync --no-save --seed=4242 --name=Player100 --test=res://tests/pl0_shots.gd $extra > "$OUT/logs/$name.out" 2>&1
	local rc=$?
	if grep -aq "\[pl0\] PASS" "$OUT/logs/$name.log"; then echo "ok    $name ($(grep -ac '\[pl0\] saved' "$OUT/logs/$name.log") pictures)"
	else echo "FAIL  $name (exit $rc, see $OUT/logs/$name.log)"; echo "$name" >> "$OUT/logs/failed.txt"; fi
}

rm -f "$OUT/logs/failed.txt"
n=0
for j in "${jobs_list[@]}"; do
	set -- $j
	while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do sleep 1; done
	run_job $n "$1" "$2" "$3" &
	n=$((n + 1)); sleep 2
done
wait
pics=$(ls "$OUT"/*.png 2>/dev/null | wc -l)
echo "$pics pictures in $OUT"
if [ -s "$OUT/logs/failed.txt" ]; then echo "failed: $(tr '\n' ' ' < "$OUT/logs/failed.txt")"; rc=1; else rc=0; fi
if [ "${PL_SHEETS:-1}" != 0 ] && [ "$pics" -gt 0 ]; then python -I tools/polish_sheets.py "$OUT" || rc=1; fi
exit $rc
