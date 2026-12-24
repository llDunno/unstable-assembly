"""Draws assets/icons/tool_blueprint.png in the style of gen_icons.py (selection corners around a cube).
Run:  python tools_dev/gen_share_icon.py"""
import os
from PIL import Image
import gen_icons as g

D = g.ImageDraw


def blueprint(d):
    w = 22
    for sx, sy in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        x0 = 96 if sx > 0 else 416
        y0 = 96 if sy > 0 else 416
        d.rounded_rectangle([min(x0, x0 + sx * 96), min(y0, y0 + sy * w), max(x0, x0 + sx * 96), max(y0, y0 + sy * w)], radius=8, fill=g.WHITE)
        d.rounded_rectangle([min(x0, x0 + sx * w), min(y0, y0 + sy * 96), max(x0, x0 + sx * w), max(y0, y0 + sy * 96)], radius=8, fill=g.WHITE)
    cx, cy, s = 256, 262, 78
    top = [(cx, cy - s), (cx + s, cy - s // 2), (cx, cy), (cx - s, cy - s // 2)]
    left = [(cx - s, cy - s // 2), (cx, cy), (cx, cy + s), (cx - s, cy + s // 2)]
    right = [(cx + s, cy - s // 2), (cx, cy), (cx, cy + s), (cx + s, cy + s // 2)]
    d.polygon(top, fill=(255, 214, 140, 255))
    d.polygon(left, fill=g.AMBER)
    d.polygon(right, fill=(200, 120, 30, 255))
    for poly in (top, left, right):
        d.line(poly + [poly[0]], fill=g.INK, width=8, joint="curve")


def main():
    img = g.base(None, None)
    img.alpha_composite(g.glyph_layer(blueprint))
    img.resize((128, 128), Image.LANCZOS).save(os.path.join(g.OUT, "tool_blueprint.png"))
    print("wrote tool_blueprint")


if __name__ == "__main__":
    main()
