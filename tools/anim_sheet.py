"""Contact sheet of animation frames: python -I tools/anim_sheet.py <out.png> <columns> <tile width> <label>=<png> ...
Crops every picture to the middle (the avatar), puts the label in the corner. Used for the wave 7 sequences (deliver/anim/)."""
import sys
from PIL import Image, ImageDraw

import os
out, cols, tw = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
CROP = float(os.environ.get("CROP", "1.0"))        # fraction of the picture's short side kept around the middle (far views: 0.4)
CY = float(os.environ.get("CY", "0.5"))            # where the crop is centred vertically (fraction of the height)
items = [a.split("=", 1) for a in sys.argv[4:]]
tiles = []
for lab, path in items:
    im = Image.open(path).convert("RGB")
    w, h = im.size
    c = int(min(w, h) * CROP)   # square crop around the middle
    cy = int(h * CY)
    im = im.crop(((w - c) // 2, cy - c // 2, (w + c) // 2, cy + c // 2)).resize((tw, tw), Image.LANCZOS)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, 7 + 6 * len(lab), 13), fill=(0, 0, 0))
    d.text((4, 1), lab, fill=(255, 200, 90))
    tiles.append(im)
rows = (len(tiles) + cols - 1) // cols
sheet = Image.new("RGB", (cols * (tw + 2), rows * (tw + 2)), (24, 24, 28))
for i, t in enumerate(tiles):
    sheet.paste(t, ((i % cols) * (tw + 2), (i // cols) * (tw + 2)))
sheet.save(out)
