"""Wave 3 gun voices: cuts single shots out of the CC0 firearm recordings (.tools/dl/packs/snd_firearms, not in git), shapes each
gun class so that a pistol, a submachine gun and a rifle sound different by ear, and writes near and far layers, three takes each,
into assets/sounds/voice/<voice>/. Launcher, grenade throw and the three melee swings are made from noise and tones.
Run: python tools_dev/snd_guns.py   (needs numpy and .tools/ffmpeg). Real gun names stay out of the game: files are numbered."""
import glob, os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import snd_lib as S

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sounds", "voice")
LIB = S.PACKS + "/snd_firearms/x/Prepared SFX Library/"
SR = 32000     # near layer
SR_FAR = 16000  # far layer: dull and long, half the size
rng = np.random.default_rng(7)
_cache = {}


def src(_folder, name):
    """A recording by its code (the files are named like X_39P.wav and sorted in folders by gun; only the code is used here)."""
    if name not in _cache:
        hit = glob.glob(LIB + "*/" + name + ".wav")
        _cache[name] = S.load(hit[0], sr=44100)[0]
    return _cache[name]


def shots(x, sr=44100, gap=0.35, thr=0.3):
    """Sample index of the start of every loud shot (the crack), found on a 2 ms peak envelope."""
    w = int(sr * 0.002); n = len(x) // w
    e = np.max(np.abs(x[:n * w]).reshape(n, w), axis=1)
    out = []; last = -1e9; t = e.max() * thr
    for i in range(1, n):
        if e[i] > t and e[i - 1] <= t and (i - last) * w / sr > gap:
            a = i
            while a > 0 and e[a - 1] > e[i] * 0.08 and (i - a) < 12: a -= 1   # the foot of the rise
            out.append(max(a * w - int(sr * 0.003), 0)); last = i
    return out


def cut(x, start, length, sr=44100):
    return x[start:start + int(length * sr)].copy()


def shape(x, sr, hp, lp, length, tail_tau, ratio=1.0):
    """Highpass, lowpass, pitch (ratio > 1 higher and shorter), cut to `length`, force the tail down with an exponential and a fade."""
    x = S.highpass(x - np.mean(x), sr, hp, 2)
    x = S.lowpass(x, sr, lp, 2)
    if ratio != 1.0: x = S.resample_pitch(x, ratio)
    x = x[:int(length * sr)]
    t = np.arange(len(x)) / sr
    x = x * np.exp(-np.maximum(t - 0.02, 0) / tail_tau)
    return S.fade(x, 0, int(sr * min(0.03, length * 0.2)))


def norm(x, peak_db):
    p = np.max(np.abs(x)) or 1.0
    return x * (10 ** (peak_db / 20.0) / p)


def write(voice, name, x, sr):
    d = os.path.join(OUT, voice); os.makedirs(d, exist_ok=True)
    S.save(os.path.join(d, name + ".wav"), x, sr)


def to(x, sr_from, sr_to):
    return S.to_sr(S.lowpass(x, sr_from, sr_to * 0.45, 4) if sr_to < sr_from else x, sr_from, sr_to)


def body(x, sr, level_db, tau, lo, hi, seed, delay=0.004):
    """A synthetic body under the crack (the recordings are gated right after it): band noise with its own decay, the part that tells
    a pistol from a rifle from a shotgun by ear. Level is relative to the crack's peak."""
    n = len(x); t = np.arange(n) / sr
    b = S.bandpass(noise(n, seed), sr, lo, hi, 2) * np.exp(-np.maximum(t - delay, 0) / tau) * (t >= delay)
    b = b * (np.max(np.abs(x)) / (np.max(np.abs(b)) or 1.0)) * 10 ** (level_db / 20.0)
    return x + b


