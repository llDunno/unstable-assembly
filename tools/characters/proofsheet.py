"""One picture with a frame of every state: python -I tools/characters/proofsheet.py <prefix> <out.png> <frame no> clip,clip,..."""
import sys
from PIL import Image, ImageDraw
prefix, out, k, clips = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4].split(",")
cols = 4
cw, ch = 420, 300
rows = (len(clips) + cols - 1) // cols
sheet = Image.new("RGB", (cols * cw, rows * ch), (30, 30, 30))
d = ImageDraw.Draw(sheet)
for i, c in enumerate(clips):
    im = Image.open("%s_%s_%02d.png" % (prefix, c, k)).convert("RGB")
    w, h = im.size
    im = im.crop((int(w * 0.22), int(h * 0.12), int(w * 0.78), int(h * 0.96))).resize((cw, ch))
    sheet.paste(im, ((i % cols) * cw, (i // cols) * ch))
    d.text(((i % cols) * cw + 8, (i // cols) * ch + 6), c, fill=(255, 255, 255))
sheet.save(out)
