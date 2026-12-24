#!/bin/bash
# Runs tests/rf_yard_old.gd on the small Yard save of beta 4 (commit 9e399ddb, made with tests/p2y_continue.gd --stage=first on that build) kept in tests/data/beta4_yard.
# usage: tests/rf_yard_old.sh <name of a scratch folder> [resolution]   (from game/ or anywhere in the worktree)
cd "$(dirname "$0")/../.."
tag=${1:-old}; res=${2:-1280x720}
export APPDATA="$PWD/scratch/ap/$tag"
D="$APPDATA/Godot/app_userdata/Unstable Assembly"
rm -rf "$APPDATA"; mkdir -p "$D"
cp -r game/tests/data/beta4_yard/. "$D/"
out="$(cygpath -m "$PWD/scratch/rf_$tag")"; mkdir -p "$out"
GD_LOG="$(cygpath -w "$PWD/scratch/old_$tag.log")" MSYS2_ARG_CONV_EXCL='*' ./gd shot 170 --resolution $res -- --no-vsync --beacon=false --play-port=35714 --test=res://tests/rf_yard_old.gd --out=$out >/dev/null 2>&1
grep -E "\[rfo\]|SCRIPT ERROR" "scratch/old_$tag.log" | grep -v " ok  \|picture"
