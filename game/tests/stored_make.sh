#!/bin/bash
# Makes tests/stored/ again with today's game (only on purpose, see stored_make.gd). Isolated data folder; port 34021 unless PORT is set.
cd "$(dirname "$0")/../.." || exit 1
rm -rf scratch/stored_appdata; mkdir -p scratch/stored_appdata
export APPDATA="$(cygpath -w "$PWD/scratch/stored_appdata")"
./gd run -- --host --map=flatgrass --seed=4242 --port=${PORT:-34021} --no-ui --no-save --test=res://tests/stored_make.gd --commit="$(git rev-parse --short HEAD)" 2>&1 | grep -a "\[stored\]\|SCRIPT ERROR\|^ERROR\|   at:"
