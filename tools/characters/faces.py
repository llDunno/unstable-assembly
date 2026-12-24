"""The six faces of the human characters (wardrobe ids face_neutral, face_wry, face_tired, face_grin, face_stern, face_scarred), for both bodies.
Plain Python (Pillow and numpy):   python -I tools/characters/faces.py
Needs tools/characters/data/facemap_<m|f>.npz and game/assets/humans/landmarks_<m|f>.json (made by facemap.py, run once with Blender).

A face is three things, all defined in FACES below:
  * a shape: a list of warp handles (landmark + offset, radius, displacement) that the game applies to the head, eyes, brows and hair when it builds
    a character (HumanChar._face_warp), so jaw, cheeks, nose and brows differ;
  * an overlay texture, painted here from the position map of the head in 3D (stubble, freckles, eye bags, age lines, scar, lips), laid over the
    skin by the skin shader as a multiplier map (0.5 = x1, alpha = coverage);
  * eyes (iris colour) and brows (thickness), and optionally the pack's beard.
Output: game/assets/humans/tex/face_<id>_<m|f>.png and game/assets/humans/faces.json.
"""
import os, sys, json, math
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import paths

TEX = os.path.join(paths.OUT, "tex")
WARP_SCALE = 1.9           # the displacements below are written in "faces of the pack" units; the game wants them a little stronger to read at a distance

