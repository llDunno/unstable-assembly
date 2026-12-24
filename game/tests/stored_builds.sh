#!/bin/bash
# Loads every stored build (game/tests/stored/, made by older versions) in the current game, spawns it, checks counts and content hash.
# Exit 0 = all load as before. Prints one FAIL line per problem. About 20 seconds, headless, own data folder, port 34021 (PORT=n to change).
#   game/tests/stored_builds.sh              the check
#   game/tests/stored_builds.sh --selftest   also proves the check fails loudly: on a copy with one damaged byte, one edited count and one missing file
cd "$(dirname "$0")/../.." || exit 1
export APPDATA="$(cygpath -w "$PWD/scratch/stored_appdata")"; rm -rf scratch/stored_appdata; mkdir -p scratch/stored_appdata
run() { ./gd run -- --host --map=flatgrass --seed=4242 --port=${PORT:-34021} --no-ui --no-save --test=res://tests/stored_check.gd "$@" 2>&1 | grep -a "\[stored\]\|SCRIPT ERROR\|^ERROR:" | grep -av "leaked\|cleanup"; return ${PIPESTATUS[0]}; }
run; rc=$?
if [ "$1" = "--selftest" ]; then
	bad="game/tests/stored_bad"; rm -rf "$bad"; cp -r game/tests/stored "$bad"
	printf '\x00' | dd of="$bad/blueprints/zoo_lift.byb" bs=1 seek=40 conv=notrunc 2>/dev/null          # damaged byte
	sed -i '0,/"props": 5/s//"props": 6/' "$bad/manifest.json"                                         # a count that no longer matches
	rm "$bad/outfits/man.outfit"                                                                         # a missing file
	echo "--- self-test: the copy with three faults must fail"
	run --stored-dir=res://tests/stored_bad/ > scratch/stored_selftest.txt; src=$?
	cat scratch/stored_selftest.txt | grep -a "FAIL" | head -8; rm -rf "$bad"
	[ $src -ne 0 ] && echo "self-test ok: the check fails loudly (exit $src)" || { echo "SELF-TEST FAILED: damaged copy passed"; rc=1; }
fi
exit $rc
