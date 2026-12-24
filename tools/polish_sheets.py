"""Contact sheets of the before-pictures: python -I tools/polish_sheets.py <picture folder> [<sheet folder>]
One row per mode (its moments in a fixed order), one sheet for the first-launch screens, one for the Yard. Small JPGs, meant to be
committed under docs/polish/before/; the full 1920x1080 PNGs stay in the picture folder."""
import os, sys, glob
from PIL import Image, ImageDraw

src = sys.argv[1]
dst = sys.argv[2] if len(sys.argv) > 2 else os.path.join(src, "sheets")
os.makedirs(dst, exist_ok=True)
TW, TH = 320, 180
MOMENTS = ["countdown", "build_start", "build", "start", "start2", "announce", "play", "end", "end_later"]
UI = ["main_menu", "join", "host", "lessons", "settings", "loading", "yard_first_hints", "spawn_menu", "pause", "scoreboard", "hud_toast_announce"]
ZOO = ["notes_counter", "notes_blinker", "notes_traffic_light", "overview"]
YARD = ["spawn", "door", "catapult", "car", "range", "overview"]


def tile(path, label):
    im = Image.open(path).convert("RGB").resize((TW, TH), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 8 + 6 * len(label), 13), fill=(0, 0, 0))
    d.text((4, 1), label, fill=(255, 200, 90))
    return im


def sheet(rows, cols, name, per=6):
    """rows: list of (row label, {column: picture path}); several sheets of `per` rows each."""
    made = []
    for k in range(0, len(rows), per):
        chunk = rows[k:k + per]
        used = [c for c in cols if any(c in r[1] for r in chunk)]
        if not used:
            continue
        img = Image.new("RGB", (len(used) * (TW + 2), len(chunk) * (TH + 2)), (24, 24, 28))
        for y, (lab, pics) in enumerate(chunk):
            for x, c in enumerate(used):
                if c in pics:
                    img.paste(tile(pics[c], "%s %s" % (lab, c)), (x * (TW + 2), y * (TH + 2)))
        out = os.path.join(dst, "%s_%d.jpg" % (name, k // per + 1))
        img.save(out, quality=62, optimize=True)
        made.append(out)
        print(out, img.size, os.path.getsize(out) // 1024, "KB")
    return made


pngs = {os.path.basename(p)[:-4]: p for p in glob.glob(os.path.join(src, "*.png"))}
modes = {}
for n, p in pngs.items():
    for m in MOMENTS:
        if n.endswith("_" + m):
            modes.setdefault(n[:-len(m) - 1], {})[m] = p
            break
rows = [(m, v) for m, v in sorted(modes.items()) if m not in ("ui", "yard", "zoo")]
sheet(rows, MOMENTS, "modes")


def grid(items, name, cols=4):
    """items: list of (label, path), wrapped into rows of `cols` tiles."""
    if not items:
        return
    n = (len(items) + cols - 1) // cols
    img = Image.new("RGB", (cols * (TW + 2), n * (TH + 2)), (24, 24, 28))
    for i, (lab, p) in enumerate(items):
        img.paste(tile(p, lab), ((i % cols) * (TW + 2), (i // cols) * (TH + 2)))
    out = os.path.join(dst, name + ".jpg")
    img.save(out, quality=62, optimize=True)
    print(out, img.size, os.path.getsize(out) // 1024, "KB")


grid([(c, pngs["ui_" + c]) for c in UI if "ui_" + c in pngs], "ui")
grid([(n[3:], pngs[n]) for n in sorted(pngs) if n.startswith("ui_settings_")], "settings")
grid([(c, pngs["yard_" + c]) for c in YARD if "yard_" + c in pngs], "yard", cols=3)
grid([(c, pngs["zoo_" + c]) for c in ZOO if "zoo_" + c in pngs], "zoo", cols=2)
