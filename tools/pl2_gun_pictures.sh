#!/bin/bash
# Pictures of the sight of shooting (polish wave 4, team gun): tools/pl2_gun_pictures.sh <tag> [port]
# One Godot process at a time on the invisible desktop, 1280x720, a scratch APPDATA. Frames go to scratch/pl2gun/<tag>*/ ;
# contact sheets (python, PIL) to scratch/pl2gun/<tag>_*.png : rows of the shot sequence, the crosshair states, the hurt wedges.
cd "$(dirname "$0")/.."
TAG=${1:-after}; PORT=${2:-34441}
export APPDATA="$(cygpath -w "$PWD/scratch/appdata_gun")"; mkdir -p scratch/appdata_gun
run() { ./gd shot "$1" --resolution 1280x720 -- --host --map=${MAP:-flatgrass} --mode=sandbox --port=$PORT --no-save --no-vsync --test=res://tests/pl2_gun_shots.gd "${@:2}"; }
run 100 --scene=row --weapons=blaster,shotgun,rifle,launcher,knife --tag=$TAG
run 60 --scene=row --kill=1 --weapons=blaster --tag=${TAG}_kill
run 60 --scene=cross --tag=${TAG}_cross_day
run 60 --scene=cross --black=1 --tag=${TAG}_cross_black
run 60 --scene=hurt --tag=$TAG
python tools/pl2_gun_sheet.py scratch/pl2gun/${TAG}_row.png scratch/pl2gun/$TAG blaster,shotgun,rifle,launcher,knife
python tools/pl2_gun_sheet.py scratch/pl2gun/${TAG}_kill_row.png scratch/pl2gun/${TAG}_kill blaster
python tools/pl2_gun_cross.py scratch/pl2gun/${TAG}_cross.png scratch/pl2gun/${TAG}_cross_day scratch/pl2gun/${TAG}_cross_black
