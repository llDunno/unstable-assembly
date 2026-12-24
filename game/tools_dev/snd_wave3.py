"""Wave 3 sounds made from tones and noise: kill chime, dry fire, deny, snap and rotate ticks, physgun hum and strain, engines, horn,
doors, tyres, machine loops; plus the three reloads cut from the CC0 reload pack. Loops are built with whole cycles in the loop
length and with noise made in the frequency domain, so they are periodic by construction (seam measured by snd_table.py).
Run: python tools_dev/snd_wave3.py   (numpy and .tools/ffmpeg needed). Output: assets/sounds/*.wav and assets/sounds/voice/<name>/."""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import snd_lib as S

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "sounds")
VOICE = os.path.join(OUT, "voice")
SR = 22050
SRH = 32000


def rng(seed): return np.random.default_rng(seed)


def pk(x, db): return x * (10 ** (db / 20.0) / (np.max(np.abs(x)) or 1.0))


def circ_noise(n, sr, shape, seed):
    """Periodic noise: random phases, magnitude from shape(f) (a function of Hz)."""
    f = np.fft.rfftfreq(n, 1.0 / sr)
    mag = np.array([shape(v) for v in f])
    ph = rng(seed).uniform(0, 2 * np.pi, len(f))
    sp = mag * np.exp(1j * ph); sp[0] = 0
    return np.fft.irfft(sp, n)


def bp_shape(lo, hi, slope=2):
    return lambda f: 1.0 / (1.0 + (lo / max(f, 1e-3)) ** (2 * slope)) / (1.0 + (f / hi) ** (2 * slope))


def tone(t, f, ph=0.0): return np.sin(2 * np.pi * f * t + ph)


def env_exp(t, tau, t0=0.0): return np.where(t >= t0, np.exp(-(t - t0) / tau), 0.0)


def out(name, x, sr, sub=None, loop=False):
    """loop=True: the first sample is appended once more. Godot's importer sets the loop end to the last sample, which is then not played, so the
    loop runs exactly over the N whole samples of the periodic signal."""
    d = OUT if sub is None else os.path.join(VOICE, sub)
    os.makedirs(d, exist_ok=True)
    if loop: x = np.append(x, x[0])
    S.save(os.path.join(d, name + ".wav"), x, sr)


# ---- one-shots --------------------------------------------------------------------------------------------------
def kill(k):
    sr = SRH; n = int(sr * 0.42); t = np.arange(n) / sr
    base = [880.0, 987.8, 783.99][k]
    a = tone(t, base) * env_exp(t, 0.11) + 0.25 * tone(t, base * 2) * env_exp(t, 0.06)
    b = (tone(t, base * 1.5) * env_exp(t, 0.16, 0.075) + 0.25 * tone(t, base * 3) * env_exp(t, 0.07, 0.075)) * (t >= 0.075)
    thud = tone(t, 150) * env_exp(t, 0.04) * 0.6
    x = (a * 0.8 + b + thud) * (1 - np.exp(-t / 0.002))
    return S.fade(pk(x, -5.5), 0, int(sr * 0.05))


def dry(k):
    sr = SRH; n = int(sr * 0.12); t = np.arange(n) / sr
    r = rng(300 + k)
    click = S.bandpass(r.standard_normal(n), sr, 1200, 6000, 2) * env_exp(t, 0.004)
    tick = tone(t, [2300, 2600, 2000][k]) * env_exp(t, 0.003) * 0.6
    tock = tone(t, [310, 280, 340][k]) * env_exp(t, 0.022, 0.012) * 0.9
    return S.fade(pk(click + tick + tock, -9.0), 0, int(sr * 0.02))


def deny(k):
    sr = SRH; n = int(sr * 0.3); t = np.arange(n) / sr
    f1, f2 = [(330.0, 247.0), (349.2, 261.6)][k]
    def note(f, t0, dur):
        m = (t >= t0) & (t < t0 + dur)
        tri = (2 / np.pi) * np.arcsin(np.sin(2 * np.pi * f * (t - t0)))
        return np.where(m, tri * np.exp(-(t - t0) / 0.07) * (1 - np.exp(-(t - t0) / 0.003)), 0.0)
    x = note(f1, 0.0, 0.1) + note(f2, 0.09, 0.2)
    return S.fade(pk(S.lowpass(x, sr, 2500, 2), -9.5), 0, int(sr * 0.04))


