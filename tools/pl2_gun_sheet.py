#!/usr/bin/env python3
"""Contact sheet of the gun pictures (tests/pl2_gun_shots.gd): a row per weapon, one crop of the middle of the view per moment.
usage: pl2_gun_sheet.py <out.png> <dir> <weapon>[,<weapon>...] [--prefix row] [--crop 340x250] [--dy 0]
Moments (frame numbers) are 0 = before, 1..5 = 0.03 0.08 0.15 0.25 0.45 s after the press."""
import sys, os
from PIL import Image, ImageDraw, ImageFont
def main():
    out, d, weapons = sys.argv[1], sys.argv[2], sys.argv[3].split(',')
    prefix = 'row'; crop = (340, 250); dy = 0
    a = sys.argv[4:]
    while a:
        k = a.pop(0)
        if k == '--prefix': prefix = a.pop(0)
        elif k == '--crop': crop = tuple(int(v) for v in a.pop(0).split('x'))
        elif k == '--dy': dy = int(a.pop(0))
    labels = ['before', '0.03 s', '0.08 s', '0.15 s', '0.25 s', '0.45 s']
    rows = []
    for wn in weapons:
        imgs = []
        for i in range(6):
            p = os.path.join(d, '%s_%s_%d.png' % (prefix, wn, i))
            if os.path.exists(p): imgs.append(Image.open(p).convert('RGB'))
        if not imgs: continue
        w, h = imgs[0].size
        cx, cy = w // 2, h // 2 + dy
        cells = [im.crop((cx - crop[0] // 2, cy - crop[1] // 2, cx + crop[0] // 2, cy + crop[1] // 2)) for im in imgs]
        rows.append((wn, cells))
    pad = 4; top = 22
    W = len(rows[0][1]) * (crop[0] + pad) + 90
    H = len(rows) * (crop[1] + pad) + top
    sheet = Image.new('RGB', (W, H), (20, 22, 26))
    dr = ImageDraw.Draw(sheet)
    for i, l in enumerate(labels[:len(rows[0][1])]): dr.text((90 + i * (crop[0] + pad) + 4, 4), l, fill=(240, 240, 240))
    for r, (wn, cells) in enumerate(rows):
        dr.text((4, top + r * (crop[1] + pad) + 4), wn, fill=(242, 163, 58))
        for i, c in enumerate(cells): sheet.paste(c, (90 + i * (crop[0] + pad), top + r * (crop[1] + pad)))
    sheet.save(out)
main()
