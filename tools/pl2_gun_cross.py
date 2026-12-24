#!/usr/bin/env python3
"""Contact sheet of the crosshair states (tests/pl2_gun_shots.gd --scene=cross): a 3x zoomed crop of the middle for each state.
usage: pl2_gun_cross.py <out.png> <dir_day> [<dir_black>]"""
import sys, os
from PIL import Image, ImageDraw
names = [('blaster_idle', 'blaster: rest'), ('shotgun_idle', 'scattergun: wide spread'), ('shotgun_after_shot', 'just after a shot: ticks short, bloom'),
         ('rifle_hip', 'rifle: hip'), ('rifle_ads', 'rifle: aimed in, ticks close'), ('reload_25', 'reload 25 %'), ('reload_50', 'reload 50 %'),
         ('reload_75', 'reload 75 %'), ('empty', 'empty: hollow dot, stubs'), ('blocked', 'not allowed here'), ('blocked_pulse', 'refused shot: ring pulses'),
         ('knife_idle', 'knife'), ('physgun', 'tool (unchanged)')]
R = 52; Z = 3
def crop(p):
    im = Image.open(p).convert('RGB'); w, h = im.size
    return im.crop((w // 2 - R, h // 2 - R, w // 2 + R, h // 2 + R)).resize((R * 2 * Z, R * 2 * Z), Image.NEAREST)
dirs = [d for d in sys.argv[2:] if os.path.isdir(d)]
cols = 7; cell = R * 2 * Z
rows = (len(names) + cols - 1) // cols
sheet = Image.new('RGB', (cols * cell, rows * (cell + 18) * len(dirs)), (20, 22, 26))
dr = ImageDraw.Draw(sheet)
for di, d in enumerate(dirs):
    for i, (n, label) in enumerate(names):
        p = os.path.join(d, 'cross_%s.png' % n)
        if not os.path.exists(p): continue
        x = (i % cols) * cell; y = di * rows * (cell + 18) + (i // cols) * (cell + 18)
        sheet.paste(crop(p), (x, y + 18)); dr.text((x + 4, y + 3), label, fill=(240, 240, 240))
sheet.save(sys.argv[1]); print(sheet.size)