def snap(k):
    sr = SRH; n = int(sr * 0.07); t = np.arange(n) / sr
    f = [1700, 2000, 2350][k]
    x = tone(t, f) * env_exp(t, 0.008) + 0.5 * tone(t, f * 2.01) * env_exp(t, 0.004) + 0.4 * S.highpass(rng(40 + k).standard_normal(n), sr, 3000, 2) * env_exp(t, 0.002)
    return S.fade(pk(x, -11.0), 0, int(sr * 0.015))


def rotate(k):
    sr = SRH; n = int(sr * 0.09); t = np.arange(n) / sr
    f = [220, 260, 300][k]
    x = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.5 * np.exp(-t / 0.02))) / sr) * env_exp(t, 0.025)
    x += 0.5 * S.bandpass(rng(60 + k).standard_normal(n), sr, 1500, 5000, 2) * env_exp(t, 0.003)
    return S.fade(pk(x, -9.0), 0, int(sr * 0.02))


def door(close_only, k):
    sr = SRH; n = int(sr * (0.5 if not close_only else 0.28)); t = np.arange(n) / sr
    r = rng(500 + k + (10 if close_only else 0))
    def thunk(t0, amp):
        m = np.clip(t - t0, 0, None)
        body = np.sin(2 * np.pi * np.cumsum(np.where(t >= t0, 95 - 40 * np.minimum(m / 0.06, 1), 0)) / sr) * env_exp(t, 0.05, t0)
        thump = S.bandpass(r.standard_normal(n), sr, 180, 1100, 2) * env_exp(t, 0.03, t0)
        latch = S.bandpass(r.standard_normal(n), sr, 2500, 7000, 2) * env_exp(t, 0.004, t0 + 0.012) * 0.45
        return amp * (body + 0.7 * thump + latch)
    x = thunk(0.0, 1.0) if close_only else thunk(0.0, 0.45) + thunk(0.27, 1.0)
    return S.fade(pk(x, -7.5), 0, int(sr * 0.05))


def horn(k):
    sr = SRH; n = int(sr * 1.0); t = np.arange(n) / sr
    f1, f2 = [(420.0, 525.0), (233.0, 294.0)][k]
    def sq(f): return sum(np.sin(2 * np.pi * f * h * t) / h for h in (1, 3, 5, 7, 9))
    x = (sq(f1) + sq(f2)) * (1 - np.exp(-t / 0.01)) * (0.9 + 0.1 * np.sin(2 * np.pi * 7 * t))
    x = S.lowpass(x, sr, 3200, 2)
    return S.fade(pk(x, -9.0), 0, int(sr * 0.06))


def horn_loop():
    """The driver's horn while the key is down: the same two-tone chord as horn_1 with no attack and no fade, whole cycles in one second
    (the 7 Hz tremolo too), so it loops without a seam and keeps sounding as long as the key is held."""
    sr = SRH; n = int(sr * 1.0); t = np.arange(n) / sr
    def sq(f): return sum(np.cos(2 * np.pi * f * h * t) / h for h in (1, 3, 5, 7, 9))   # cosines: the loop point is a crest, not the steepest slope
    x = (sq(420.0) + sq(525.0)) * (0.9 + 0.1 * np.sin(2 * np.pi * 7 * t))
    return pk(S.lowpass(x, sr, 3200, 2), -9.0)


def engine_start():
    sr = SR; n = int(sr * 1.3); t = np.arange(n) / sr
    crank = (t < 0.62)
    pulse = (0.5 + 0.5 * np.sin(2 * np.pi * 9.5 * t)) ** 2
    x = (tone(t, 62) + 0.6 * tone(t, 124) + 0.4 * S.lowpass(rng(7).standard_normal(n), sr, 600, 2)) * pulse * crank
    catch = t >= 0.6
    f = 52 + 70 * np.exp(-np.maximum(t - 0.6, 0) / 0.18)
    ph = np.cumsum(f) / sr * 2 * np.pi
    eng = sum(np.sin(h * ph) / h ** 1.1 for h in range(1, 14)) * catch * (1 - np.exp(-np.maximum(t - 0.6, 0) / 0.02)) * np.exp(-np.maximum(t - 0.95, 0) / 0.18)
    return S.fade(pk(S.lowpass(x * 0.8 + eng * 0.9, sr, 3500, 2), -8.0), 0, int(sr * 0.1))


