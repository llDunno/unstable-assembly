"""Contact sheet for the motion pictures of c3_shot.gd (one row per <scene>/<camera>, one column per frame):
    python -I tools/characters/c3_sheet.py <out.png> <cell width> <x0> <x1> <prefix_scene_cam> [<prefix_scene_cam> ...]
e.g.  python -I tools/characters/c3_sheet.py deliver/jog.png 150 0.33 0.67 shot_c3_jog_side shot_c3_jog_front
A row label is written in the top left corner of the first cell."""
import sys, glob
from PIL import Image, ImageDraw
out, cw, x0, x1 = sys.argv[1], int(sys.argv[2]), float(sys.argv[3]), float(sys.argv[4])
rows = []
for pat in sys.argv[5:]:
    files = sorted(glob.glob(pat + "_[0-9][0-9].png"))
    row = []
    for f in files:
        im = Image.open(f).convert("RGB")
        w, h = im.size
        ch = int(cw * (0.96 * h) / ((x1 - x0) * w))
        row.append(im.crop((int(w * x0), int(h * 0.02), int(w * x1), int(h * 0.98))).resize((cw, ch)))
    rows.append((pat, row))
cols = max(len(r) for _, r in rows)
ch = max((r[0].size[1] for _, r in rows if r), default=10)
sheet = Image.new("RGB", (cols * cw, len(rows) * ch), (40, 40, 40))
d = ImageDraw.Draw(sheet)
for j, (pat, row) in enumerate(rows):
    for i, im in enumerate(row):
        sheet.paste(im, (i * cw, j * ch))
    d.text((4, j * ch + 4), pat.replace("shot_c3_", ""), fill=(255, 255, 255))
sheet.save(out)
print(len(rows), "rows,", cols, "columns ->", out)
