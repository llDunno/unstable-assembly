"""Original 60 second music bed for the Unstable Assembly trailer, synthesised from nothing.

Run from anywhere:   python game/tools_dev/gen_trailer_music.py
Needs only Python and numpy (Pillow is used for the spectrogram picture if present).
Writes into <repo>/trailer_out/ :
    music.wav              48 kHz stereo, 24 bit PCM, exactly 60.000 s
    music_cues.json        every hit / section time, for the edit script
    music_report.txt       numbers: loudness, bands, key and chord check, hit check
    music_spectrogram.png  spectrogram with loudness curve and cut grid
Add --no-analysis to skip the report and the picture.

Musical plan: 120 BPM, 4/4, 30 bars (beat 0.5 s, bar 2.0 s). Key A minor.
Bars 1-16: Am F C E (x4, the E major keeps the minor tonic clear).  Bars 17-24: F G Am E (x2).  Bar 25: Am.  Bars 26-29: F G E E.
Final chord: Am(add9), with one low resonant A under it.  Fully deterministic (fixed seed).
"""
import json
import math
import os
import sys
import wave

import numpy as np

SR = 48000
DUR = 60
N = SR * DUR
BEAT = 0.5
BAR = 2.0
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
OUT = os.path.join(ROOT, "trailer_out")
rng = np.random.default_rng(20260514)

# --- cut grid from the sound plan (seconds) -----------------------------------------------
CUTS = [0.0, 2.0, 4.0, 5.5, 8.0, 10.5, 12.5, 14.5, 17.5, 20.0, 23.5, 26.0, 28.5, 32.0, 34.5, 37.0,
        38.5, 41.5, 44.0, 47.0, 48.5, 50.0, 52.0, 53.5, 55.0, 57.0]
D_CUTS = [32.0, 34.5, 37.0, 38.5, 41.5, 44.0, 47.0, 48.5]
SILENCE = (46.5, 47.0)
STOP = 57.0
SECTIONS = [(0, 8, "A intro"), (8, 20, "B groove"), (20, 32, "C machines"), (32, 50, "D peak"),
            (50, 57, "E tension"), (57, 60, "F end")]

# --- harmony ---------------------------------------------------------------------------------
CH = {
    "Am": dict(root=33, pad=[52, 57, 60, 64], pcs={9, 0, 4}),
    "F": dict(root=41, pad=[53, 57, 60, 65], pcs={5, 9, 0}),
    "C": dict(root=36, pad=[52, 55, 60, 64], pcs={0, 4, 7}),
    "G": dict(root=43, pad=[50, 55, 59, 62], pcs={7, 11, 2}),
    "E": dict(root=40, pad=[52, 56, 59, 64], pcs={4, 8, 11}),
}
BAR_CHORDS = (["Am", "F", "C", "E"] * 4 + ["F", "G", "Am", "E"] * 2 + ["Am", "F", "G", "E", "E"])
assert len(BAR_CHORDS) == 29
FINAL_PAD = [45, 52, 57, 60, 64, 71]          # Am(add9)
FINAL_PCS = {9, 0, 4, 11}


