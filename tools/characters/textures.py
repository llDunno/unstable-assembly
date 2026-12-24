"""Makes the game textures of the humans from the raw Quaternius pack (CC0). Plain Python (needs Pillow and numpy):
    python -I tools/characters/textures.py

Outputs under game/assets/humans/tex/ (the raw pack is never changed):
  skin_<m|f>_detail.png   skin detail as a MULTIPLIER map: value 0.5 = x1.0, linear data (not sRGB). The shader multiplies it with the
                          skin tone colour, so one texture serves every tone. The painted underwear is replaced by skin.
  skin_<m|f>_normal.png   normal map, 1024
  skin_<m|f>_rough.png    roughness, 512
  eye_color.png, eye_normal.png
  hair_<1|2>_detail.png   hair shading as a multiplier map (tinted by the hair colour), hair_<1|2>_normal.png
"""
import os, sys
import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import paths

OUT = os.path.join(paths.OUT, "tex")
os.makedirs(OUT, exist_ok=True)


def srgb2lin(a):
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def blur(a, r):
    """Gaussian blur of an (h, w, c) float array by FFT (wraps at the edges, fine for a texture atlas)."""
    h, w = a.shape[:2]
    fy = np.fft.fftfreq(h)[:, None]; fx = np.fft.rfftfreq(w)[None, :]
    k = np.exp(-2.0 * (np.pi ** 2) * (r ** 2) * (fx ** 2 + fy ** 2)).astype(np.float32)
    return np.stack([np.fft.irfft2(np.fft.rfft2(a[..., i]) * k, s=(h, w)) for i in range(a.shape[-1])], -1).astype(np.float32)


def fill_masked(lin, mask):
    """Replaces pixels where mask is True by the local mean of the unmasked pixels (normalised convolution, several scales)."""
    out = lin.copy()
    w = (~mask).astype(np.float32)[..., None]
    for r in (3, 8, 20, 60):
        num = blur(lin * w, r)
        den = blur(w, r)
        est = num / np.maximum(den, 1e-4)
        ok = (den[..., 0] > 0.02) & mask
        out[ok] = est[ok]
        mask = mask & ~ok
        # estimated pixels count as known for the larger scales
        lin = out.copy()
        w = (~mask).astype(np.float32)[..., None]
    return out


def skin(sex, light_name, normal_name, rough_name):
    im = Image.open(os.path.join(paths.TEX_DIR, light_name)).convert("RGB")
    a = np.asarray(im).astype(np.float32) / 255.0
    mx = a.max(-1); mn = a.min(-1)
    sat = (mx - mn) / np.maximum(mx, 1e-4)
    # underwear and the dark head-band: low saturation (white, grey, black cloth)
    under = (sat < 0.22)
    under = np.asarray(Image.fromarray((under * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(7))) > 127   # grow over the cloth edge
    lin = srgb2lin(a)
    skin_mask = (~under) & (mx > 0.3)
    mean = lin[skin_mask].mean(0)
    lin2 = fill_masked(lin, under)
    detail = lin2 / mean
    v = np.clip(detail / 2.0, 0.0, 1.0)
    img = Image.fromarray((v * 255 + 0.5).astype(np.uint8)).resize((1024, 1024), Image.LANCZOS)
    img.save(os.path.join(OUT, "skin_%s_detail.png" % sex), optimize=True)
    print(sex, "mean skin (linear)", mean, "underwear pixels %.1f%%" % (100 * under.mean()))
    Image.open(os.path.join(paths.TEX_DIR, "Normals Unity - Godot", normal_name)).convert("RGB").resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, "skin_%s_normal.png" % sex), optimize=True)
    Image.open(os.path.join(paths.TEX_DIR, rough_name)).convert("L").resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "skin_%s_rough.png" % sex), optimize=True)


def multiplier(src, dst, size):
    a = np.asarray(Image.open(src).convert("RGB")).astype(np.float32) / 255.0
    lin = srgb2lin(a)
    lum = lin.mean(-1, keepdims=True)
    # neutral: keep brightness variation only, so the hair colour decides the hue
    v = np.clip(lum / lum.mean() / 2.0, 0, 1)
    img = Image.fromarray((np.repeat(v, 3, -1) * 255 + 0.5).astype(np.uint8)).resize((size, size), Image.LANCZOS)
    img.convert("L").save(dst, optimize=True)


skin("m", "T_Superhero_Male_Ligh.png", "T_Superhero_Male_Normal.png", "T_Superhero_Male_Roughness.png")
skin("f", "T_Superhero_Female_Light_BaseColor.png", "T_Superhero_Female_Normal.png", "T_Superhero_Female_Roughness.png")
Image.open(os.path.join(paths.TEX_DIR, "T_Eye_Brown.png")).convert("RGB").save(os.path.join(OUT, "eye_color.png"), optimize=True)
Image.open(os.path.join(paths.TEX_DIR, "Normals Unity - Godot", "T_Eye_Normal.png")).convert("RGB").save(os.path.join(OUT, "eye_normal.png"), optimize=True)
for i in (1, 2):
    multiplier(os.path.join(paths.HAIR_DIR, "T_Hair_%d_BaseColor.png" % i), os.path.join(OUT, "hair_%d_detail.png" % i), 1024)
    Image.open(os.path.join(paths.TEX_DIR, "Normals Unity - Godot", "T_Hair_%d_Normal.png" % i)).convert("RGB").resize((1024, 1024), Image.LANCZOS).save(os.path.join(OUT, "hair_%d_normal.png" % i), optimize=True)
for f in sorted(os.listdir(OUT)):
    print("%-26s %7d bytes" % (f, os.path.getsize(os.path.join(OUT, f))))