def gun(voice, picks, hp, lp, near_len, tau, peak, ratio=1.0, far=None, far_db=-16.0, far_len=1.1, far_lp=1500.0, boost=None, bod=None):
    """picks: [(folder, near file, shot index, mid-distance file, shot index)] three takes."""
    for k, (fo, nf, ni, fo2, mf, mi) in enumerate(picks, 1):
        xn = src(fo, nf); st = shots(xn)
        a = cut(xn, st[min(ni, len(st) - 1)], 0.9)
        a = shape(a, 44100, hp, lp, near_len, tau, ratio)
        if boost: a = boost(a, 44100)
        if bod: a = body(a, 44100, *bod, seed=100 + k)
        a = to(norm(a, peak), 44100, SR)
        write(voice, "%s_%d" % (voice, k), a, SR)
        xm = src(fo2, mf); sm = shots(xm)
        b = cut(xm, sm[min(mi, len(sm) - 1)], far_len + 0.2)
        b = S.lowpass(S.highpass(b - np.mean(b), 44100, 60, 2), 44100, far_lp, 2)
        b = b[:int(far_len * 44100)] * np.exp(-np.arange(min(len(b), int(far_len * 44100))) / 44100 / (far_len * 0.45))
        b = S.fade(b, int(44100 * 0.006), int(44100 * 0.15))
        b = to(norm(b, peak + far_db), 44100, SR_FAR)
        write(voice, "%s_far_%d" % (voice, k), b, SR_FAR)


def low_shelf(gain_db, fc):
    def f(x, sr):
        return x + S.lowpass(x, sr, fc, 2) * (10 ** (gain_db / 20.0) - 1.0)
    return f


def presence(gain_db, lo, hi):
    def f(x, sr):
        return x + S.bandpass(x, sr, lo, hi, 2) * (10 ** (gain_db / 20.0) - 1.0)
    return f


def chain(*fs):
    def f(x, sr):
        for g in fs: x = g(x, sr)
        return x
    return f


def noise(n, seed):
    return np.random.default_rng(seed).standard_normal(n)


def whoosh(sr, length, lo, hi, peak_t, seed, width=0.45, thump=0.0):
    n = int(sr * length); t = np.arange(n) / sr
    env = np.exp(-0.5 * ((t - peak_t * length) / (width * length * 0.5)) ** 2)
    x = S.bandpass(noise(n, seed), sr, lo, hi, 2) * env
    x *= 1.0 + 0.25 * np.sin(2 * np.pi * (6 + seed % 5) * t)
    if thump > 0: x += thump * np.sin(2 * np.pi * 70 * t) * np.exp(-t / 0.07) * (t > peak_t * length * 0.7)
    return S.fade(x, int(sr * 0.01), int(sr * 0.04))


def launcher(seed):
    sr = SR; n = int(sr * 0.9); t = np.arange(n) / sr
    f = 38 + 70 * np.exp(-t / 0.07) * (1.0 + 0.1 * (seed % 3 - 1))
    body = np.sin(2 * np.pi * np.cumsum(f) / sr) * np.exp(-t / 0.16)
    burst = S.lowpass(noise(n, seed), sr, 900, 2) * np.exp(-t / 0.09)
    pop = S.highpass(noise(n, seed + 9), sr, 1500, 2) * np.exp(-t / 0.012) * 0.5
    tube = S.bandpass(noise(n, seed + 3), sr, 300, 1400, 2) * np.exp(-t / 0.28) * 0.35 * (1 - np.exp(-t / 0.03))
    x = body * 1.0 + burst * 0.8 + pop + tube
    return S.fade(x, 0, int(sr * 0.1))


def far_rumble(sr, length, seed, fc):
    n = int(sr * length); t = np.arange(n) / sr
    x = S.lowpass(noise(n, seed), sr, fc, 3) * np.exp(-t / (length * 0.4)) * (1 - np.exp(-t / 0.04))
    return S.fade(x, 0, int(sr * 0.15))