def engine_stop():
    sr = SR; n = int(sr * 0.8); t = np.arange(n) / sr
    f = 55 * np.exp(-t / 0.25) + 12
    ph = np.cumsum(f) / sr * 2 * np.pi
    x = sum(np.sin(h * ph) / h ** 1.1 for h in range(1, 12)) * np.exp(-t / 0.22)
    x += 0.8 * tone(t, 70) * env_exp(t, 0.04, 0.5) + 0.3 * S.bandpass(rng(9).standard_normal(n), sr, 200, 900, 2) * env_exp(t, 0.03, 0.5)
    return S.fade(pk(S.lowpass(x, sr, 3000, 2), -9.0), 0, int(sr * 0.08))


# ---- loops --------------------------------------------------------------------------------------------------------
def harmonic_loop(T, f0, nh, slope, sub=0.3, noise_db=-16, noise_fc=500, am=0.0, seed=1, lp=3000, sr=SR, odd=1.0):
    """Engine-like periodic tone: harmonics of f0 (whole cycles in T), a half-order part for uneven firing, rumble noise."""
    n = int(sr * T); t = np.arange(n) / sr
    x = np.zeros(n)
    r = rng(seed)
    for h in range(1, nh + 1):
        a = h ** -slope * (odd if h % 2 == 0 else 1.0)
        x += a * np.sin(2 * np.pi * f0 * h * t + r.uniform(0, 6.28))
    x += sub * np.sin(2 * np.pi * f0 * 0.5 * t + 1.1) + sub * 0.5 * np.sin(2 * np.pi * f0 * 1.5 * t + 0.3)
    x = x / (np.max(np.abs(x)) or 1)
    nz = circ_noise(n, sr, bp_shape(30, noise_fc, 2), seed + 50); nz = nz / (np.max(np.abs(nz)) or 1)
    x = x + 10 ** (noise_db / 20.0) * nz * (1.0 + 0.5 * np.sin(2 * np.pi * (f0 / 2.0) * t))
    if am > 0: x = x * (1 + am * np.sin(2 * np.pi * (f0 / 2.0) * t + 0.5))
    x = np.fft.irfft(np.fft.rfft(x) / (1 + (np.fft.rfftfreq(n, 1.0 / sr) / lp) ** 4), n)   # periodic low pass
    return x


def hum(weight_free=True):
    sr = SR; T = 2.0; n = int(sr * T); t = np.arange(n) / sr
    x = tone(t, 110.0) + tone(t, 110.5, 0.9) * 0.9 + 0.35 * tone(t, 220.0, 0.4) + 0.2 * tone(t, 331.0, 1.3) + 0.08 * tone(t, 441.5, 2.0)
    x *= 1.0 + 0.06 * np.sin(2 * np.pi * 1.0 * t)
    sh = circ_noise(n, sr, bp_shape(2200, 5200, 2), 12); sh = sh / (np.max(np.abs(sh)) or 1)
    x += 0.07 * sh * (0.6 + 0.4 * np.sin(2 * np.pi * 110 * t))
    return pk(x, -9.0)


def strain():
    sr = SR; T = 2.0; n = int(sr * T); t = np.arange(n) / sr
    ph = 2 * np.pi * (190.0 * t + (3.0 / 6.0) * np.sin(2 * np.pi * 6.0 * t) * 6.0 / 6.0)
    saw = sum(np.sin(h * ph) / h for h in range(1, 14))
    nz = circ_noise(n, sr, bp_shape(900, 3800, 2), 13); nz = nz / (np.max(np.abs(nz)) or 1)
    x = saw * (0.7 + 0.3 * np.sin(2 * np.pi * 11.0 * t)) + 0.5 * nz * (0.5 + 0.5 * np.sin(2 * np.pi * 14.0 * t + 1.0))
    return pk(S.lowpass(x, sr, 4200, 2), -12.0)