def chord_at(t):
    return BAR_CHORDS[min(int(t // BAR), len(BAR_CHORDS) - 1)]


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12.0)


def ix(t):
    return int(round(t * SR))


cues = []


def cue(t, kind, desc):
    cues.append(dict(t=round(float(t), 4), kind=kind, desc=desc))


# --- buses -----------------------------------------------------------------------------------
class Bus:
    def __init__(self):
        self.a = np.zeros((N, 2))

    def put(self, t, sig, pan=0.0, gain=1.0):
        i = ix(t)
        if i >= N or i < 0:
            return
        sig = np.asarray(sig)
        n = min(len(sig), N - i)
        if sig.ndim == 1:
            th = (pan + 1) * math.pi / 4
            self.a[i:i + n, 0] += sig[:n] * gain * math.cos(th)
            self.a[i:i + n, 1] += sig[:n] * gain * math.sin(th)
        else:
            self.a[i:i + n] += sig[:n] * gain


def tt(sec):
    return np.arange(int(round(sec * SR))) / SR


def fft_filter(x, lo=None, hi=None, order=4):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if lo:
        g = g / np.sqrt(1 + (lo / np.maximum(f, 1e-9)) ** (2 * order))
    if hi:
        g = g / np.sqrt(1 + (f / hi) ** (2 * order))
    y = np.fft.irfft(X * g, len(x))
    return y / np.sqrt(np.mean(y ** 2))


POOL_LEN = SR * 4
_w = rng.standard_normal(POOL_LEN)
POOL_HAT = fft_filter(_w, lo=7000)
POOL_SNR = fft_filter(rng.standard_normal(POOL_LEN), lo=2200, hi=9000)
POOL_CRASH = fft_filter(rng.standard_normal(POOL_LEN), lo=3000, hi=14000)
POOL_AIR = fft_filter(rng.standard_normal(POOL_LEN), lo=2500)


def take(pool, n):
    if n >= len(pool) - 1:
        pool = np.tile(pool, n // len(pool) + 2)
    o = int(rng.integers(0, len(pool) - n))
    return pool[o:o + n].copy()


# --- instruments -----------------------------------------------------------------------------
def supersaw(f, dur, fc, att=0.3, rel=0.4, det=(-10, 0, 10), decay=0.0, seed=0):
    """Detuned band-limited saws built from harmonics with a soft low-pass at fc (no aliasing)."""
    n = int(round(dur * SR))
    t = np.arange(n) / SR
    r = np.random.default_rng(seed + int(f * 10))
    out = np.zeros((n, 2))
    pans = {0: (0.95, 0.3), 1: (0.7, 0.7), 2: (0.3, 0.95)}
    for vi, d in enumerate(det):
        ff = f * 2 ** (d / 1200.0)
        hmax = int(min(4 * fc / ff, 16000 / ff))
        hmax = max(hmax, 2)
        sig = np.zeros(n)
        for h in range(1, hmax + 1):
            w = 1.0 / h / math.sqrt(1 + (h * ff / fc) ** 4)
            sig += w * np.sin(2 * np.pi * h * ff * t + r.uniform(0, 2 * np.pi))
        if len(det) == 1:
            pl, pr = 0.7, 0.7
        else:
            pl, pr = pans[min(vi * 2 // max(len(det) - 1, 1), 2)]
        out[:, 0] += sig * pl
        out[:, 1] += sig * pr
    out /= len(det)
    a = np.minimum(1.0, t / att)
    a = a * a * (3 - 2 * a)
    rl = np.minimum(1.0, (dur - t) / rel)
    rl = np.clip(rl, 0, 1)
    env = a * rl * (np.exp(-t * decay) if decay else 1.0)
    return out * env[:, None]


def pluck(f, dur=1.4, bright=1.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for det, g in ((1.0, 1.0), (1.0028, 0.6)):
        for h in range(1, 13):
            fh = f * det * h * math.sqrt(1 + 0.0002 * h * h)
            if fh > 7000:
                break
            amp = g / h ** 1.15 * bright ** (h - 1)
            out += amp * np.sin(2 * np.pi * fh * t + 0.7 * h) * np.exp(-t * (1.6 + 1.1 * h))
    out *= np.minimum(1.0, t / 0.0025)
    click = take(POOL_SNR, n) * np.exp(-t * 400) * 0.05
    out = (out + click) * np.clip((dur - t) / 0.05, 0, 1)
    return out / 2.2


def bass_note(f, dur, rel=0.04):
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * f * t) + 0.38 * np.sin(4 * np.pi * f * t + 0.5) + 0.2 * np.sin(6 * np.pi * f * t + 1.0) \
        + 0.08 * np.sin(8 * np.pi * f * t)
    x = np.tanh(1.5 * x) * 0.8
    env = np.minimum(1.0, t / 0.006) * np.clip((dur - t) / rel, 0, 1) * (0.55 + 0.45 * np.exp(-t * 5))
    return x * env


def kick(vel=1.0):
    n = int(0.45 * SR)
    t = np.arange(n) / SR
    ph = 2 * np.pi * (55 * t + 70 * 0.03 * (1 - np.exp(-t / 0.03)))   # settles on A1
    body = np.sin(ph) * np.exp(-t / 0.16)
    click = take(POOL_SNR, n) * np.exp(-t * 700) * 0.18
    x = np.tanh(1.7 * body) * 0.9 + click
    x *= np.minimum(1.0, t / 0.0008) * np.clip((0.45 - t) / 0.03, 0, 1)
    return x * vel


def snare(vel=1.0):
    n = int(0.32 * SR)
    t = np.arange(n) / SR
    noise = take(POOL_SNR, n) * np.exp(-t * 22) * 0.45
    f = 175 + 60 * np.exp(-t * 60)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 32) * 0.55
    x = (noise + body) * np.minimum(1.0, t / 0.0008) * np.clip((0.32 - t) / 0.03, 0, 1)
    return x * vel


def hat(vel=1.0, open_=False):
    n = int((0.28 if open_ else 0.07) * SR)
    t = np.arange(n) / SR
    x = take(POOL_HAT, n) * np.exp(-t * (14 if open_ else 85)) * np.minimum(1.0, t / 0.0006)
    x *= np.clip((n / SR - t) / 0.01, 0, 1)
    return x * vel * 0.085


def boom(size):
    dur = 0.5 + 2.2 * size
    n = int(dur * SR)
    t = np.arange(n) / SR
    ph = 2 * np.pi * (55 * t + 55 * 0.12 * (1 - np.exp(-t / 0.12)))   # settles on A1
    x = np.sin(ph) * np.exp(-t / (0.12 + 0.6 * size))
    x += 0.35 * np.sin(2 * ph) * np.exp(-t / 0.08)
    x = np.tanh(1.4 * x)
    x *= np.minimum(1.0, t / 0.001) * np.clip((dur - t) / 0.05, 0, 1)
    return x


def crash(size):
    dur = 0.6 + 1.6 * size
    n = int(dur * SR)
    t = np.arange(n) / SR
    env = np.minimum(1.0, t / 0.002) * np.exp(-t * (7.0 / (0.6 + size))) * np.clip((dur - t) / 0.05, 0, 1)
    return np.stack([take(POOL_CRASH, n) * env, take(POOL_CRASH, n) * env], axis=1)


def riser(bus, t0, t1, gain, sweep=True):
    n = ix(t1) - ix(t0)
    t = np.arange(n) / SR
    p = t / (t1 - t0)
    x = np.stack([take(POOL_AIR, n), take(POOL_AIR, n)], axis=1) * (p ** 2.6)[:, None] * 0.5
    if sweep:
        ph = 2 * np.pi * np.cumsum(2500 * 2 ** (p * 1.6)) / SR
        x += (np.sin(ph) * p ** 3 * 0.25)[:, None]
    x *= np.minimum(1.0, (t1 - t0 - t) / 0.004)[:, None]
    bus.put(t0, x, gain=gain)


# --- the mix ---------------------------------------------------------------------------------
B_kick, B_bass, B_pad, B_pluck, B_seq = Bus(), Bus(), Bus(), Bus(), Bus()
B_hat, B_snr, B_fx, B_stab = Bus(), Bus(), Bus(), Bus()
kick_times = []


def add_kick(t, vel):
    B_kick.put(t, kick(vel), gain=0.95)
    kick_times.append((t, vel))


def stab(t, strength=1.0, tick=False):
    ch = CH[chord_at(t)]
    notes = ch["pad"]
    dur = 0.25 if tick else 0.55
    fc = 1300 if tick else 2100
    for m in notes:
        s = supersaw(mtof(m), dur, fc, att=0.003, rel=0.12 if tick else 0.25, det=(-7, 7),
                     decay=14 if tick else 8, seed=int(t * 10))
        B_stab.put(t, s, gain=0.30 * strength)
    B_stab.put(t, np.sin(2 * np.pi * mtof(ch["root"]) * tt(0.3)) * np.exp(-tt(0.3) * 12), gain=0.5 * strength)


def impact(t, size, crash_=True, stab_=True, desc="impact"):
    B_fx.put(t, boom(size), gain=0.75 * min(1.0, 0.4 + size))
    if crash_:
        B_fx.put(t, crash(size), gain=0.32 * size)
    if stab_:
        stab(t, 0.5 + 0.7 * size)
    cue(t, "impact", "%s (size %.2f)" % (desc, size))


def bar_chord_idx(t):
    return min(int(t // BAR), 28)


# ---- pads ----
def fc_pad(t):
    return float(np.interp(t, [0, 8, 20, 31.9, 32, 50, 50.1, 57], [560, 720, 820, 980, 1700, 1700, 1100, 3400]))


def gain_pad(t):
    return float(np.interp(t, [0, 8, 20, 32, 50, 57], [0.62, 0.62, 0.55, 0.62, 0.62, 0.8]))


for b in range(29):
    t0 = b * BAR
    ch = CH[BAR_CHORDS[b]]
    att = 0.55 if b < 4 else 0.25
    for k, m in enumerate(ch["pad"]):
        s = supersaw(mtof(m), BAR + 0.55, fc_pad(t0), att=att, rel=0.55, seed=b * 7 + k)
        B_pad.put(t0, s, gain=gain_pad(t0) * 0.20)

# ---- plucked motif (one 4-bar phrase, A minor) ----
PHRASE = [(0, 57, .8), (1.5, 64, .6), (2, 69, 1.0),
          (4, 60, .6), (5.5, 65, .6), (6.5, 69, .7),
          (8, 64, .9), (9.5, 67, .6), (10.5, 72, .7),
          (12, 64, .6), (13.5, 68, .6), (14.5, 71, .7), (15.5, 68, .4)]   # last bar over E: E G# B G#


def play_phrase(t0, shift, vel, max_beat=99, double=0):
    for bt, m, v in PHRASE:
        if bt >= max_beat:
            continue
        t = t0 + bt * BEAT
        B_pluck.put(t, pluck(mtof(m + shift)), pan=0.1, gain=0.55 * vel * v)
        if double:
            B_pluck.put(t, pluck(mtof(m + shift + double), 0.9), pan=-0.3, gain=0.22 * vel * v)


play_phrase(0.0, 0, 0.8)                          # intro: the motif as written
play_phrase(8.0, 12, 0.9)                         # B: the motif rises an octave
play_phrase(16.0, 12, 1.0, max_beat=8, double=12)  # B: answered in octaves
cue(1.0, "accent", "A4 pluck + kick: physgun release")
cue(4.0, "accent", "E4 pluck + boom + crash cymbal: crash")

# C: sparse chord-tone plucks (the sequencer carries the music here)
for b in range(10, 16):
    ch = CH[BAR_CHORDS[b]]
    top = ch["pad"][-1] + 12
    B_pluck.put(b * BAR, pluck(mtof(top), 1.0), pan=0.25, gain=0.30)
    B_pluck.put(b * BAR + 1.25, pluck(mtof(ch["pad"][2] + 12), 0.8), pan=-0.25, gain=0.22)

# D and E: eighth-note chord-tone hook, rising velocity in E
for b in range(16, 29):
    ch = CH[BAR_CHORDS[b]]
    order = [3, 2, 1, 2, 3, 2, 1, 2]
    for i in range(8):
        t = b * BAR + i * 0.25
        if t >= STOP:
            break
        v = 1.0 if i in (0, 4) else 0.55
        if b >= 25:
            v *= float(np.interp(t, [50, 57], [0.8, 1.35]))
        B_pluck.put(t, pluck(mtof(ch["pad"][order[i]] + 12), 0.5, 0.9), pan=(-0.4 if i % 2 else 0.4), gain=0.30 * v)

# ---- sequencer line (sixteenths, short saw) ----
SEQ_PAT = [0, 2, 1, 2, 3, 2, 1, 2, 0, 2, 1, 2, 3, 2, 1, 3]


def seq_fc(t):
    return float(np.interp(t, [20, 32, 49.9, 50, 57], [750, 1100, 1900, 1100, 3600]))


for b in range(10, 29):
    ch = CH[BAR_CHORDS[b]]
    half = b in (14, 15)
    for s in range(16):
        t = b * BAR + s * 0.125
        if t >= STOP:
            break
        if half and s % 2:
            continue
        m = ch["pad"][SEQ_PAT[s] % 4] - (12 if s % 8 == 0 else 0)
        v = (1.0 if s % 4 == 0 else 0.5) * (0.6 if half else 1.0)
        x = supersaw(mtof(m), 0.2, seq_fc(t), att=0.002, rel=0.04, det=(0,), decay=16, seed=s)
        B_seq.put(t, x, pan=(0.35 if (s // 2) % 2 else -0.35), gain=0.26 * v * (1.15 if b >= 16 else 1.0))

# ---- bass ----
BASS_B = [(0, 1.5, 0, 1.0), (2, 0.5, 0, 0.8), (2.5, 0.5, 0, 0.7), (3.5, 0.5, 0, 0.8)]
BASS_C = [(0, 1.0, 0, 1.0), (1.5, 0.5, 0, 0.7), (2.5, 0.5, 0, 0.8), (3.0, 0.4, 0, 0.6), (3.5, 0.4, 12, 0.45)]
BASS_HALF = [(0, 1.8, 0, 1.0), (2, 1.8, 0, 0.9)]
BASS_D = [(i * 0.5, 0.42, 12 if i % 2 else 0, 0.5 if i % 2 else 1.0) for i in range(8)]
BASS_E = [(i * 0.5, 0.45, 0, 0.75 + 0.03 * i) for i in range(8)]
for b in range(4, 29):
    ch = CH[BAR_CHORDS[b]]
    if b < 10:
        pat = BASS_B
    elif b in (14, 15):
        pat = BASS_HALF
    elif b < 16:
        pat = BASS_C
    elif b < 25:
        pat = BASS_D
    else:
        pat = BASS_E
    for bt, dur_b, oct_, v in pat:
        t = b * BAR + bt * BEAT
        if t >= STOP:
            continue
        B_bass.put(t, bass_note(mtof(ch["root"] + oct_), dur_b * BEAT * 0.92), gain=0.62 * v)

# ---- drums ----
for bar in range(29):
    for step in range(16):
        t = bar * BAR + step * 0.125
        beat = step // 4
        sub = step % 4          # 0 on the beat, 2 on the "and"
        if t >= STOP:
            continue
        # kick
        if bar < 4:
            if step in (0, 8):
                add_kick(t, (0.42 + 0.1 * bar) if t > 0 else 0.4)
        elif bar < 14:
            if sub == 0:
                add_kick(t, 0.85 if beat in (0, 2) else 0.7)
        elif bar < 16:
            if step == 0:
                add_kick(t, 0.95)
            if step == 6:
                add_kick(t, 0.65)
        elif bar < 25:
            if sub == 0:
                add_kick(t, 1.0 if beat in (0, 2) else 0.85)
            if step == 14 and bar % 2 == 1:
                add_kick(t, 0.7)
        else:
            if sub == 0 and t < 56.0:
                add_kick(t, 0.95)
        # snare
        if 4 <= bar < 14 or 16 <= bar < 25:
            if sub == 0 and beat in (1, 3):
                B_snr.put(t, snare(0.8 if bar >= 16 else 0.55), pan=0.0, gain=0.5)
                if bar >= 16:
                    B_snr.put(t + 0.009, snare(0.35), pan=0.1, gain=0.3)
        elif 14 <= bar < 16:
            if step == 8:
                B_snr.put(t, snare(0.75), gain=0.5)
        elif 25 <= bar < 27:
            if sub == 0 and beat in (1, 3):
                B_snr.put(t, snare(0.9), gain=0.5)
            if bar == 26 and sub == 2 and beat in (1, 3):
                B_snr.put(t, snare(0.4), gain=0.4)
        elif bar == 27 and step in (0, 4, 8, 12) and t < 55.0:
            B_snr.put(t, snare(0.7), gain=0.5)
        # hats
        if bar < 4 or t >= 55.0:
            continue
        if bar < 10:
            if step % 2 == 0:
                B_hat.put(t, hat(0.55 if sub == 2 else 0.3, open_=(sub == 2 and beat == 3)), pan=0.3)
        elif bar < 14 or 16 <= bar < 25 or bar >= 25:
            v = [1.0, 0.35, 0.6, 0.35][sub] * (1.0 if bar < 16 else 1.1)
            if bar >= 25:
                v *= float(np.interp(t, [50, 55], [0.9, 1.3]))
            B_hat.put(t, hat(v, open_=(step in (6, 14) and 16 <= bar < 25)), pan=(0.25 if step % 2 else -0.25))
        else:  # half-time
            if step % 2 == 0:
                B_hat.put(t, hat(0.5), pan=0.25)

# pickup fill at 31.5 (one beat): snare sixteenths + swell into the modes hit
for i in range(4):
    B_snr.put(31.5 + i * 0.125, snare(0.6 + 0.13 * i), gain=0.95)
cue(31.5, "fill", "one beat pickup fill (snare sixteenths)")
# snare roll into the stop: eighths, sixteenths, thirty-seconds
roll = [55.0 + i * 0.25 for i in range(4)] + [56.0 + i * 0.125 for i in range(6)] + [56.75 + i * 0.0625 for i in range(4)]
for i, t in enumerate(roll):
    B_snr.put(t, snare(0.5 + 0.5 * i / (len(roll) - 1)), pan=(-0.15 if i % 2 else 0.15), gain=0.55)
cue(55.0, "roll", "snare roll starts (eighths -> sixteenths at 56.0 -> 32nds at 56.75)")

# ---- impacts, risers, ticks ----
accent_t = 1.0
B_fx.put(0.55, np.stack([take(POOL_AIR, ix(1.0) - ix(0.55))] * 2, axis=1) *
         (np.linspace(0, 1, ix(1.0) - ix(0.55)) ** 2)[:, None], gain=0.10)
impact(1.0, 0.18, crash_=False, stab_=False, desc="soft low bloom under the beam release")
impact(4.0, 0.55, desc="crash accent")
riser(B_fx, 6.3, 8.0, 0.35, sweep=False)
impact(8.0, 0.5, desc="B groove starts")
riser(B_fx, 18.2, 20.0, 0.35, sweep=False)
impact(20.0, 0.5, desc="C machines section starts")
riser(B_fx, 27.5, 32.0, 0.5)
impact(32.0, 1.0, desc="MODES SECTION HIT")
impact(44.0, 0.65, desc="chaos peak, lamp relays")
riser(B_fx, 48.6, 50.0, 0.25, sweep=False)
impact(47.0, 0.9, desc="D7 stab after the one-beat blackout")
impact(50.0, 0.5, desc="E tension starts")
riser(B_fx, 50.5, 57.0, 0.5)
cue(SILENCE[0], "silence_start", "blackout: music silent until 47.0")
cue(SILENCE[1], "silence_end", "blackout ends, D7 stab + boom")

done = {1.0, 4.0, 8.0, 20.0, 32.0, 44.0, 47.0, 50.0}
for t in CUTS:
    if t in done or t == 0.0 or t == STOP:
        continue
    if t in D_CUTS:
        stab(t, 1.0)
        cue(t, "stab", "D stab on the cut")
    else:
        stab(t, 0.35, tick=True)
        cue(t, "tick", "soft marker on the cut")
for t in D_CUTS:
    if t in done:
        cue(t, "stab", "D stab on the cut (with impact)")

# --- sidechain duck from the kick ----------------------------------------------------------
def duck_depth(t):
    return float(np.interp(t, [0, 8, 20, 32, 50], [0.22, 0.45, 0.5, 0.62, 0.5]))


duck = np.ones(N)
m = int(0.24 * SR)
tt_ = np.arange(m) / SR
for t, v in kick_times:
    g = 1 - duck_depth(t) * v * np.exp(-tt_ / 0.11) * np.minimum(1.0, tt_ / 0.004 + 0.0)
    g = np.where(tt_ < 0.004, 1 - (1 - g) * (tt_ / 0.004), g)
    i = ix(t)
    n = min(m, N - i)
    duck[i:i + n] = np.minimum(duck[i:i + n], g[:n])
duck_s = duck[:, None]

# --- final chord and the resonant note ------------------------------------------------------
B_final = Bus()
for k, m_ in enumerate(FINAL_PAD):
    s = supersaw(mtof(m_), 3.0, 1500, att=0.14, rel=0.5, seed=900 + k)
    B_final.put(STOP, s, gain=0.21)
tn = tt(3.0)
f_a = 55.0
reson = (np.sin(2 * np.pi * f_a * tn) + 0.55 * np.sin(2 * np.pi * (f_a * 2 + 0.35) * tn + 0.3)
         + 0.3 * np.sin(2 * np.pi * (f_a * 3 - 0.2) * tn + 1.1) + 0.12 * np.sin(2 * np.pi * f_a * 4 * tn))
reson *= np.exp(-tn / 1.5)
thump = np.sin(2 * np.pi * (45 * tn + 40 * 0.05 * (1 - np.exp(-tn / 0.05)))) * np.exp(-tn / 0.18) * 0.9
low_hit = np.tanh(1.2 * (reson * 0.8 + thump)) * np.minimum(1.0, tn / 0.002)
B_final.put(57.5, low_hit[: ix(2.5)], gain=1.5)
cue(STOP, "stop", "HARD STOP of everything (pumpkin splat)")
cue(STOP, "chord", "sustained Am(add9) pad enters (0.14 s swell)")
cue(57.5, "hit", "single low resonant A (55 Hz) under the title / block click")
cue(60.0, "end", "silence")

# --- reverb by convolution with synthetic decays --------------------------------------------
def make_ir(rt60, seed, dark=3500.0, predelay=0.018):
    r = np.random.default_rng(seed)
    n = int(rt60 * 1.15 * SR)
    t = np.arange(n) / SR
    outs = []
    for _ in range(2):
        x = r.standard_normal(n)
        x = x * np.exp(-6.9078 * t / rt60) * np.minimum(1.0, t / 0.012)
        X = np.fft.rfft(x)
        f = np.fft.rfftfreq(n, 1 / SR)
        # tail gets darker: blend a bright and a dark version by time
        xd = np.fft.irfft(X / (1 + (f / (dark * 0.35)) ** 2), n)
        xb = np.fft.irfft(X / (1 + (f / dark) ** 2), n)
        w = np.clip(t / (rt60 * 0.8), 0, 1)
        x = xb * (1 - w) + xd * w
        x -= x.mean()
        x = np.concatenate([np.zeros(int(predelay * SR)), x])
        outs.append(x / np.sqrt(np.sum(x ** 2)))
    return outs


def convolve_fft(x, ir):
    n = len(x) + len(ir) - 1
    nf = 1 << (n - 1).bit_length()
    y = np.fft.irfft(np.fft.rfft(x, nf) * np.fft.rfft(ir, nf), nf)
    return y[:len(x)]


def reverb(mono, rt60, seed, dark=3500.0):
    irl, irr = make_ir(rt60, seed, dark)
    return np.stack([convolve_fft(mono, irl), convolve_fft(mono, irr)], axis=1)


# --- sum -------------------------------------------------------------------------------------
pad_s = B_pad.a * duck_s
pluck_s = B_pluck.a * (0.5 + 0.5 * duck_s)
bass_s = B_bass.a * duck_s
seq_s = B_seq.a * (0.35 + 0.65 * duck_s)

dry = (B_kick.a * 1.0 + bass_s * 1.0 + pad_s * 1.0 + pluck_s * 1.0 + seq_s * 1.0 + B_hat.a * 1.0 +
       B_snr.a * 0.9 + B_fx.a * 1.0 + B_stab.a * 1.0)
send = (pad_s * 0.55 + pluck_s * 0.9 + B_stab.a * 0.55 + B_snr.a * 0.5 + B_fx.a * 0.45 + seq_s * 0.12)
send_mono = send.mean(axis=1)
wet = reverb(send_mono, 1.9, 11) * 0.5
main = dry + wet
# slow level arc for the whole bed (dB): quiet intro, groove, restrained machines, peak in the chaos section
_pts = [(0, -2.8), (8, -2.8), (8.02, -2.0), (19.9, -1.5), (20.02, -3.0), (31.9, -2.0), (32.0, 0.5), (43.9, 1.0),
        (44.0, 3.0), (50.0, 2.5), (50.1, 1.0), (57.0, 3.0)]
main *= (10 ** (np.interp(np.arange(N) / SR, [p[0] for p in _pts], [p[1] for p in _pts]) / 20))[:, None]

# masks: the blackout and the hard stop (short raised-cosine ramps, then exact zeros)
mask = np.ones(N)


def hole(a_t, b_t, ramp=0.003):
    a, b = ix(a_t), ix(b_t)
    r = int(ramp * SR)
    mask[a - r:a] = np.minimum(mask[a - r:a], 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, r, endpoint=False)))
    mask[a:b] = 0.0


hole(SILENCE[0], SILENCE[1], 0.003)
a = ix(STOP)
r = int(0.002 * SR)
mask[a - r:a] = np.minimum(mask[a - r:a], 0.5 + 0.5 * np.cos(np.linspace(0, np.pi, r, endpoint=False)))
mask[a:] = 0.0
main *= mask[:, None]

# final bus: its own long reverb, a dip under the low hit, a natural decay to exact silence at 60 s
fin_dry = B_final.a
fin = fin_dry + reverb(fin_dry.mean(axis=1), 3.2, 23, dark=2500.0) * 0.55
tf = np.arange(N) / SR
fin_env = np.ones(N)
late = tf >= 57.5
fin_env[late] *= 1 - 0.35 * np.exp(-(tf[late] - 57.5) / 0.22)       # side-chain style dip under the hit
fin_env *= np.where(tf >= 57.0, np.exp(-np.maximum(tf - 57.5, 0) / 2.2), 1.0)
x = np.clip((60.0 - tf) / 0.7, 0, 1)
fin_env *= np.where(tf > 59.3, 0.5 - 0.5 * np.cos(np.pi * x), 1.0)
fin *= fin_env[:, None]
fin[:ix(STOP)] = 0.0
fin[-1] = 0.0

mix = main + fin


def mom_rms_db(x, win=0.4):
    n = int(win * SR)
    p = (x ** 2).mean(axis=1)
    c = np.concatenate([[0], np.cumsum(p)])
    hop = int(0.1 * SR)
    starts = np.arange(0, len(p) - n, hop)
    return starts / SR, 10 * np.log10(np.maximum((c[starts + n] - c[starts]) / n, 1e-12))


# master: level for the loud part, gentle saturation, look-ahead peak limiter
_, db = mom_rms_db(mix)
mix *= 10 ** ((-12.5 - db.max()) / 20)
drive = 1.35
mix = np.tanh(mix * drive) / drive


def limiter(x, ceil, look=96):
    peak = np.max(np.abs(x), axis=1)
    need = np.minimum(1.0, ceil / np.maximum(peak, 1e-12))
    pad = np.pad(need, (look, look), constant_values=1.0)
    mn = np.lib.stride_tricks.sliding_window_view(pad, 2 * look + 1).min(axis=1)
    k = look // 2 * 2 + 1
    sm = np.convolve(np.pad(mn, (k // 2, k // 2), mode="edge"), np.ones(k) / k, mode="valid")
    return x * np.minimum(sm, need)[:, None]


CEIL = 10 ** (-1.5 / 20)
mix = limiter(mix, CEIL)
mix[ix(SILENCE[0]):ix(SILENCE[1])] = 0.0
mix[ix(STOP) - 1:ix(STOP)] = 0.0
mix = np.clip(mix, -CEIL, CEIL)
mix[:48] *= np.linspace(0, 1, 48)[:, None]


def write_wav24(path, x):
    v = np.round(np.clip(x, -1, 1) * 8388607).astype("<i4").reshape(-1)
    b = v.view(np.uint8).reshape(-1, 4)[:, :3]
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(3)
        w.setframerate(SR)
        w.writeframes(b.tobytes())


def read_wav24(path):
    with wave.open(path, "rb") as w:
        assert w.getsampwidth() == 3 and w.getnchannels() == 2
        sr = w.getframerate()
        raw = np.frombuffer(w.readframes(w.getnframes()), np.uint8).reshape(-1, 3).astype(np.int32)
    v = raw[:, 0] | (raw[:, 1] << 8) | (raw[:, 2] << 16)
    v = np.where(v >= 1 << 23, v - (1 << 24), v)
    return sr, (v / 8388607.0).reshape(-1, 2)


os.makedirs(OUT, exist_ok=True)
WAV = os.path.join(OUT, "music.wav")
write_wav24(WAV, mix)
cues.sort(key=lambda c: (c["t"], c["kind"]))
with open(os.path.join(OUT, "music_cues.json"), "w") as fh:
    json.dump(dict(sr=SR, bpm=120, length=DUR, cuts=CUTS, d_cuts=D_CUTS, silence=list(SILENCE), stop=STOP,
                   sections=[dict(t0=a, t1=b, name=n) for a, b, n in SECTIONS],
                   bar_chords=BAR_CHORDS, cues=cues), fh, indent=1)
print("wrote", WAV)


# =========================================================================================
# analysis: numbers and a picture, because nobody can listen to this while building it
# =========================================================================================
def k_weight(x):
    X = np.fft.rfft(x)
    w = 2 * np.pi * np.fft.rfftfreq(len(x), 1 / SR) / SR
    z = np.exp(-1j * w)

    def H(b, a):
        return (b[0] + b[1] * z + b[2] * z ** 2) / (a[0] + a[1] * z + a[2] * z ** 2)
    h = H([1.53512485958697, -2.69169618940638, 1.19839281085285], [1.0, -1.69065929318241, 0.73248077421585]) * \
        H([1.0, -2.0, 1.0], [1.0, -1.99004745483398, 0.99007225036621])
    return np.fft.irfft(X * h, len(x))


def lufs_series(x, win=0.4, hop=0.1):
    k = np.stack([k_weight(x[:, 0]), k_weight(x[:, 1])], axis=1)
    p = (k ** 2).sum(axis=1)
    c = np.concatenate([[0], np.cumsum(p)])
    n = int(win * SR)
    starts = np.arange(0, len(p) - n + 1, int(hop * SR))
    return starts / SR, -0.691 + 10 * np.log10(np.maximum((c[starts + n] - c[starts]) / n, 1e-12))


def db(v):
    return 20 * math.log10(max(v, 1e-9))


PC = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
KS_MAJ = np.array([6.35, 2.23, 3.48, 2.33, 4.38, 4.09, 2.52, 5.19, 2.39, 3.66, 2.29, 2.88])
KS_MIN = np.array([6.33, 2.68, 3.52, 5.38, 2.60, 3.53, 2.54, 4.75, 3.98, 2.69, 3.34, 3.17])


def chroma(seg, lo=30, hi=1000):
    """Pitch-class profile from harmonic salience: each candidate note (A0..G6) collects energy at its
    fundamental and the first harmonics, so a bass tone is not mistaken for its 3rd harmonic."""
    seg = seg.mean(axis=1) if seg.ndim == 2 else seg
    nf = 1 << (len(seg) - 1).bit_length()
    mag = np.abs(np.fft.rfft(seg * np.hanning(len(seg)), nf))
    df = SR / nf
    ch = np.zeros(12)
    for midi in range(33, 80):
        f0 = 440.0 * 2 ** ((midi - 69) / 12.0)
        sal = 0.0
        for h in range(1, 7):
            k = int(round(f0 * h / df))
            w = max(2, int(0.012 * f0 * h / df))
            sal += (0.78 ** (h - 1)) * mag[max(k - w, 0):k + w + 1].max()
        ch[midi % 12] += sal ** 2
    return ch / max(ch.sum(), 1e-30)


def analyse(x):
    L = []
    P = L.append
    P("UNSTABLE ASSEMBLY TRAILER MUSIC REPORT   (%d Hz, %d ch, %.4f s)" % (SR, x.shape[1], len(x) / SR))
    peak = np.abs(x).max()
    P("sample peak %.2f dBFS, clipped samples (|x|>=0.999): %d" % (db(peak), int((np.abs(x) >= 0.999).sum())))
    # 4x oversampled true-peak estimate, chunked
    tp = 0.0
    for a in range(0, len(x) - SR, SR):
        seg = x[a:a + SR + 4800 if a + SR + 4800 <= len(x) else len(x)]
        X = np.fft.rfft(seg, axis=0)
        Xp = np.zeros((len(seg) * 4 // 2 + 1, 2), complex)
        Xp[:X.shape[0]] = X
        y = np.fft.irfft(Xp, len(seg) * 4, axis=0) * 4
        tp = max(tp, np.abs(y[400:-400]).max())
    P("approx true peak %.2f dBFS (4x oversampled)" % db(tp))
    P("first sample %.6f, last sample %.6f, max |x| in [46.5,47.0): %.1e, max |x| after 59.99: %.1e" % (
        x[0, 0], x[-1, 0], np.abs(x[ix(46.5):ix(47.0)]).max(), np.abs(x[ix(59.99):]).max()))
    ts, lu = lufs_series(x)
    gate = lu > -70
    il = -0.691 + 10 * np.log10(np.mean(10 ** ((lu[gate] + 0.691) / 10)))
    gate2 = lu > il - 10
    integrated = -0.691 + 10 * np.log10(np.mean(10 ** ((lu[gate2] + 0.691) / 10)))
    P("integrated loudness approx %.1f LUFS, loudest 400 ms %.1f LUFS" % (integrated, lu.max()))
    P("")
    P("LOUDNESS OVER TIME (400 ms momentary, per 2 s bar: mean of the bar, plus per-section mean)")
    for b in range(30):
        sel = (ts >= b * 2) & (ts < b * 2 + 2 - 0.4 + 0.05)
        v = lu[sel]
        mean = -0.691 + 10 * np.log10(np.mean(10 ** ((v + 0.691) / 10))) if len(v) else -99
        ch = BAR_CHORDS[b] if b < 29 else "-"
        P("  bar %2d  %5.1f-%5.1f s  %-3s %6.1f LUFS  %s" % (b + 1, b * 2, b * 2 + 2, ch, mean,
                                                           "#" * max(0, int((mean + 45) * 1.6))))
    for a, b, n in SECTIONS:
        sel = (ts >= a) & (ts + 0.4 <= b + 0.001)
        if sel.any():
            v = lu[sel]
            P("  section %-11s %4.0f-%2.0f s  mean %6.1f LUFS  max %6.1f" % (
                n, a, b, -0.691 + 10 * np.log10(np.mean(10 ** ((v + 0.691) / 10))), v.max()))
    P("")
    P("BAND ENERGY per section (share of power; plan: mostly <200 Hz, game sound lives in 200-2000 Hz)")
    for a, b, n in SECTIONS:
        seg = x[ix(a):ix(b)].mean(axis=1)
        nf = 1 << (len(seg) - 1).bit_length()
        S = np.abs(np.fft.rfft(seg, nf)) ** 2
        f = np.fft.rfftfreq(nf, 1 / SR)
        tot = S.sum()
        lo = S[f < 200].sum() / tot
        mid = S[(f >= 200) & (f < 2000)].sum() / tot
        hi = S[f >= 2000].sum() / tot
        P("  %-11s <200 Hz %5.1f %%   200-2k %5.1f %%   >2k %5.1f %%   (mid is %+.1f dB vs low, high %+.1f dB vs low)" % (
            n, lo * 100, mid * 100, hi * 100, 10 * math.log10(max(mid, 1e-9) / lo), 10 * math.log10(max(hi, 1e-9) / lo)))
    seg = x.mean(axis=1)
    nf = 1 << (len(seg) - 1).bit_length()
    S = np.abs(np.fft.rfft(seg, nf)) ** 2
    f = np.fft.rfftfreq(nf, 1 / SR)
    P("  octave-band level of the whole piece (dB re the loudest band):")
    edges = [31.5 * 2 ** i for i in range(0, 10)]
    bands = [S[(f >= e / 1.414) & (f < e * 1.414)].sum() for e in edges]
    mx = max(bands)
    P("   " + "  ".join("%dHz:%.0f" % (e, 10 * math.log10(max(bnd, 1e-12) / mx)) for e, bnd in zip(edges, bands)))
    P("")
    P("KEY AND CHORDS (harmonic-salience pitch classes per bar, share of energy inside the intended chord tones)")
    tot = np.zeros(12)
    for b in range(29):
        a_, b_ = b * 2.0, min(b * 2.0 + 2.0, STOP)
        if SILENCE[0] > a_ and SILENCE[1] < b_ + 2:
            pass
        ch = chroma(x[ix(a_):ix(b_)])
        tot += ch
        exp = CH[BAR_CHORDS[b]]["pcs"]
        score = sum(ch[p] for p in exp)
        top = np.argsort(ch)[::-1][:3]
        P("  bar %2d %-3s expected %-9s in-chord %5.1f %%   strongest: %s" % (
            b + 1, BAR_CHORDS[b], "/".join(PC[p] for p in sorted(exp)), score * 100,
            " ".join("%s(%.0f%%)" % (PC[p], ch[p] * 100) for p in top)))
    ch = chroma(x[ix(57.1):ix(59.4)])
    P("  final chord 57.1-59.4 s expected Am(add9)=%s in-chord %.1f %%, strongest %s" % (
        "/".join(PC[p] for p in sorted(FINAL_PCS)), sum(ch[p] for p in FINAL_PCS) * 100,
        " ".join("%s(%.0f%%)" % (PC[p], ch[p] * 100) for p in np.argsort(ch)[::-1][:4])))
    res = []
    amp = np.sqrt(tot)      # amplitude-like weighting, so the bass and kick do not decide the key alone
    for k in range(12):
        res.append((np.corrcoef(amp, np.roll(KS_MAJ, k))[0, 1], PC[k] + " major"))
        res.append((np.corrcoef(amp, np.roll(KS_MIN, k))[0, 1], PC[k] + " minor"))
    res.sort(reverse=True)
    P("  key estimate (Krumhansl): " + ", ".join("%s %.2f" % (n, c) for c, n in res[:3]) +
      "   (A minor and C major are relative keys and share notes; the final chord and bass say A minor)")
    P("")
    P("HITS (time, level in the 50 ms after vs the 100 ms before; blackout and stop are checked as zero)")
    for c in cues:
        if c["kind"] in ("impact", "accent", "stab", "hit", "chord", "fill", "roll"):
            t = c["t"]
            a = x[ix(t):ix(t) + int(0.05 * SR)]
            b = x[max(ix(t) - int(0.1 * SR), 0):ix(t)]
            ra = math.sqrt((a ** 2).mean()) if len(a) else 0
            rb = math.sqrt((b ** 2).mean()) if len(b) else 0
            P("  %7.3f s  %-7s %-52s after %6.1f dBFS  before %6.1f dBFS  jump %+5.1f dB" % (
                t, c["kind"], c["desc"], db(ra), db(rb), db(ra) - db(rb)))
    P("  blackout %.1f-%.1f s: peak %.1e (exact zero expected);  from %.3f s to 57.0 s before stop, peak %.3f; "
      "RMS of 56.9-57.0 s %.1f dBFS, of 57.0-57.1 s %.1f dBFS (the chord swells in, splat is the game's)" % (
          SILENCE[0], SILENCE[1], np.abs(x[ix(SILENCE[0]):ix(SILENCE[1])]).max(), 56.9,
          np.abs(x[ix(56.9):ix(57.0)]).max(), db(math.sqrt((x[ix(56.9):ix(57.0)] ** 2).mean())),
          db(math.sqrt((x[ix(57.0):ix(57.1)] ** 2).mean()))))
    P("  tail: RMS 59.0-59.5 s %.1f dBFS, 59.5-59.9 s %.1f dBFS, last 10 ms %.1f dBFS (exact 0 at 60.000)" % (
        db(math.sqrt((x[ix(59.0):ix(59.5)] ** 2).mean())), db(math.sqrt((x[ix(59.5):ix(59.9)] ** 2).mean())),
        db(math.sqrt((x[-480:] ** 2).mean()))))
    P("")
    P("EVENT TIMES (also in music_cues.json)")
    for c in cues:
        P("  %7.3f s  %-13s %s" % (c["t"], c["kind"], c["desc"]))
    return "\n".join(L), ts, lu


def spectro_png(x, ts, lu, path):
    try:
        from PIL import Image, ImageDraw
    except ImportError:
        print("Pillow not installed, skipping the spectrogram picture")
        return
    seg = x.mean(axis=1)
    nfft, hop = 4096, 1024
    win = np.hanning(nfft)
    nfr = (len(seg) - nfft) // hop
    W, H, LH = 1500, 360, 130
    fb = np.fft.rfftfreq(nfft, 1 / SR)
    rows = np.geomspace(30, 20000, H)
    ridx = np.searchsorted(fb, rows).clip(0, len(fb) - 1)
    spec = np.zeros((H, nfr))
    for i in range(nfr):
        s = np.abs(np.fft.rfft(seg[i * hop:i * hop + nfft] * win))
        spec[:, i] = s[ridx]
    sdb = 20 * np.log10(spec + 1e-9)
    top = sdb.max()
    sdb = np.clip((sdb - (top - 85)) / 85, 0, 1)
    cols = np.clip((np.arange(W) / W * nfr).astype(int), 0, nfr - 1)
    img = sdb[::-1][:, cols]
    stops = np.array([[0, 0, 0, 0], [0.25, 40, 10, 90], [0.5, 150, 30, 120], [0.75, 240, 120, 50], [1.0, 255, 245, 200]])
    rgb = np.stack([np.interp(img, stops[:, 0], stops[:, c]) for c in (1, 2, 3)], axis=-1).astype(np.uint8)
    canvas = np.zeros((H + LH + 30, W, 3), np.uint8)
    canvas[:H] = rgb
    im = Image.fromarray(canvas)
    d = ImageDraw.Draw(im)

    def X(t):
        return int(t / 60 * (W - 1))
    for f_, lab in ((100, "100 Hz"), (200, "200"), (1000, "1k"), (2000, "2k"), (10000, "10k")):
        y = H - 1 - int(math.log(f_ / 30) / math.log(20000 / 30) * (H - 1))
        d.line([(0, y), (W, y)], fill=(70, 70, 70) if f_ not in (200, 2000) else (60, 160, 220))
        d.text((3, y - 11), lab, fill=(200, 200, 200))
    for t in CUTS:
        d.line([(X(t), 0), (X(t), 8)], fill=(255, 255, 255))
    for a, b, n in SECTIONS:
        d.line([(X(a), 0), (X(a), H + LH)], fill=(80, 220, 120))
        d.text((X(a) + 3, 12), n, fill=(120, 255, 160))
    d.rectangle([X(SILENCE[0]), 0, X(SILENCE[1]), H], outline=(255, 80, 80))
    d.text((X(SILENCE[0]) - 40, 26), "blackout", fill=(255, 120, 120))
    d.line([(X(STOP), 0), (X(STOP), H + LH)], fill=(255, 80, 80))
    d.text((X(STOP) - 52, 40), "stop 57.0", fill=(255, 120, 120))
    for t in range(0, 61, 5):
        d.line([(X(t), H + LH), (X(t), H + LH + 6)], fill=(255, 255, 255))
        d.text((X(t) + 2, H + LH + 8), "%ds" % t, fill=(255, 255, 255))
    y0 = H
    d.text((4, y0 + 2), "momentary loudness, LUFS-ish (-40 .. -10)", fill=(200, 200, 200))
    pts = [(X(t), y0 + LH - int(np.clip((v + 40) / 30, 0, 1) * (LH - 4))) for t, v in zip(ts, lu)]
    d.line(pts, fill=(255, 220, 90), width=2)
    for v in (-35, -25, -15):
        y = y0 + LH - int((v + 40) / 30 * (LH - 4))
        d.line([(0, y), (W, y)], fill=(60, 60, 60))
        d.text((W - 40, y - 11), "%d" % v, fill=(160, 160, 160))
    im.save(path)


if "--no-analysis" not in sys.argv:
    sr_, xr = read_wav24(WAV)
    assert sr_ == SR and len(xr) == N
    text, ts, lu = analyse(xr)
    with open(os.path.join(OUT, "music_report.txt"), "w") as fh:
        fh.write(text + "\n")
    spectro_png(xr, ts, lu, os.path.join(OUT, "music_spectrogram.png"))
    print(text)
