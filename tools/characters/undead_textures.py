"""Undead skin and eye textures, derived from the processed human textures (run textures.py first). Plain Python (Pillow, numpy):
    python -I tools/characters/undead_textures.py
Outputs under game/assets/humans/tex/:
  skin_undead_<m|f>_detail.png   the skin multiplier map (0.5 = x1.0) with tired eyes (dark rings under, heavy shade over the eyes), livid mottling
                                 (greenish, bluish and yellowish patches), paler lips and a slightly dulled overall tone. No wounds.
  eye_undead.png                 dull, yellowed whites and a washed-out iris
The face coordinates (eye sockets in skin UV) were read from the meshes with tools/characters/undead_uv.gd.
"""
import os, sys
import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import paths

TEX = os.path.join(paths.OUT, "tex")
EYES = {"m": [(0.2326, 0.1772), (0.1407, 0.1764)], "f": [(0.2323, 0.1766), (0.1353, 0.1766)]}
MOUTH = {"m": (0.169, 0.275), "f": (0.174, 0.272)}


def noise(h, w, cells, seed):
    rng = np.random.default_rng(seed)
    g = rng.random((cells, cells, 1)).astype(np.float32)
    big = np.asarray(Image.fromarray((g[..., 0] * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)).astype(np.float32) / 255.0
    return big


def ellipse(h, w, cu, cv, ru, rv, soft=1.8):
    y, x = np.mgrid[0:h, 0:w].astype(np.float32)
    u = (x + 0.5) / w; v = (y + 0.5) / h
    d = np.sqrt(((u - cu) / ru) ** 2 + ((v - cv) / rv) ** 2)
    return np.clip(1.0 - d, 0.0, 1.0) ** (1.0 / soft) if soft else (d < 1).astype(np.float32)


for sex in ("m", "f"):
    im = Image.open(os.path.join(TEX, "skin_%s_detail.png" % sex)).convert("RGB")
    a = np.asarray(im).astype(np.float32) / 255.0 * 2.0       # multiplier, 1.0 = unchanged
    h, w = a.shape[:2]
    # livid mottling: three low-frequency fields shift the hue a little (green, blue-grey, yellow-grey) and the value a little
    n1 = noise(h, w, 9, 3 if sex == "m" else 4) - 0.5
    n2 = noise(h, w, 23, 5 if sex == "m" else 6) - 0.5
    n3 = noise(h, w, 61, 7) - 0.5
    mott = np.stack([1.0 + n1 * 0.10 - n2 * 0.05, 1.0 + n1 * 0.06 + n2 * 0.10, 1.0 - n1 * 0.10 + n2 * 0.04], -1)
    a = a * mott * (1.0 + n3[..., None] * 0.10)
    # tired eyes
    for (u, v) in EYES[sex]:
        ring = ellipse(h, w, u, v + 0.030, 0.036, 0.016)          # dark ring under the eye
        bag = ellipse(h, w, u, v + 0.046, 0.030, 0.012, 1.2)
        lid = ellipse(h, w, u, v - 0.020, 0.034, 0.014)           # heavy shade over the eye
        a = a * (1.0 - ring[..., None] * np.array([0.40, 0.36, 0.30])) * (1.0 - bag[..., None] * 0.10)
        a = a * (1.0 - lid[..., None] * 0.33)
    # paler, greyer lips
    mu, mv = MOUTH[sex]
    lips = ellipse(h, w, mu, mv, 0.034, 0.011, 1.2)
    a = a * (1.0 - lips[..., None] * np.array([0.10, 0.04, 0.0])) + lips[..., None] * 0.04
    out = np.clip(a / 2.0, 0, 1)
    Image.fromarray((out * 255 + 0.5).astype(np.uint8)).save(os.path.join(TEX, "skin_undead_%s_detail.png" % sex), optimize=True)
    print("skin_undead_%s_detail.png" % sex)

e = np.asarray(Image.open(os.path.join(TEX, "eye_color.png")).convert("RGB")).astype(np.float32) / 255.0
lum = e.mean(-1, keepdims=True)
e2 = (lum + (e - lum) * 0.40) * np.array([0.88, 0.84, 0.62])
e2 = np.clip(e2 * 0.92, 0, 1)
Image.fromarray((e2 * 255 + 0.5).astype(np.uint8)).save(os.path.join(TEX, "eye_undead.png"), optimize=True)
print("eye_undead.png")