def whine(T=2.0):
    sr = SR; n = int(sr * T); t = np.arange(n) / sr
    x = tone(t, 420.0) + 0.5 * tone(t, 840.0, 0.5) + 0.2 * tone(t, 1260.0, 1.0) + 0.18 * tone(t, 210.0, 2.0)
    x *= 1 + 0.04 * np.sin(2 * np.pi * 1.0 * t)
    nz = circ_noise(n, sr, bp_shape(1500, 6000, 2), 21); nz = nz / (np.max(np.abs(nz)) or 1)
    return pk(x + 0.08 * nz, -9.0)


def tyre_roll():
    sr = SR; T = 2.0; n = int(sr * T); t = np.arange(n) / sr
    a = circ_noise(n, sr, bp_shape(180, 1400, 2), 31); a = a / (np.max(np.abs(a)) or 1)
    g = circ_noise(n, sr, bp_shape(2500, 7000, 2), 32); g = g / (np.max(np.abs(g)) or 1)
    slow = 0.75 + 0.25 * circ_noise(n, sr, lambda f: 1.0 if 0 < f < 4 else 0.0, 33) / 3
    return pk((a + 0.25 * g) * slow, -12.0)


def mach_belt():
    sr = SR; T = 2.0; n = int(sr * T); t = np.arange(n) / sr
    low = circ_noise(n, sr, bp_shape(40, 260, 2), 41); low = low / (np.max(np.abs(low)) or 1)
    x = 0.6 * low + 0.12 * tone(t, 120.0)
    for i in range(8):   # a tick where the belt splice passes a roller, four per second
        tt = t - i * 0.25
        r = rng(70 + i)
        x += (0.45 + 0.1 * r.random()) * S.bandpass(r.standard_normal(n), sr, 700, 2600, 2) * np.where(tt >= 0, np.exp(-tt / 0.012), 0)
    return pk(x, -14.0)


def mach_press():
    sr = SR; T = 4.0; n = int(sr * T); t = np.arange(n) / sr
    whine_f = 150 + 110 * np.clip((t - 0.2) / 1.2, 0, 1) * (t < 1.6)
    x = 0.28 * np.sin(2 * np.pi * np.cumsum(whine_f) / sr) * ((t > 0.2) & (t < 1.6))
    thump = tone(t, 70.0) * env_exp(t, 0.09, 1.6) + 0.8 * S.bandpass(rng(8).standard_normal(n), sr, 120, 900, 2) * env_exp(t, 0.05, 1.6)
    hiss = circ_noise(n, sr, bp_shape(2500, 8000, 2), 9); hiss = hiss / (np.max(np.abs(hiss)) or 1)
    x += 0.9 * thump + 0.22 * hiss * ((t > 1.75) & (t < 2.6)) * np.exp(-np.maximum(t - 1.75, 0) / 0.35)
    x += 0.08 * tone(t, 100.0)
    # the pieces end well before the loop does: make the loop point silent-ish (zero crossing, level small)
    return pk(S.fade(x, int(sr * 0.002), int(sr * 0.002)), -12.0)


def mach_water():
    sr = SR; T = 3.0; n = int(sr * T)
    a = circ_noise(n, sr, lambda f: bp_shape(350, 4200, 1)(f) / max(f, 80.0) ** 0.3, 51); a = a / (np.max(np.abs(a)) or 1)
    sw = 0.7 + 0.3 * circ_noise(n, sr, lambda f: 1.0 if 0 < f < 7 else 0.0, 52) / 3
    b = circ_noise(n, sr, bp_shape(1200, 6000, 2), 53); b = b / (np.max(np.abs(b)) or 1)
    return pk(a * sw + 0.3 * b * (0.5 + 0.5 * sw), -14.0)


def mach_steam():
    sr = SR; T = 2.4; n = int(sr * T); t = np.arange(n) / sr
    h = circ_noise(n, sr, bp_shape(2800, 9000, 2), 61); h = h / (np.max(np.abs(h)) or 1)
    sw = 0.65 + 0.35 * np.sin(2 * np.pi * (1.0 / T) * t + 1.0)
    low = circ_noise(n, sr, bp_shape(60, 300, 2), 62); low = low / (np.max(np.abs(low)) or 1)
    return pk(h * sw + 0.25 * low, -15.0)


def mach_gen():
    return pk(harmonic_loop(1.0, 50.0, 16, 0.9, sub=0.15, noise_db=-12, noise_fc=400, seed=71, lp=1800, odd=0.6), -13.0)


