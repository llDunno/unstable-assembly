"""Draws assets/icons/tool_<id>.png, weapon_<id>.png, app_icon.png and app_icon.ico (Pillow only).
Run:  python tools_dev/gen_icons.py"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "icons")
S = 512  # drawn at 512, saved at 128
WHITE = (232, 230, 225, 255)      # off-white glyphs
INK = (30, 33, 38, 255)           # tile colour: cut-outs show the tile
AMBER = (242, 163, 58, 255)

# id -> (top colour, bottom colour)
COLORS = {
    "tool_physgun": ((255, 190, 60), (255, 120, 30)),
    "tool_gravgun": ((120, 200, 255), (40, 120, 255)),
    "tool_weld": ((255, 120, 120), (230, 50, 70)),
    "tool_rope": ((190, 140, 255), (120, 70, 235)),
    "tool_axis": ((90, 230, 160), (30, 170, 110)),
    "tool_thruster": ((255, 150, 90), (235, 70, 50)),
    "tool_remover": ((255, 110, 130), (200, 40, 80)),
    "tool_paint": ((255, 220, 90), (255, 160, 30)),
    "tool_wire": ((90, 230, 220), (20, 150, 190)),
    "weapon_blaster": ((90, 210, 255), (30, 120, 230)),
    "weapon_repeater": ((170, 120, 255), (90, 60, 220)),
}


def base(top, bot):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([12, 12, S - 12, S - 12], radius=36, fill=INK, outline=(46, 50, 57, 255), width=6)
    return img


def glyph_layer(fn):
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    fn(ImageDraw.Draw(layer))
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    a = layer.split()[3].filter(ImageFilter.GaussianBlur(6))
    shadow.paste((0, 0, 0, 0), (0, 0), a)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.alpha_composite(shadow)
    out.alpha_composite(layer)
    return out


def rr(d, box, r, fill=WHITE):
    d.rounded_rectangle(box, radius=r, fill=fill)


def physgun(d):
    rr(d, [120, 250, 330, 340], 30)
    rr(d, [190, 320, 250, 430], 22)
    rr(d, [320, 262, 420, 328], 14)
    d.polygon([(400, 230), (470, 210), (470, 255), (410, 280)], fill=WHITE)
    d.polygon([(400, 320), (470, 345), (470, 300), (410, 290)], fill=WHITE)
    d.ellipse([140, 270, 190, 320], fill=INK)
    d.ellipse([268, 270, 308, 310], fill=(255, 235, 140, 255))


def gravgun(d):
    cx, cy = 256, 256
    d.ellipse([cx - 150, cy - 150, cx + 150, cy + 150], outline=WHITE, width=34)
    d.ellipse([cx - 70, cy - 70, cx + 70, cy + 70], fill=WHITE)
    d.ellipse([cx - 28, cy - 28, cx + 28, cy + 28], fill=INK)
    for a in (0, 120, 240):
        x = cx + 205 * math.cos(math.radians(a - 90))
        y = cy + 205 * math.sin(math.radians(a - 90))
        d.ellipse([x - 22, y - 22, x + 22, y + 22], fill=WHITE)


def weld(d):
    rr(d, [70, 190, 210, 330], 22)
    rr(d, [302, 190, 442, 330], 22)
    rr(d, [200, 240, 312, 280], 10)
    cx, cy = 256, 130
    pts = []
    for i in range(16):
        r = 78 if i % 2 == 0 else 30
        a = math.radians(i * 22.5 - 90)
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    d.polygon(pts, fill=AMBER)
    for x in (110, 150, 340, 380):
        d.ellipse([x - 9, 252, x + 9, 270], fill=INK)


def rope(d):
    pts = []
    for i in range(41):
        x = 90 + i * 8.2
        y = 256 + 70 * math.sin(i / 40 * math.pi * 3)
        pts.append((x, y))
    d.line(pts, fill=WHITE, width=36, joint="curve")
    for p in (pts[0], pts[-1]):
        d.ellipse([p[0] - 42, p[1] - 42, p[0] + 42, p[1] + 42], fill=WHITE)
        d.ellipse([p[0] - 16, p[1] - 16, p[0] + 16, p[1] + 16], fill=INK)


def axis(d):
    cx, cy = 256, 256
    d.ellipse([cx - 40, cy - 40, cx + 40, cy + 40], fill=WHITE)
    d.arc([cx - 150, cy - 150, cx + 150, cy + 150], 200, 520 - 40, fill=WHITE, width=34)
    a = math.radians(160)
    ex, ey = cx + 150 * math.cos(a), cy + 150 * math.sin(a)
    d.polygon([(ex - 60, ey - 20), (ex + 40, ey - 50), (ex + 20, ey + 55)], fill=WHITE)
    d.line([(cx, cy), (cx + 60, cy - 60)], fill=INK, width=14)


def thruster(d):
    rr(d, [170, 90, 342, 270], 40)
    d.polygon([(190, 260), (322, 260), (350, 320), (162, 320)], fill=WHITE)
    d.polygon([(190, 330), (322, 330), (256, 470)], fill=AMBER)
    d.polygon([(220, 330), (292, 330), (256, 410)], fill=(200, 120, 30, 255))
    d.ellipse([216, 140, 296, 220], fill=INK)


def remover(d):
    rr(d, [120, 160, 392, 190], 14)
    rr(d, [210, 120, 302, 170], 14)
    d.polygon([(140, 200), (372, 200), (350, 440), (162, 440)], fill=WHITE)
    for x in (200, 256, 312):
        rr(d, [x - 10, 230, x + 10, 410], 8, INK)


def paint(d):
    cx = 256
    d.polygon([(cx, 60), (cx - 130, 270), (cx + 130, 270)], fill=WHITE)
    d.ellipse([cx - 130, 150, cx + 130, 410], fill=WHITE)
    d.ellipse([cx - 60, 230, cx - 10, 280], fill=AMBER)
    d.ellipse([cx + 10, 270, cx + 60, 320], fill=WHITE)
    d.ellipse([cx - 40, 310, cx + 10, 360], fill=WHITE)
    rr(d, [90, 440, 422, 470], 14)


def wire(d):
    for box in ([70, 90, 190, 190], [322, 322, 442, 422]):
        rr(d, box, 24)
        d.ellipse([box[0] + 40, box[1] + 30, box[0] + 80, box[1] + 70], fill=INK)
    pts = [(190, 140), (290, 140), (290, 372), (322, 372)]
    d.line(pts, fill=WHITE, width=30, joint="curve")
    d.polygon([(322, 342), (322, 402), (362, 372)], fill=WHITE)
    cx, cy = 400, 150
    d.polygon([(cx - 10, cy - 70), (cx - 55, cy + 15), (cx - 5, cy + 15), (cx - 20, cy + 75), (cx + 50, cy - 20), (cx + 5, cy - 20), (cx + 25, cy - 70)], fill=AMBER)


def blaster(d):
    rr(d, [90, 200, 380, 290], 36)
    d.polygon([(150, 280), (230, 280), (205, 430), (140, 430)], fill=WHITE)
    rr(d, [370, 222, 440, 268], 12)
    d.ellipse([410, 200, 480, 290], fill=AMBER)
    d.polygon([(470, 245), (505, 205), (500, 245), (505, 285)], fill=AMBER)
    rr(d, [160, 280, 220, 310], 8, INK)
    rr(d, [250, 218, 330, 246], 8, INK)


def repeater(d):
    rr(d, [70, 190, 330, 290], 34)
    for y in (200, 240):
        rr(d, [320, y, 450, y + 32], 12)
    rr(d, [440, 190, 470, 275], 8)
    d.polygon([(130, 285), (205, 285), (190, 440), (125, 440)], fill=WHITE)
    rr(d, [230, 285, 310, 410], 18)
    for y in range(305, 400, 28):
        rr(d, [244, y, 296, y + 16], 5, INK)
    rr(d, [90, 215, 170, 245], 8, INK)


GLYPHS = {"tool_physgun": physgun, "tool_gravgun": gravgun, "tool_weld": weld, "tool_rope": rope,
          "tool_axis": axis, "tool_thruster": thruster, "tool_remover": remover, "tool_paint": paint, "tool_wire": wire,
          "weapon_blaster": blaster, "weapon_repeater": repeater}


def app_icon():
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, S - 1, S - 1], radius=64, fill=(20, 22, 26, 255), outline=(46, 50, 57, 255), width=8)
    cx, cy, h = 256, 262, 158
    top = [(cx, cy - h), (cx + h * 0.87, cy - h / 2), (cx, cy), (cx - h * 0.87, cy - h / 2)]
    left = [(cx - h * 0.87, cy - h / 2), (cx, cy), (cx, cy + h), (cx - h * 0.87, cy + h / 2)]
    right = [(cx + h * 0.87, cy - h / 2), (cx, cy), (cx, cy + h), (cx + h * 0.87, cy + h / 2)]
    d.polygon(left, fill=(44, 48, 55, 255)); d.polygon(right, fill=(34, 37, 43, 255)); d.polygon(top, fill=AMBER)
    d.line(top + [top[0]], fill=(255, 255, 255, 60), width=4, joint="curve")
    for poly in (left, right):
        d.line(poly + [poly[0]], fill=(232, 230, 225, 140), width=6, joint="curve")
    return img


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, fn in GLYPHS.items():
        img = base(*COLORS[name])
        img.alpha_composite(glyph_layer(fn))
        img.resize((128, 128), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))
        print("wrote", name)
    ai = app_icon()
    ai.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, "app_icon.png"))
    ai.save(os.path.join(OUT, "app_icon.ico"), sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print("wrote app_icon")


if __name__ == "__main__":
    main()
