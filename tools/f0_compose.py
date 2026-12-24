"""Contact sheets: python -I f0_compose.py <deliver/f0> <case> <names...> -- rows of 12 consecutive 60 fps frames, before above after."""
import sys, os
from PIL import Image, ImageDraw
root, case, names = sys.argv[1], sys.argv[2], sys.argv[3:]
FR = int(os.environ.get("FRAMES", 12)); START = int(os.environ.get("START", 0)); STEP = int(os.environ.get("STEP", 1))
CROP = os.environ.get("CROP")  # x0,y0,x1,y1 fractions
W, H = 240, 135
rows = []
for n in names:
    for lab in ("before", "after"):
        rows.append((n, lab))
sheet = Image.new("RGB", (80 + FR * W, 20 + len(rows) * (H + 2)), (20, 20, 24))
d = ImageDraw.Draw(sheet)
for i in range(FR):
    d.text((80 + i * W + 4, 4), "f%d  %.0f ms" % (START + i * STEP, (START + i * STEP) * 1000 / 60), fill=(200, 200, 200))
for r, (n, lab) in enumerate(rows):
    y = 20 + r * (H + 2)
    d.text((4, y + 4), lab.upper(), fill=(255, 190, 90) if lab == "before" else (120, 230, 150))
    d.text((4, y + 18), n, fill=(210, 210, 210))
    for i in range(FR):
        p = os.path.join(root, lab, "%s_%s_%02d.png" % (case, n, START + i * STEP))
        if not os.path.exists(p): continue
        im = Image.open(p)
        if CROP:
            a = [float(v) for v in CROP.split(",")]
            im = im.crop((int(a[0] * im.width), int(a[1] * im.height), int(a[2] * im.width), int(a[3] * im.height)))
        sheet.paste(im.resize((W, H)), (80 + i * W, y))
out = os.environ.get("OUT", os.path.join(root, "..", "%s_sheet.png" % case))
sheet.save(out)
print(out, sheet.size)