# ---------------------------------------------------------------------------------------------------- definitions
# warp handle: {"at": landmark, "o": [dx, dy, dz] offset, "r": radius, "d": [dx, dy, dz] displacement, "m": true -> also on the mirrored side (x flipped)}
# overlay items: see paint()
FACES = {
    "face_neutral": {
        "m": {"warp": [], "eyes": [0.45, 0.30, 0.18], "brow": 1.0, "paint": [{"stubble": 0.12}]},
        "f": {"warp": [], "eyes": [0.45, 0.30, 0.18], "brow": 1.0, "paint": [{"lips": [1.08, 0.82, 0.84, 0.35]}]},
    },
    "face_wry": {
        "m": {"warp": [{"at": "brow_l", "o": [0.012, 0.0, 0.0], "r": 0.03, "d": [0.0, 0.0075, 0.0]},
                       {"at": "brow_r", "o": [0, 0, 0], "r": 0.03, "d": [0.0, -0.0025, 0.0]},
                       {"at": "mouth", "o": [0.026, 0.0, -0.004], "r": 0.016, "d": [0.003, 0.0065, 0.0015]},
                       {"at": "mouth", "o": [-0.026, 0.0, -0.004], "r": 0.016, "d": [-0.001, -0.001, 0.0]},
                       {"at": "jaw_l", "o": [0, 0, 0], "r": 0.03, "d": [0.002, 0, 0], "m": True}],
              "eyes": [0.52, 0.55, 0.62], "brow": 1.05, "paint": [{"stubble": 0.4}, {"lines": ["crow"]}]},
        "f": {"warp": [{"at": "brow_l", "o": [0.012, 0.0, 0.0], "r": 0.03, "d": [0.0, 0.0075, 0.0]},
                       {"at": "mouth", "o": [0.024, 0.0, -0.004], "r": 0.015, "d": [0.003, 0.006, 0.0015]},
                       {"at": "chin", "o": [0, 0, 0], "r": 0.03, "d": [0, 0.002, 0.003]}],
              "eyes": [0.45, 0.58, 0.40], "brow": 0.95, "paint": [{"freckles": [60, 0.7]}, {"lips": [1.18, 0.78, 0.8, 0.5]}]},
    },
    "face_tired": {
        "m": {"warp": [{"at": "brow_l", "o": [-0.016, 0.0, 0.0], "r": 0.022, "d": [0, 0.0045, 0], "m": True},
                       {"at": "brow_l", "o": [0.018, 0.0, 0.0], "r": 0.022, "d": [0, -0.0035, 0], "m": True},
                       {"at": "cheek_l", "o": [0.0, -0.01, 0.0], "r": 0.03, "d": [-0.004, 0.0, -0.003], "m": True},
                       {"at": "eye_l", "o": [0.0, 0.007, 0.0], "r": 0.016, "d": [0, -0.0025, 0], "m": True},
                       {"at": "mouth", "o": [0.025, 0, -0.004], "r": 0.016, "d": [0, -0.004, 0], "m": True}],
              "eyes": [0.5, 0.42, 0.25], "brow": 0.9, "paint": [{"stubble": 0.55}, {"bags": 0.85}, {"lines": ["forehead", "crow", "naso"]}]},
        "f": {"warp": [{"at": "brow_l", "o": [-0.016, 0.0, 0.0], "r": 0.022, "d": [0, 0.004, 0], "m": True},
                       {"at": "brow_l", "o": [0.018, 0.0, 0.0], "r": 0.022, "d": [0, -0.003, 0], "m": True},
                       {"at": "cheek_l", "o": [0.0, -0.01, 0.0], "r": 0.03, "d": [-0.0035, 0.0, -0.002], "m": True},
                       {"at": "mouth", "o": [0.024, 0, -0.004], "r": 0.015, "d": [0, -0.0035, 0], "m": True}],
              "eyes": [0.5, 0.42, 0.25], "brow": 0.9, "paint": [{"bags": 0.8}, {"lines": ["forehead", "crow", "naso"]}, {"lips": [1.02, 0.86, 0.88, 0.25]}]},
    },
    "face_grin": {
        "m": {"warp": [{"at": "mouth", "o": [0.026, 0.0, -0.004], "r": 0.017, "d": [0.004, 0.0085, 0.002], "m": True},
                       {"at": "mouth", "o": [0.0, 0.006, 0.0], "r": 0.02, "d": [0, 0.002, 0.002]},
                       {"at": "cheek_l", "o": [0.0, 0.004, 0.0], "r": 0.028, "d": [0.0015, 0.005, 0.004], "m": True},
                       {"at": "brow_l", "o": [0, 0, 0], "r": 0.03, "d": [0, 0.003, 0], "m": True},
                       {"at": "eye_l", "o": [0.0, -0.006, 0.0], "r": 0.014, "d": [0, 0.0025, 0], "m": True}],
              "eyes": [0.30, 0.50, 0.85], "brow": 1.0, "paint": [{"freckles": [90, 0.75]}, {"blush": 0.3}, {"stubble": 0.1}]},
        "f": {"warp": [{"at": "mouth", "o": [0.025, 0.0, -0.004], "r": 0.016, "d": [0.004, 0.008, 0.002], "m": True},
                       {"at": "mouth", "o": [0.0, 0.006, 0.0], "r": 0.02, "d": [0, 0.002, 0.002]},
                       {"at": "cheek_l", "o": [0.0, 0.004, 0.0], "r": 0.028, "d": [0.0015, 0.005, 0.004], "m": True},
                       {"at": "brow_l", "o": [0, 0, 0], "r": 0.03, "d": [0, 0.003, 0], "m": True},
                       {"at": "eye_l", "o": [0.0, -0.006, 0.0], "r": 0.014, "d": [0, 0.0025, 0], "m": True}],
              "eyes": [0.30, 0.50, 0.85], "brow": 1.0, "paint": [{"freckles": [120, 0.8]}, {"blush": 0.4}, {"lips": [1.2, 0.72, 0.76, 0.55]}]},
    },
    "face_stern": {
        "m": {"warp": [{"at": "jaw_l", "o": [0.004, 0, 0.0], "r": 0.034, "d": [0.0065, -0.002, 0.0], "m": True},
                       {"at": "chin", "o": [0, 0, 0.002], "r": 0.03, "d": [0, -0.004, 0.006]},
                       {"at": "brow_l", "o": [0, 0, 0.0], "r": 0.03, "d": [0, -0.0045, 0.003], "m": True},
                       {"at": "forehead", "o": [0, -0.012, 0], "r": 0.04, "d": [0, 0, 0.003]},
                       {"at": "mouth", "o": [0.022, 0, -0.004], "r": 0.016, "d": [0, -0.0035, 0], "m": True},
                       {"at": "nose_tip", "o": [0, 0, 0], "r": 0.02, "d": [0, 0, 0.003]}],
              "eyes": [0.30, 0.30, 0.34], "brow": 1.25, "beard": "beard", "paint": [{"stubble": 0.25}, {"lines": ["forehead"]}]},
        "f": {"warp": [{"at": "jaw_l", "o": [0.004, 0, 0.0], "r": 0.034, "d": [0.0045, -0.002, 0.0], "m": True},
                       {"at": "chin", "o": [0, 0, 0.002], "r": 0.03, "d": [0, -0.003, 0.005]},
                       {"at": "cheek_l", "o": [0.003, 0.0, 0.0], "r": 0.026, "d": [0.0, 0.0, 0.004], "m": True},
                       {"at": "brow_l", "o": [0, 0, 0.0], "r": 0.03, "d": [0, -0.004, 0.0025], "m": True},
                       {"at": "mouth", "o": [0.021, 0, -0.004], "r": 0.015, "d": [0, -0.003, 0], "m": True}],
              "eyes": [0.30, 0.30, 0.34], "brow": 1.2, "paint": [{"lips": [0.95, 0.5, 0.55, 0.7]}, {"lines": ["naso"]}]},
    },
    "face_scarred": {
        "m": {"warp": [{"at": "nose_bridge", "o": [0.0, 0.0, 0.0], "r": 0.014, "d": [0.0025, 0, 0.0025]},
                       {"at": "nose_tip", "o": [0, 0, 0], "r": 0.016, "d": [0.0035, 0, 0.0]},
                       {"at": "brow_l", "o": [0, 0, 0], "r": 0.02, "d": [0, 0.0035, 0.0015]},
                       {"at": "jaw_l", "o": [0, 0, 0], "r": 0.03, "d": [0.0025, 0, 0], "m": True},
                       {"at": "cheek_r", "o": [0.0, 0.0, 0.0], "r": 0.025, "d": [0.0, -0.002, 0.0]}],
              "eyes": [0.20, 0.42, 0.28], "brow": 1.1, "paint": [{"stubble": 0.45}, {"scar": 1}, {"lines": ["forehead"]}]},
        "f": {"warp": [{"at": "nose_bridge", "o": [0.0, 0.0, 0.0], "r": 0.014, "d": [0.002, 0, 0.002]},
                       {"at": "brow_l", "o": [0, 0, 0], "r": 0.02, "d": [0, 0.0035, 0.0015]},
                       {"at": "jaw_l", "o": [0, 0, 0], "r": 0.03, "d": [0.002, 0, 0], "m": True}],
              "eyes": [0.20, 0.42, 0.28], "brow": 1.05, "paint": [{"scar": 1}, {"freckles": [30, 0.5]}, {"lips": [1.05, 0.8, 0.82, 0.3]}]},
    },
}


