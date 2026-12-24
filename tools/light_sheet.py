"""Contact sheet and table of the wave 6 light measurement.
    python -I tools/light_sheet.py <picture folder> <sheet.jpg> <tag> [<tag> ...]
Pictures are <tag>_<map>_<eye|high>.png made by game/tests/pl1l_light.gd (several tags = before and after side by side, one row per map).
Also prints a markdown table of <tag>_light.csv (eye view). The sheet is a small JPG meant to be committed; the PNGs stay in deliver/."""
import os, sys, csv
from PIL import Image, ImageDraw

src, dst, tags = sys.argv[1], sys.argv[2], sys.argv[3:]
TW, TH = 256, 144


def csv_of(tag):
    a = os.path.join(src, tag, tag + "_light.csv")
    return a if os.path.exists(a) else os.path.join(src, tag + "_light.csv")


def maps_of(tag):
    return [r["map"] for r in csv.DictReader(open(csv_of(tag))) if r["view"] == "eye"]


def P(tag, m, v):
    """<src>/<tag>/<tag>_<map>_<view>.png, or straight in <src>"""
    a = os.path.join(src, tag, "%s_%s_%s.png" % (tag, m, v))
    return a if os.path.exists(a) else P(tag, m, v)


def tile(path, label):
    if not os.path.exists(path):
        return Image.new("RGB", (TW, TH), (40, 0, 0))
    im = Image.open(path).convert("RGB").resize((TW, TH), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 7 + 6 * len(label), 12), fill=(0, 0, 0))
    d.text((3, 0), label, fill=(255, 200, 90))
    return im


maps = maps_of(tags[0])
cols = 2 * len(tags)
per_sheet = int(os.environ.get("PER", "0")) or len(maps)
rows_per_col = (len(maps) + 1) // 2
# one tag: two map columns side by side (eye + high each); several tags: one map per row
if len(tags) == 1:
    half = rows_per_col
    img = Image.new("RGB", (4 * (TW + 2), half * (TH + 2)), (24, 24, 28))
    for i, m in enumerate(maps):
        cx, ry = (i // half) * 2, i % half
        for k, v in enumerate(("eye", "high")):
            img.paste(tile(P(tags[0], m, v), "%s %s" % (m, v)), ((cx + k) * (TW + 2), ry * (TH + 2)))
else:
    per = int(os.environ.get("PER", "10"))
    chunks = [maps[i:i + per] for i in range(0, len(maps), per)]
    base, ext = os.path.splitext(dst)
    for n, chunk in enumerate(chunks):
        img = Image.new("RGB", (cols * (TW + 2), len(chunk) * (TH + 2)), (24, 24, 28))
        for r, m in enumerate(chunk):
            for t, tag in enumerate(tags):
                for k, v in enumerate(("eye", "high")):
                    img.paste(tile(P(tag, m, v), "%s %s %s" % (tag, m, v)), ((t * 2 + k) * (TW + 2), r * (TH + 2)))
        out = "%s_%d%s" % (base, n + 1, ext) if len(chunks) > 1 else dst
        img.save(out, quality=70, optimize=True)
        print(out, img.size, os.path.getsize(out) // 1024, "KB")
    sys.exit(0)
img.save(dst, quality=70, optimize=True)
print(dst, img.size, os.path.getsize(dst) // 1024, "KB")
