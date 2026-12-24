"""One contact sheet of every map, before and after: python -I tools/light_pairs.py <picture folder> <sheet.jpg> <before tag> <after tag>
Per map three tiles: before (eye view), after (eye view), after (high view); two maps per row. Pictures come from game/tests/pl1l_light.gd."""
import csv, os, sys
from PIL import Image, ImageDraw

src, dst, before, after = sys.argv[1:5]
TW, TH = 192, 108


def P(tag, m, v):
    return os.path.join(src, tag, "%s_%s_%s.png" % (tag, m, v))


def tile(path, label):
    im = Image.open(path).convert("RGB").resize((TW, TH), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 6 + 6 * len(label), 11), fill=(0, 0, 0))
    d.text((3, 0), label, fill=(255, 200, 90))
    return im


maps = [r["map"] for r in csv.DictReader(open(os.path.join(src, after, after + "_light.csv"))) if r["view"] == "eye"]
rows = (len(maps) + 1) // 2
img = Image.new("RGB", (6 * (TW + 2), rows * (TH + 2)), (24, 24, 28))
for i, m in enumerate(maps):
    x0, y = (i % 2) * 3, i // 2
    for k, (tag, v, lab) in enumerate(((before, "eye", "before"), (after, "eye", "after"), (after, "high", "after high"))):
        img.paste(tile(P(tag, m, v), "%s %s" % (m, lab)), ((x0 + k) * (TW + 2), y * (TH + 2)))
img.save(dst, quality=62, optimize=True)
print(dst, img.size, os.path.getsize(dst) // 1024, "KB")
