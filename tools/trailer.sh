#!/bin/bash
# Films trailer shots with Godot's Movie Maker on the invisible desktop (no window ever reaches a monitor).
#   tools/trailer.sh <ID>        one shot  -> trailer_out/raw/<ID>.mp4   (1920x1080, 60 fps, with the game's sound)
#   tools/trailer.sh all         every shot in game/trailer/shots.json, one after the other
#   tools/trailer.sh list        the shot ids
#   TRAILER_PREVIEW=0,1,2 tools/trailer.sh <ID>   no movie: PNG stills of those shot times in trailer_out/preview/ (a fast look at the camera)
# Environment: TRAILER_LIMIT (seconds before a shot is given up, default 900), TRAILER_KEEP_AVI=1 keeps the raw AVI.
cd "$(dirname "$0")/.." || exit 1
ROOT="$PWD"; [[ "$ROOT" == */.tools/work/* ]] && MAIN="${ROOT%%/.tools/work/*}" || MAIN="$ROOT"
BIN="$MAIN/.tools/godot/Godot_v4.8-stable_win64.exe"
FF=$(ls "$MAIN"/.tools/ffmpeg/win64/*/bin/ffmpeg.exe | head -1)
OUT="$ROOT/trailer_out"; RAW="$OUT/raw"; LOGS="$OUT/logs"; mkdir -p "$RAW" "$LOGS" "$OUT/preview"
W="$(cygpath -w "$ROOT")"
JSON=game/trailer/shots.json

ids() { grep -o '"id": *"[A-Z0-9]*"' $JSON | sed 's/.*"\([A-Z0-9]*\)"$/\1/'; }
field() { # id key -> value of that key in the shot's line of shots.json
  grep "\"id\": *\"$1\"" $JSON | grep -o "\"$2\": *\(\"[^\"]*\"\|[^,}]*\)" | head -1 | sed 's/^[^:]*: *//; s/^"//; s/"$//'; }
num() { grep -o "\"$2\": *[0-9.]*" "$1" | head -1 | sed 's/.*: *//'; }

# The movie size comes from the project settings, which the game reads from user://ovr.cfg (the clip renderer does the same); the
# instance deletes the file when it starts. One start at a time holds a lock shared by all work copies, released once the file is gone.
start_instance() { # id map mode port avi status log extra
  local id=$1 map=$2 mode=$3 port=$4 avi=$5 st=$6 log=$7 extra=$8
  local ud="$APPDATA/Godot/app_userdata/Unstable Assembly" lock="$MAIN/.tools/trailer_ovr.lock" n=0
  mkdir -p "$ud"
  until mkdir "$lock" 2>/dev/null; do
    n=$((n+1)); [ $n -gt 60 ] && { rm -rf "$lock"; n=0; }; sleep 2
  done
  printf '[display]\nwindow/size/viewport_width=1920\nwindow/size/viewport_height=1080\nwindow/size/borderless=true\nwindow/size/no_focus=true\n[editor]\nmovie_writer/mjpeg_quality=0.95\n' > "$ud/ovr.cfg"
  local movie="--write-movie \"$(cygpath -w "$avi")\""
  if [ -n "$TRAILER_PREVIEW" ]; then movie=""; extra="$extra --preview=$TRAILER_PREVIEW"; fi
  powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$MAIN/tools/run_hidden.ps1")" -Exe "$(cygpath -w "$BIN")" \
    -Arguments "--path game --audio-driver Dummy --log-file \"$(cygpath -w "$log")\" $movie --fixed-fps 60 --disable-vsync $TRAILER_ENGINE -- --host --map=$map --mode=$mode --port=$port --no-ui --no-save --test=res://trailer/trailer_rig.gd --shot=$id --status=\"$(cygpath -w "$st")\" $extra" \
    -TimeoutSec "${TRAILER_LIMIT:-900}" -WorkDir "$W" > "$LOGS/$id.run.txt" 2>&1 &
  local pid=$! k=0
  while [ -f "$ud/ovr.cfg" ] && [ $k -lt 120 ] && kill -0 $pid 2>/dev/null; do sleep 1; k=$((k+1)); done
  rm -f "$ud/ovr.cfg"; rmdir "$lock" 2>/dev/null
  wait $pid
}

encode() { # id wall_seconds
  local id=$1 avi="$RAW/$1.avi" st="$LOGS/$1.status.json" skip frames fps=60
  skip=$(num "$st" start_frame); frames=$(num "$st" frames)
  local codec=(-c:v h264_nvenc -preset p7 -rc vbr -cq 14 -b:v 0 -pix_fmt yuv420p)
  "$FF" -hide_banner -loglevel error -y -i "$avi" -vf "trim=start_frame=$skip:end_frame=$((skip+frames)),setpts=PTS-STARTPTS" -r $fps \
    -af "atrim=start=$(awk "BEGIN{print $skip/$fps}"):end=$(awk "BEGIN{print ($skip+$frames)/$fps}"),asetpts=PTS-STARTPTS" \
    "${codec[@]}" -c:a aac -b:a 256k -ac 2 -movflags +faststart "$RAW/$id.mp4" || { echo "$id: encode failed, AVI kept"; return 1; }
  [ -z "$TRAILER_KEEP_AVI" ] && rm -f "$avi"
  local secs; secs=$(awk "BEGIN{print $frames/$fps}")
  echo "$id: ok  film ${secs}s  wall $2s  = $(awk "BEGIN{printf \"%.1f\", $2/$secs}") s per film second  ->  $RAW/$id.mp4"
}

shoot() {
  local id=$1 map mode slot port avi st log t0 extra
  map=$(field "$id" map); mode=$(field "$id" mode); slot=$(field "$id" slot)
  [ -z "$map" ] && { echo "unknown shot $id"; return 2; }
  port=${TRAILER_PORT:-$((33900 + ${slot:-0}))}
  avi="$RAW/$id.avi"; st="$LOGS/$id.status.json"; log="$LOGS/$id.log"
  rm -f "$avi" "$st" "$RAW/$id.mp4"
  extra="$(field "$id" args) $TRAILER_EXTRA"
  t0=$(date +%s)
  start_instance "$id" "$map" "$mode" "$port" "$avi" "$st" "$log" "$extra"
  local wall=$(( $(date +%s) - t0 ))
  if [ -n "$TRAILER_PREVIEW" ]; then
    grep -q '"state":"done"' "$st" 2>/dev/null && echo "$id: stills in $OUT/preview (wall ${wall}s)" || echo "$id: FAILED (see $log)"; return; fi
  grep -q '"state":"done"' "$st" 2>/dev/null || { echo "$id: FAILED (see $log)"; return 1; }
  encode "$id" "$wall"
}

case "$1" in
  list) ids ;;
  all) for i in $(ids); do
         [ -f "game/trailer/takes/$(field "$i" file).gd" ] && shoot "$i" || echo "$i: no shot script yet (game/trailer/takes/$(field "$i" file).gd), skipped"
       done ;;
  "") echo "usage: tools/trailer.sh <ID>|all|list"; exit 2 ;;
  *) shoot "$1" ;;
esac
