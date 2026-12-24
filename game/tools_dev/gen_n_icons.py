"""Draws assets/icons/weapon_<id>.png for the new weapons and assets/icons/item_<kind>_<id>.png for loot (Pillow only).
Same flat dark style as gen_icons.py, whose helpers it reuses.  Run:  python tools_dev/gen_n_icons.py"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from PIL import Image  # noqa: E402
import gen_icons as gi  # noqa: E402
from gen_icons import rr, WHITE, INK, AMBER  # noqa: E402

GREEN = (120, 220, 130, 255)
RED = (235, 90, 90, 255)
BLUE = (110, 190, 255, 255)
BROWN = (190, 140, 90, 255)


def shotgun(d):
    rr(d, [60, 215, 440, 255], 14)
    rr(d, [60, 262, 380, 292], 14)
    d.polygon([(60, 240), (60, 310), (170, 330), (170, 250)], fill=WHITE)
    rr(d, [250, 270, 330, 300], 10, AMBER)
    rr(d, [430, 205, 460, 262], 8)


def smg(d):
    rr(d, [90, 205, 400, 285], 28)
    rr(d, [390, 225, 465, 258], 10)
    d.polygon([(150, 280), (225, 280), (210, 430), (150, 430)], fill=WHITE)
    rr(d, [265, 280, 315, 440], 10)
    rr(d, [110, 222, 190, 246], 8, INK)
    rr(d, [40, 215, 110, 255], 12)


def rifle(d):
    rr(d, [70, 210, 420, 262], 22)
    rr(d, [410, 224, 480, 248], 8)
    d.polygon([(70, 215), (30, 300), (150, 300), (170, 262)], fill=WHITE)
    rr(d, [200, 262, 262, 340], 12)
    rr(d, [230, 180, 330, 212], 10)
    d.ellipse([336, 176, 366, 206], fill=AMBER)


def marksman(d):
    rr(d, [40, 225, 470, 255], 14)
    rr(d, [120, 190, 340, 226], 12)
    d.ellipse([100, 178, 150, 228], fill=WHITE)
    d.ellipse([112, 190, 138, 216], fill=INK)
    d.ellipse([324, 178, 374, 228], fill=WHITE)
    d.ellipse([336, 190, 362, 216], fill=AMBER)
    d.polygon([(40, 235), (40, 305), (140, 290), (160, 255)], fill=WHITE)
    rr(d, [250, 250, 290, 330], 8)
    d.line([(400, 268), (440, 330)], fill=WHITE, width=12)
    d.line([(400, 268), (370, 330)], fill=WHITE, width=12)


def launcher(d):
    rr(d, [70, 200, 400, 290], 40)
    d.ellipse([360, 180, 470, 310], fill=WHITE)
    d.ellipse([385, 205, 445, 285], fill=INK)
    d.ellipse([398, 222, 432, 268], fill=AMBER)
    d.polygon([(150, 285), (225, 285), (200, 430), (140, 430)], fill=WHITE)
    rr(d, [240, 150, 320, 210], 10)


def grenade(d):
    d.ellipse([140, 160, 372, 420], fill=WHITE)
    for y in (230, 290, 350):
        d.line([(160, y), (352, y)], fill=INK, width=10)
    d.line([(256, 160), (256, 420)], fill=INK, width=10)
    rr(d, [215, 110, 297, 170], 10)
    rr(d, [290, 100, 400, 126], 10)
    d.ellipse([385, 92, 455, 162], outline=AMBER, width=14)


def knife(d):
    d.polygon([(100, 380), (130, 330), (390, 110), (440, 130), (380, 250), (170, 400)], fill=WHITE)
    d.line([(150, 370), (400, 140)], fill=INK, width=8)
    rr(d, [90, 340, 200, 450], 18, AMBER)
    d.polygon([(70, 440), (110, 470), (150, 400), (110, 380)], fill=WHITE)


def bat(d):
    d.polygon([(110, 420), (150, 450), (420, 140), (460, 110), (420, 90), (370, 120)], fill=WHITE)
    d.ellipse([360, 70, 480, 170], fill=WHITE)
    rr(d, [80, 400, 150, 470], 14, AMBER)
    for x in (270, 310, 350):
        d.line([(x, 250 - (x - 270) * 0.9), (x + 25, 280 - (x - 270) * 0.9)], fill=INK, width=8)


def axe(d):
    d.line([(140, 450), (390, 100)], fill=WHITE, width=34)
    d.polygon([(330, 70), (450, 120), (470, 250), (400, 200), (340, 180), (310, 120)], fill=WHITE)
    d.line([(350, 100), (445, 215)], fill=INK, width=8)
    rr(d, [110, 400, 180, 470], 14, AMBER)


def ammo(color, bullets, wide=False):
    def f(d):
        rr(d, [100, 340, 412, 440], 18)
        w = 44 if not wide else 70
        x = 130
        for _ in range(bullets):
            rr(d, [x, 160, x + w, 350], w // 2 - 2, color)
            d.rectangle([x, 300, x + w, 350], fill=WHITE)
            x += w + 16
    return f


def ammo_shell(d):
    for x in (110, 220, 330):
        rr(d, [x, 170, x + 80, 330], 14, RED)
        rr(d, [x, 320, x + 80, 440], 10, AMBER)
        d.rectangle([x + 4, 318, x + 76, 334], fill=WHITE)


def ammo_boom(d):
    d.polygon([(256, 40), (330, 180), (330, 360), (182, 360), (182, 180)], fill=WHITE)
    d.polygon([(182, 360), (330, 360), (370, 450), (142, 450)], fill=AMBER)
    d.polygon([(182, 300), (130, 380), (182, 360)], fill=WHITE)
    d.polygon([(330, 300), (382, 380), (330, 360)], fill=WHITE)
    d.ellipse([226, 160, 286, 220], fill=INK)


def ammo_grenade(d):
    d.ellipse([170, 200, 342, 392], fill=WHITE)
    rr(d, [220, 160, 292, 215], 8)
    d.line([(190, 290), (322, 290)], fill=INK, width=8)
    d.line([(256, 215), (256, 392)], fill=INK, width=8)
    rr(d, [330, 110, 440, 134], 8, AMBER)


def bandage(d):
    d.polygon([(110, 200), (402, 200), (402, 312), (110, 312)], fill=WHITE)
    rr(d, [200, 200, 312, 312], 4, RED)
    d.rectangle([236, 220, 276, 292], fill=WHITE)
    d.rectangle([216, 246, 296, 266], fill=WHITE)


def medkit(d):
    rr(d, [80, 170, 432, 420], 36)
    rr(d, [190, 110, 322, 190], 24)
    rr(d, [226, 220, 286, 370], 8, RED)
    rr(d, [181, 265, 331, 325], 8, RED)


def plate(d):
    d.polygon([(256, 60), (420, 120), (420, 270), (256, 450), (92, 270), (92, 120)], fill=WHITE)
    d.polygon([(256, 110), (370, 150), (370, 260), (256, 390), (142, 260), (142, 150)], fill=BLUE)
    d.line([(256, 110), (256, 390)], fill=INK, width=10)


def food(d):
    rr(d, [150, 150, 362, 430], 22)
    d.rectangle([150, 220, 362, 340], fill=GREEN)
    d.ellipse([150, 120, 362, 190], fill=WHITE)
    d.ellipse([176, 132, 336, 178], fill=INK)
    d.line([(190, 380), (322, 380)], fill=INK, width=8)


def bottle(d):
    rr(d, [200, 60, 312, 130], 14)
    d.polygon([(200, 130), (312, 130), (370, 230), (370, 440), (142, 440), (142, 230)], fill=WHITE)
    d.polygon([(158, 300), (354, 300), (354, 430), (158, 430)], fill=BLUE)
    rr(d, [210, 40, 302, 80], 8, AMBER)


def plank(d):
    for y, c in ((130, WHITE), (230, BROWN), (330, WHITE)):
        rr(d, [60, y, 452, y + 80], 10, c)
        for x in (110, 400):
            d.ellipse([x - 9, y + 31, x + 9, y + 49], fill=INK)


def scrap(d):
    d.polygon([(110, 380), (190, 150), (300, 200), (260, 400)], fill=WHITE)
    d.polygon([(280, 300), (420, 180), (440, 330), (340, 430)], fill=WHITE)
    d.ellipse([220, 200, 260, 240], fill=INK)
    d.line([(300, 230), (400, 260)], fill=INK, width=8)


def key(d):
    d.ellipse([80, 160, 240, 320], outline=AMBER, width=38)
    rr(d, [230, 225, 450, 260], 8, AMBER)
    rr(d, [380, 255, 410, 330], 6, AMBER)
    rr(d, [430, 255, 460, 310], 6, AMBER)


GLYPHS = {
    "weapon_shotgun": (shotgun, ((255, 160, 90), (230, 80, 40))), "weapon_smg": (smg, ((250, 220, 90), (230, 160, 30))),
    "weapon_rifle": (rifle, ((140, 220, 120), (60, 150, 70))), "weapon_marksman": (marksman, ((120, 170, 255), (70, 90, 220))),
    "weapon_launcher": (launcher, ((255, 120, 120), (200, 40, 60))), "weapon_grenade": (grenade, ((170, 230, 90), (90, 160, 40))),
    "weapon_knife": (knife, ((190, 200, 215), (110, 125, 150))), "weapon_bat": (bat, ((230, 190, 130), (170, 110, 60))),
    "weapon_axe": (axe, ((240, 150, 90), (190, 80, 40))),
    "item_ammo_light": (ammo(AMBER, 3), ((250, 210, 100), (220, 150, 40))), "item_ammo_heavy": (ammo(AMBER, 2, True), ((230, 170, 90), (190, 110, 40))),
    "item_ammo_shell": (ammo_shell, ((255, 150, 110), (220, 70, 50))), "item_ammo_boom": (ammo_boom, ((255, 130, 100), (210, 60, 50))),
    "item_ammo_grenade": (ammo_grenade, ((170, 230, 90), (90, 160, 40))),
    "item_heal_bandage": (bandage, ((255, 150, 160), (225, 80, 100))), "item_heal_medkit": (medkit, ((255, 130, 130), (220, 50, 70))),
    "item_armor_plate": (plate, ((120, 190, 255), (60, 110, 230))), "item_food_can": (food, ((150, 225, 130), (70, 160, 80))),
    "item_drink_bottle": (bottle, ((120, 210, 255), (50, 140, 230))), "item_mat_plank": (plank, ((220, 170, 110), (160, 100, 50))),
    "item_mat_scrap": (scrap, ((190, 200, 210), (110, 120, 140))), "item_key": (key, ((255, 215, 100), (230, 160, 40))),
}


def main():
    os.makedirs(gi.OUT, exist_ok=True)
    for name, (fn, cols) in GLYPHS.items():
        img = gi.base(*cols)
        img.alpha_composite(gi.glyph_layer(fn))
        img.resize((128, 128), Image.LANCZOS).save(os.path.join(gi.OUT, name + ".png"))
        print("wrote", name)


if __name__ == "__main__":
    main()