# ---------------------------------------------------------------------------------------------------- painting
def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


class Canvas:
    def __init__(self, fm, lm):
        self.pos = fm["pos"]
        self.mask = fm["mask"]
        self.h, self.w = self.mask.shape
        self.lm = {k: np.array([v[0], -v[2], v[1]], np.float32) for k, v in lm.items()}      # glTF -> Blender
        self.mult = np.ones((self.h, self.w, 3), np.float32)       # multiplier colour
        self.alpha = np.zeros((self.h, self.w), np.float32)
        self.rng = np.random.default_rng(7)

    def dist(self, p):
        return np.linalg.norm(self.pos - p[None, None, :], axis=-1)

    def add(self, cover, colour):
        """Lays a multiplier colour over the texels with the coverage 0..1 (later layers on top)."""
        cover = np.clip(cover, 0, 1) * self.mask
        a = self.alpha
        newa = a + cover * (1 - a)
        for i in range(3):
            self.mult[..., i] = np.where(newa > 1e-4, (self.mult[..., i] * a * (1 - cover) + colour[i] * cover) / np.maximum(a * (1 - cover) + cover, 1e-4), self.mult[..., i])
        self.alpha = newa

    def capsule(self, a, b, r):
        """Texels within r of the segment a-b measured across the face (x and z; the front of the face is nearly flat there)."""
        a2 = np.array([a[0], a[2]], np.float32); b2 = np.array([b[0], b[2]], np.float32)
        p2 = self.pos[..., [0, 2]]
        ab = b2 - a2
        t = np.clip(((p2 - a2) @ ab) / max(float(ab @ ab), 1e-9), 0, 1)
        c = a2 + t[..., None] * ab
        return (np.linalg.norm(p2 - c, axis=-1) < r) & (self.pos[..., 1] < -0.05)

    def blur(self, arr, r):
        k = int(r * 2 + 1)
        ker = np.exp(-0.5 * (np.arange(-k, k + 1) / max(r, 0.01)) ** 2)
        ker /= ker.sum()
        out = np.apply_along_axis(lambda m: np.convolve(m, ker, mode="same"), 0, arr)
        return np.apply_along_axis(lambda m: np.convolve(m, ker, mode="same"), 1, out)