def mach_drill():
    sr = SR; T = 1.5; n = int(sr * T); t = np.arange(n) / sr
    a = circ_noise(n, sr, bp_shape(500, 3200, 2), 81); a = a / (np.max(np.abs(a)) or 1)
    x = a * (0.55 + 0.45 * np.sin(2 * np.pi * 14.0 * t)) + 0.5 * tone(t, 84.0) * (0.6 + 0.4 * np.sin(2 * np.pi * 7.0 * t))
    return pk(x, -13.0)


# ---- reloads ------------------------------------------------------------------------------------------------------
def trim_gate(x, sr, thr_db=-42):
    e = np.abs(x); lim = np.max(e) * 10 ** (thr_db / 20)
    idx = np.where(e > lim)[0]
    return x[max(idx[0] - int(sr * 0.01), 0): idx[-1] + int(sr * 0.05)] if len(idx) else x


def reloads():
    srcs = {"reload": "gunreload1", "reload_rifle": "assaultriflereload1_0", "reload_shotgun": "shotguncock_0"}
    for name, f in srcs.items():
        x, sr = S.load(S.PACKS + "/snd_reload/" + f + ".wav", sr=SRH)
        x = S.highpass(x - np.mean(x), SRH, 70, 2); x = trim_gate(x, SRH)
        for k, (ratio, shelf) in enumerate([(1.0, 0.0), (0.96, 0.8), (1.045, -0.4)], 1):
            y = S.resample_pitch(x, ratio) if ratio != 1.0 else x.copy()
            y = y + S.lowpass(y, SRH, 400, 2) * shelf
            out("%s_%d" % (name, k), S.fade(pk(y, -8.0), 0, int(SRH * 0.05)), SRH, sub=name)


def main():
    for k in range(3):
        out("kill_%d" % (k + 1), kill(k), SRH)
        out("empty_%d" % (k + 1), dry(k), SRH, sub="empty")
        out("snap_%d" % (k + 1), snap(k), SRH)
    for k in range(2):
        out("deny_%d" % (k + 1), deny(k), SRH)
        out("horn_%d" % (k + 1), horn(k), SRH)
        out("door_open_%d" % (k + 1), door(False, k), SRH)
        out("door_shut_%d" % (k + 1), door(True, k), SRH)
    for k in (1, 2): out("rotate_%s" % "bc"[k - 1], rotate(k), SRH)
    out("engine_start", engine_start(), SR); out("engine_stop", engine_stop(), SR)
    out("horn_loop", horn_loop(), SRH, loop=True)
    out("physgun_hum", hum(), SR, loop=True); out("physgun_strain", strain(), SR, loop=True)
    # engines: a low layer (idle, rumble) and a high layer (revs, intake); the game pitches both by speed and fades one into the other
    out("engine_lo", pk(harmonic_loop(2.0, 44.0, 22, 1.15, sub=0.45, noise_db=-13, noise_fc=380, am=0.18, seed=101, lp=1500), -10.0), SR, loop=True)
    out("engine_hi", pk(harmonic_loop(2.0, 96.0, 30, 0.95, sub=0.25, noise_db=-18, noise_fc=1600, seed=102, lp=4200, odd=0.7), -10.0), SR, loop=True)
    out("engine_bike_lo", pk(harmonic_loop(2.0, 58.0, 24, 0.95, sub=0.7, noise_db=-14, noise_fc=700, am=0.3, seed=103, lp=2400), -10.0), SR, loop=True)
    out("engine_bike_hi", pk(harmonic_loop(2.0, 134.0, 30, 0.8, sub=0.3, noise_db=-20, noise_fc=2500, seed=104, lp=5500), -10.0), SR, loop=True)
    out("engine_whine", whine(), SR, loop=True)
    out("tyre_roll", tyre_roll(), SR, loop=True)
    for name, fn in [("mach_belt", mach_belt), ("mach_press", mach_press), ("mach_water", mach_water), ("mach_steam", mach_steam), ("mach_gen", mach_gen), ("mach_drill", mach_drill)]:
        out(name, fn(), SR, loop=True)
    reloads()
    print("wave 3 sounds written to", OUT)


if __name__ == "__main__":
    main()
