"""Contact sheet of pictures: python -I tools/characters/contact.py <out.png> <cols> <cell width> <x0> <x1> <y0> <y1> <label|-> file [file ...]
Crops every picture to the fractions x0..x1, y0..y1 of its size, scales to the cell width and lays them out in columns.
A label of the form "a=b" is not used; labels are the file names without the prefix when <label> is "name"."""
import sys
from PIL import Image, ImageDraw
out, cols, cw = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
x0, x1, y0, y1 = (float(v) for v in sys.argv[4:8])
label = sys.argv[8]
files = sys.argv[9:]
ims = []
for f in files:
    im = Image.open(f).convert("RGB")
    w, h = im.size
    im = im.crop((int(w * x0), int(h * y0), int(w * x1), int(h * y1)))
    ch = int(cw * im.size[1] / im.size[0])
    ims.append(im.resize((cw, ch)))
ch = max(i.size[1] for i in ims)
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (cols * cw, rows * ch), (30, 30, 30))
d = ImageDraw.Draw(sheet)
for i, im in enumerate(ims):
    sheet.paste(im, ((i % cols) * cw, (i // cols) * ch))
    if label == "name":
        d.text(((i % cols) * cw + 6, (i // cols) * ch + 4), files[i].split("/")[-1].replace(".png", ""), fill=(255, 255, 255))
sheet.save(out)
print(out, sheet.size)