def paint(cv, items):
    L = cv.lm
    side = np.sign(cv.pos[..., 0])
    for it in items:
        if "stubble" in it:
            amt = float(it["stubble"])
            # jaw, chin and upper lip below the cheekbones; not on the lips
            below = smooth(L["nose_tip"][2] + 0.012, L["nose_tip"][2] - 0.018, cv.pos[..., 2])
            lower = smooth(L["chin"][2] - 0.012, L["chin"][2] + 0.01, cv.pos[..., 2])
            cheek = smooth(abs(L["jaw_l"][0]) + 0.012, abs(L["jaw_l"][0]) - 0.012, np.abs(cv.pos[..., 0]))
            lip = np.clip((np.linalg.norm((cv.pos - L["mouth"][None, None, :]) * np.array([1.0 / 0.024, 1.0, 1.0 / 0.0085], np.float32), axis=-1)), 0, 1)
            mid = smooth(L["mouth"][2] - 0.012, L["mouth"][2] + 0.03, cv.pos[..., 2])
            region = below * lower * cheek * (0.55 + 0.45 * (1 - mid)) * (0.15 + 0.85 * lip)
            dots = (cv.rng.random(cv.mask.shape) < 0.5 + 0.4 * amt).astype(np.float32)
            dots = cv.blur(dots, 0.7)
            dots = np.clip((dots - 0.35) * 2.2, 0, 1)
            cv.add(region * dots * amt * 0.9, (0.62, 0.62, 0.66))
        if "freckles" in it:
            n, strength = it["freckles"]
            ys, xs = np.nonzero(cv.mask)
            pts = []
            for _ in range(int(n * 6)):
                i = cv.rng.integers(len(ys))
                p = cv.pos[ys[i], xs[i]]
                ok = (L["eye_l"][2] - 0.045 < p[2] < L["eye_l"][2] + 0.002) and abs(p[0]) < 0.062 and p[1] < 0.0 and abs(p[0]) > 0.006 or (abs(p[0]) < 0.012 and L["eye_l"][2] - 0.03 < p[2] < L["nose_bridge"][2] + 0.0)
                if ok and p[1] < -0.045:
                    pts.append((xs[i], ys[i]))
                if len(pts) >= n:
                    break
            cov = np.zeros(cv.mask.shape, np.float32)
            for x, y in pts:
                r = cv.rng.uniform(1.0, 2.2)
                yy, xx = np.ogrid[max(0, int(y - 4)):int(y + 5), max(0, int(x - 4)):int(x + 5)]
                d = np.sqrt((xx - x) ** 2 + (yy - y) ** 2)
                cov[max(0, int(y - 4)):int(y + 5), max(0, int(x - 4)):int(x + 5)] = np.maximum(cov[max(0, int(y - 4)):int(y + 5), max(0, int(x - 4)):int(x + 5)], np.clip(1.4 - d / r, 0, 1))
            cv.add(cov * float(strength), (0.7, 0.52, 0.42))
        if "bags" in it:
            amt = float(it["bags"])
            for k in ("eye_l", "eye_r"):
                c = L[k] + np.array([0, 0, -0.0165], np.float32)
                q = (cv.pos - c[None, None, :]) * np.array([1 / 0.026, 1.0, 1 / 0.0085], np.float32)
                e = np.clip(1 - np.linalg.norm(q, axis=-1), 0, 1)
                cv.add(smooth(0, 0.8, e) * amt * 0.5, (0.74, 0.66, 0.76))
        if "blush" in it:
            for k in ("cheek_l", "cheek_r"):
                c = L[k] + np.array([0.0, 0, 0.0], np.float32)
                d = cv.dist(c)
                cv.add(smooth(0.03, 0.0, d) * float(it["blush"]), (1.18, 0.78, 0.78))
        if "lips" in it:
            r, g, b, a = it["lips"]
            c = L["mouth"]
            q = (cv.pos - c[None, None, :]) * np.array([1 / 0.021, 1.0, 1 / 0.0085], np.float32)
            e = np.clip(1 - np.linalg.norm(q, axis=-1), 0, 1)
            cv.add(smooth(0.0, 0.25, e) * a, (r, g, b))
        if "lines" in it:
            for kind in it["lines"]:
                if kind == "forehead":
                    for j in range(3):
                        z = L["forehead"][2] - 0.004 - 0.011 * j
                        cv.add(((np.abs(cv.pos[..., 2] - z) < 0.0011) & (np.abs(cv.pos[..., 0]) < 0.042 - 0.006 * j)) * 0.32, (0.78, 0.68, 0.66))
                if kind == "crow":
                    for sg in (1, -1):
                        e = L["eye_l"] * np.array([sg, 1, 1], np.float32)
                        for ang in (-0.35, 0.0, 0.35):
                            a0 = e + np.array([sg * 0.02, 0, 0.0], np.float32)
                            a1 = a0 + np.array([sg * 0.014 * math.cos(ang), 0, 0.014 * math.sin(ang)], np.float32)
                            cv.add(cv.capsule(a0, a1, 0.0011) * 0.38, (0.74, 0.62, 0.6))
                if kind == "naso":
                    for sg in (1, -1):
                        a0 = np.array([sg * 0.022, L["nose_tip"][1] - 0.01, L["nose_tip"][2] + 0.002], np.float32)
                        a1 = np.array([sg * 0.032, L["mouth"][1] - 0.012, L["mouth"][2] - 0.001], np.float32)
                        cv.add(cv.capsule(a0, a1, 0.0016) * 0.4, (0.72, 0.6, 0.6))
        if "scar" in it:
            a0 = np.array([0.044, L["brow_l"][1] - 0.02, L["brow_l"][2] + 0.016], np.float32)
            a1 = np.array([0.031, L["brow_l"][1] - 0.02, L["eye_l"][2] - 0.04], np.float32)
            line = cv.capsule(a0, a1, 0.0026)
            cv.add(line * 0.95, (1.5, 1.08, 1.0))
            for k in range(5):
                t = 0.15 + 0.17 * k
                c = a0 + (a1 - a0) * t
                for sgn in (-1, 1):
                    cv.add(cv.capsule(c + np.array([sgn * 0.0, 0, 0], np.float32) + np.array([-0.004, 0, 0], np.float32), c + np.array([0.004, 0, 0], np.float32), 0.0006) * 0.55, (0.8, 0.7, 0.7))