def main():
    # pistol: three different 9 mm and .45 shots; sharp crack, almost no body, short
    gun("blaster", [("", "X_39P", 0, "", "X_31P", 0), ("", "A_42P", 0, "", "A_34P", 0), ("", "F_47P", 0, "", "F_41P", 0)],
        hp=220, lp=11000, near_len=0.26, tau=0.07, peak=-5.5, far_db=-17, far_len=0.8, far_lp=1700, boost=presence(4.0, 2000, 5000), bod=(-13, 0.045, 250, 1800))
    # repeater: a carbine, mid body, a little lower and rounder than the pistol
    gun("repeater", [("", "U_14P", 0, "", "U_19P", 0), ("", "I_22P", 0, "", "I_17P", 0), ("", "L_23P", 0, "", "L_17P", 0)],
        hp=140, lp=7500, near_len=0.22, tau=0.055, peak=-6.0, ratio=0.97, far_db=-17, far_len=0.7, far_lp=1500, boost=low_shelf(3.0, 500), bod=(-11, 0.07, 150, 1200))
    # SMG: thin and tight, high pitched snaps; short so that 13 shots a second stay separate
    gun("smg", [("", "G_31P", 0, "", "G_20P", 0), ("", "P_30P", 0, "", "P_16P", 0), ("", "P_32P", 0, "", "P_18P", 0)],
        hp=750, lp=11000, near_len=0.14, tau=0.035, peak=-8.5, ratio=1.18, far_db=-19, far_len=0.45, far_lp=1800, bod=(-24, 0.02, 800, 5000))
    # rifle: full, a low thump under a hard crack, a longer tail
    gun("rifle", [("", "C_28P", 0, "", "C_31P", 0), ("", "D_32P", 0, "", "D_24P", 0), ("", "C_28P", 2, "", "C_34P", 0)],
        hp=45, lp=8500, near_len=0.32, tau=0.09, peak=-3.5, ratio=0.93, far_db=-14, far_len=1.3, far_lp=1300, boost=low_shelf(5.0, 300), bod=(-10, 0.09, 70, 900))
    # marksman: a bolt rifle, big boom and a long ringing tail
    gun("sniper", [("", "M_21P", 0, "", "M_26P", 0), ("", "W_29P", 0, "", "W_24P", 0), ("", "T_27P", 0, "", "T_17P", 0)],
        hp=35, lp=9000, near_len=0.8, tau=0.2, peak=-2.5, ratio=0.9, far_db=-13, far_len=2.0, far_lp=1100, boost=low_shelf(5.0, 250), bod=(-5, 0.26, 50, 600))
    # shotgun: wide, low and heavy
    gun("shotgun", [("", "K_22P", 0, "", "K_17P", 0), ("", "O_21P", 0, "", "O_17P", 0), ("", "N_30P", 0, "", "N_26P", 0)],
        hp=40, lp=7000, near_len=0.55, tau=0.14, peak=-2.5, ratio=0.9, far_db=-13, far_len=1.4, far_lp=1000, boost=low_shelf(6.0, 220), bod=(-5, 0.17, 45, 450))
    # launcher: a thump out of a tube, no crack
    for k in range(1, 4):
        a = norm(launcher(10 * k), -3.0); write("launcher", "launcher_%d" % k, a, SR)
        write("launcher", "launcher_far_%d" % k, norm(far_rumble(SR_FAR, 1.3, 40 + k, 260), -17.0), SR_FAR)
    # grenade throw: an arm whoosh (no far layer)
    for k in range(1, 4):
        write("throw", "throw_%d" % k, norm(whoosh(SR, 0.34, 500 + 80 * k, 3200, 0.55, 20 + k, thump=0.0), -8.0), SR)
    # melee swings: knife thin and fast, bat mid, axe heavy with a low push
    for k in range(1, 4):
        write("swing_knife", "swing_knife_%d" % k, norm(whoosh(SR, 0.2, 1800, 7500, 0.5, 30 + k, 0.55), -10.0), SR)
        write("swing_bat", "swing_bat_%d" % k, norm(whoosh(SR, 0.3, 700, 3500, 0.55, 50 + k, 0.5), -8.5), SR)
        write("swing_axe", "swing_axe_%d" % k, norm(whoosh(SR, 0.42, 250, 2200, 0.6, 70 + k, 0.5, thump=0.35), -7.0), SR)
    print("voices written to", OUT)


if __name__ == "__main__":
    main()
