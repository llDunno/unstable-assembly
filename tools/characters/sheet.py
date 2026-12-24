"""Contact sheet of picture sequences, one row per clip:
    python -I tools/characters/sheet.py <prefix> <clip,clip,...> <out.png> [cell width] [crop x0 x1]
Takes shot_<prefix>_<clip>_NN.png, crops the middle of every frame and lays one clip per row."""
import sys, glob
from PIL import Image
prefix, clips, out = sys.argv[1:4]
cw = int(sys.argv[4]) if len(sys.argv) > 4 else 120
x0 = float(sys.argv[5]) if len(sys.argv) > 5 else 0.30
x1 = float(sys.argv[6]) if len(sys.argv) > 6 else 0.70
ch = int(cw * (1600 * 0.0 + 0.96 * 900) / ((x1 - x0) * 1600))
rows = []
for clip in clips.split(","):
    files = sorted(glob.glob("%s_%s_[0-9][0-9].png" % (prefix, clip)))
    row = []
    for f in files:
        im = Image.open(f).convert("RGB")
        w, h = im.size
        row.append(im.crop((int(w * x0), int(h * 0.02), int(w * x1), int(h * 0.98))).resize((cw, ch)))
    rows.append(row)
cols = max(len(r) for r in rows)
sheet = Image.new("RGB", (cols * cw, len(rows) * ch), (40, 40, 40))
for j, row in enumerate(rows):
    for i, im in enumerate(row):
        sheet.paste(im, (i * cw, j * ch))
sheet.save(out)
print(len(rows), "rows,", cols, "columns ->", out)