def main():
    out = {}
    lmk = {}
    for sex in ("m", "f"):
        fm = np.load(os.path.join(HERE, "data", "facemap_%s.npz" % sex))
        lm = json.load(open(os.path.join(paths.OUT, "landmarks_%s.json" % sex)))
        x0, y0, x1, y1 = (int(v) for v in fm["rect"])
        size = int(fm["size"])
        for fid, spec in FACES.items():
            s = spec[sex]
            cv = Canvas(fm, lm)
            paint(cv, s["paint"])
            rgb = np.clip(cv.mult / 2.0, 0, 1)
            a = np.clip(cv.alpha, 0, 1)
            rgb = np.where(a[..., None] > 1e-3, rgb, 0.5)
            # texels outside the island repeat the nearest island colour so that texture filtering never pulls grey in
            img = np.concatenate([rgb, a[..., None]], -1)
            Image.fromarray((img * 255 + 0.5).astype(np.uint8), "RGBA").save(os.path.join(TEX, "face_%s_%s.png" % (fid.replace("face_", ""), sex)), optimize=True)
            ent = out.setdefault(fid, {})
            warp = [dict(h, d=[round(c * WARP_SCALE, 5) for c in h["d"]]) for h in s["warp"]]
            ent[sex] = {"warp": warp, "eyes": s["eyes"], "brow": s["brow"], "beard": s.get("beard", ""),
                        "overlay": "face_%s_%s.png" % (fid.replace("face_", ""), sex), "rect": [x0 / size, y0 / size, (x1 - x0) / size, (y1 - y0) / size]}
        print(sex, "overlays written")
    json.dump(out, open(os.path.join(paths.OUT, "faces.json"), "w"), indent=1)
    print("faces.json written")


if __name__ == "__main__":
    main()
