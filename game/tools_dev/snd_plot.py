"""Pictures of sounds for people who cannot listen: spectrograms and average spectra, drawn with Pillow only."""
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import snd_lib as S

COL = [(230, 90, 70), (240, 170, 50), (120, 200, 90), (70, 170, 230), (170, 110, 230), (230, 110, 190), (150, 150, 150), (60, 200, 190), (200, 200, 60), (240, 130, 130), (120, 120, 240)]


def spectrogram(x, sr, t_max, fmax=16000.0, w=420, h=200, n=512, floor_db=-75.0):
    hop = max(int(sr * t_max / w), 1)
    win = np.hanning(n)
    cols = []
    for i in range(w):
        a = i * hop
        seg = x[a:a + n]
        if len(seg) < n: seg = np.pad(seg, (0, n - len(seg)))
        cols.append(np.abs(np.fft.rfft(seg * win)))
    m = np.array(cols).T                      # freq x time
    f = np.fft.rfftfreq(n, 1.0 / sr)
    mag = 20 * np.log10(m / (np.abs(x).max() or 1.0) / (n / 4) + 1e-9)
    # log frequency axis 60 Hz .. fmax
    fs = np.geomspace(60.0, min(fmax, sr / 2.0 - 1), h)
    rows = np.stack([mag[np.searchsorted(f, v)] for v in fs])[::-1]
    v = np.clip((rows - floor_db) / -floor_db, 0, 1)
    r = (255 * np.clip(v * 2.2, 0, 1)).astype(np.uint8)
    g = (255 * np.clip(v * 2.2 - 0.8, 0, 1)).astype(np.uint8)
    b = (255 * np.clip(1.0 - np.abs(v - 0.35) * 3.0, 0, 1) * 0.6 + 255 * np.clip(v * 3 - 2, 0, 1)).astype(np.uint8)
    return Image.fromarray(np.stack([r, g, b], axis=2), "RGB")


def avg_spectrum(x, sr, n=2048, a=0, b=None):
    seg = x[a:b]
    if len(seg) < n: seg = np.pad(seg, (0, n - len(seg)))
    s = np.abs(np.fft.rfft(seg[:n] * np.hanning(n)))
    return np.fft.rfftfreq(n, 1.0 / sr), 20 * np.log10(s + 1e-9)


def third_octave(f, db, lo=63.0, hi=16000.0):
    """Level in dB per third-octave band (power sum)."""
    cs = lo * 2 ** (np.arange(0, np.log2(hi / lo) * 3 + 1) / 3.0)
    out = []
    for c in cs:
        m = (f >= c / 2 ** (1 / 6)) & (f < c * 2 ** (1 / 6))
        out.append(10 * np.log10(np.sum(10 ** (db[m] / 10)) + 1e-12) if m.any() else -120.0)
    return cs, np.array(out)


def spectra_plot(items, path, w=900, h=420, title=""):
    """items: [(label, x, sr)]. Third-octave spectra of the first 60 ms (the crack) on a log frequency axis, each normalised so the plot
    shows the shape. Returns the image."""
    img = Image.new("RGB", (w, h), (24, 26, 30)); d = ImageDraw.Draw(img)
    L, R, T, B = 52, 16, 36, 44
    d.text((L, 10), title, fill=(230, 230, 230))
    d.rectangle([L, T, w - R, h - B], outline=(70, 74, 82))
    cs, _ = third_octave(*avg_spectrum(np.zeros(2048) + 1e-9, 44100))
    for fr in [100, 200, 500, 1000, 2000, 5000, 10000]:
        xpos = L + (np.log(fr / 63.0) / np.log(16000 / 63.0)) * (w - L - R)
        d.line([xpos, T, xpos, h - B], fill=(48, 52, 60)); d.text((xpos - 12, h - B + 6), "%g" % fr if fr < 1000 else "%gk" % (fr / 1000), fill=(160, 160, 160))
    for i, (label, x, sr) in enumerate(items):
        n = 2048
        f, db = avg_spectrum(x, sr, n, 0, n)
        cs, lv = third_octave(f, db, 63.0, min(16000.0, sr / 2.2))
        lv = lv - lv.max()
        pts = [(L + (np.log(c / 63.0) / np.log(16000 / 63.0)) * (w - L - R), T + (1 - np.clip((v + 50.0) / 50.0, 0, 1)) * (h - B - T)) for c, v in zip(cs, lv)]
        col = COL[i % len(COL)]
        d.line(pts, fill=col, width=2)
        d.rectangle([L + 6 + 110 * (i % 7), h - 22 + 11 * (i // 7), L + 14 + 110 * (i % 7), h - 22 + 8 + 11 * (i // 7)], fill=col)
        d.text((L + 18 + 110 * (i % 7), h - 24 + 11 * (i // 7)), label, fill=(220, 220, 220))
    d.text((6, T), "0 dB", fill=(150, 150, 150)); d.text((4, h - B - 10), "-50", fill=(150, 150, 150))
    img.save(path)
    return img


def envelope_plot(items, path, t_max=0.6, w=900, h=300, title=""):
    img = Image.new("RGB", (w, h), (24, 26, 30)); d = ImageDraw.Draw(img)
    L, R, T, B = 52, 16, 30, 40
    d.text((L, 8), title, fill=(230, 230, 230)); d.rectangle([L, T, w - R, h - B], outline=(70, 74, 82))
    for db in [0, -10, -20, -30, -40, -50]:
        y = T + (-db / 60.0) * (h - B - T); d.line([L, y, w - R, y], fill=(44, 48, 56)); d.text((8, y - 5), str(db), fill=(150, 150, 150))
    for t in np.arange(0, t_max + 1e-6, 0.1):
        xx = L + t / t_max * (w - L - R); d.text((xx - 8, h - B + 4), "%.1fs" % t, fill=(150, 150, 150))
    for i, (label, x, sr) in enumerate(items):
        win = int(sr * 0.004); n = min(len(x) // win, int(t_max * sr / win))
        e = np.sqrt(np.mean(x[:n * win].reshape(n, win) ** 2, axis=1)) + 1e-9
        db = 20 * np.log10(e)   # absolute dBFS
        pts = [(L + (k * win / sr) / t_max * (w - L - R), T + np.clip(-db[k] / 60.0, 0, 1) * (h - B - T)) for k in range(n)]
        d.line(pts, fill=COL[i % len(COL)], width=2)
        d.text((L + 8 + 110 * (i % 7), h - 22 + 11 * (i // 7) - 2), label, fill=COL[i % len(COL)])
    img.save(path)
    return img
