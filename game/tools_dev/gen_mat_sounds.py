"""Generates the material sounds of the depth layer into assets/sounds/mat/ as 16-bit mono .wav files:
for each of the 8 material families (wood, soft, metal, glass, stone, dirt, plastic, liquid) three steps, four hits,
three breaks and one loopable scrape, plus splashes, fire, ignition, steam and ricochets.
Run:  python tools_dev/gen_mat_sounds.py   (numpy only, nothing is downloaded, output is deterministic).

Everything is synthesised: struck bodies are sums of damped sine modes (the mode ratios of a bar, a plate, a bell or a
box), friction and crumbling are filtered noise with random grains, and all of it passes a gentle low-pass so nothing
is harsh. Files are normalised per kind so that the volume the game picks decides the loudness, not the file."""
import os
import wave
import numpy as np

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds", "mat")
FAMILIES = ["wood", "soft", "metal", "glass", "stone", "dirt", "plastic", "liquid"]
PEAK = {"step": 0.42, "hit": 0.8, "break": 0.85, "scrape": 0.5, "misc": 0.7}


# --- tools ----------------------------------------------------------------------------------------------------------

def t_of(sec):
    return np.arange(int(sec * SR)) / SR


def noise(rng, sec):
    return rng.uniform(-1.0, 1.0, int(sec * SR))


def shape(x, curve):
    """Filters x in the frequency domain with gain curve(f in Hz)."""
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    return np.fft.irfft(spec * curve(f), n)


def lowpass(x, fc, order=2):
    return shape(x, lambda f: 1.0 / np.sqrt(1.0 + (f / fc) ** (2 * order)))


def highpass(x, fc, order=2):
    return shape(x, lambda f: 1.0 / np.sqrt(1.0 + (fc / np.maximum(f, 1e-3)) ** (2 * order)))


def bandpass(x, lo, hi, order=2):
    return highpass(lowpass(x, hi, order), lo, order)


def decay(n, tau):
    return np.exp(-np.arange(n) / SR / tau)


def modal(freqs, amps, taus, sec, rng, jitter=0.0):
    t = t_of(sec)
    out = np.zeros_like(t)
    for f, a, tau in zip(freqs, amps, taus):
        f = f * (1.0 + rng.uniform(-jitter, jitter))
        out += a * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / tau)
    return out


def tick(rng, sec, lo, hi, tau, level=1.0):
    n = int(sec * SR)
    return bandpass(noise(rng, sec), lo, hi) * decay(n, tau) * level


def put(dst, src, at):
    i = int(at * SR)
    if i >= len(dst):
        return
    j = min(len(dst), i + len(src))
    dst[i:j] += src[: j - i]


def grains(rng, sec, count, lo, hi, tau, level=1.0, weights=None):
    """Many tiny clicks scattered in time: crunch, crumble, gravel."""
    out = np.zeros(int(sec * SR))
    for k in range(count):
        at = rng.uniform(0, sec * 0.95) if weights is None else weights(rng) * sec
        g = tick(rng, 0.03, lo * rng.uniform(0.7, 1.4), hi * rng.uniform(0.7, 1.2), tau * rng.uniform(0.5, 1.5), level * rng.uniform(0.2, 1.0))
        put(out, g, at)
    return out


def finish(x, kind, lp=10500, fade_out=0.012, loop=False):
    x = x - np.mean(x)
    x = highpass(x, 28.0, 1)
    x = lowpass(x, lp, 2)
    n = len(x)
    if not loop:
        a = max(2, int(0.0012 * SR))
        x[:a] *= np.linspace(0, 1, a)
        r = min(n // 2, max(2, int(fade_out * SR)))
        x[-r:] *= np.linspace(1, 0, r) ** 1.5
    x = np.tanh(x * (0.9 / max(np.max(np.abs(x)), 1e-6)))
    x = x / max(np.max(np.abs(x)), 1e-6) * PEAK[kind]
    return x


def make_loop(x, fade=0.12):
    """Cross-fades the end into the start so the sound loops without a click."""
    f = int(fade * SR)
    body = x[: len(x) - f].copy()
    tail = x[len(x) - f:]
    w = np.linspace(0, 1, f)
    body[:f] = body[:f] * w + tail * (1 - w)
    return body


def save(name, x):
    os.makedirs(OUT, exist_ok=True)
    pcm = (np.clip(x, -1, 1) * 32000).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# --- families ---------------------------------------------------------------------------------------------------------
# Each family has hit(rng, v), step(rng, v), brk(rng, v), scrape(rng, v).  v is the variant number.

def wood_hit(rng, v, soft=1.0, k=1.0):
    f0 = rng.uniform(230, 400) * k
    body = modal([f0, f0 * 2.4, f0 * 3.9, f0 * 5.8], [1.0, 0.55, 0.3, 0.14], [0.05, 0.032, 0.02, 0.012], 0.3, rng, 0.02)
    thud = modal([f0 * 0.5], [0.8], [0.05], 0.3, rng)
    click = tick(rng, 0.3, 700, 3600, 0.007, 1.5 * soft)
    return body * 0.9 + thud * 0.35 + click


def wood_step(rng, v):
    f0 = rng.uniform(110, 170)
    thud = modal([f0, f0 * 2.1], [1.0, 0.4], [0.04, 0.02], 0.22, rng, 0.03)
    scuff = tick(rng, 0.22, 300, 1500, 0.03, 0.5)
    return thud + scuff


def wood_break(rng, v):
    out = np.zeros(int(0.85 * SR))
    snap = np.sin(2 * np.pi * np.cumsum(np.linspace(520, 140, int(0.05 * SR))) / SR) * decay(int(0.05 * SR), 0.02)
    put(out, snap * 0.9, 0.0)
    put(out, tick(rng, 0.12, 900, 4000, 0.02, 1.0), 0.0)
    for k in range(rng.integers(6, 10)):
        at = rng.uniform(0.02, 0.45)
        put(out, wood_hit(rng, k, 0.8)[: int(0.18 * SR)] * rng.uniform(0.25, 0.7) * np.exp(-at * 3), at)
    put(out, tick(rng, 0.6, 200, 1200, 0.18, 0.35), 0.0)
    return out


def wood_scrape(rng, v):
    sec = 1.4
    n = noise(rng, sec)
    slip = lowpass(noise(rng, sec), 22.0, 2)
    slip = np.maximum(slip / np.max(np.abs(slip)), 0) ** 0.7
    body = bandpass(n, 500, 2400) * (0.25 + slip)
    low = bandpass(noise(rng, sec), 120, 380) * (0.3 + slip) * 0.6
    return body + low


def soft_hit(rng, v, k=1.0):
    f0 = rng.uniform(75, 125) * k
    thump = modal([f0, f0 * 1.9], [1.0, 0.35], [0.06, 0.03], 0.3, rng)
    puff = tick(rng, 0.3, 120, 800, 0.05, 0.7)
    return thump + puff


def soft_step(rng, v):
    f0 = rng.uniform(60, 95)
    thump = modal([f0], [1.0], [0.05], 0.25, rng)
    swish = bandpass(noise(rng, 0.25), 900, 4200) * np.sin(np.pi * np.linspace(0, 1, int(0.25 * SR))) ** 2 * 0.22
    return thump * 0.8 + tick(rng, 0.25, 100, 600, 0.04, 0.5) + swish


def soft_break(rng, v):
    out = np.zeros(int(0.8 * SR))
    rip = bandpass(noise(rng, 0.55), 900, 5000)
    am = lowpass(noise(rng, 0.55), 38.0, 2)
    am = np.abs(am / np.max(np.abs(am))) ** 0.8
    env = np.sin(np.pi * np.linspace(0, 1, len(rip))) ** 0.6
    put(out, rip * am * env * 0.7, 0.02)
    put(out, soft_hit(rng, v) * 0.9, 0.0)
    put(out, soft_hit(rng, v) * 0.45, 0.28)
    return out


def soft_scrape(rng, v):
    sec = 1.4
    n = bandpass(noise(rng, sec), 1500, 6000)
    slow = lowpass(noise(rng, sec), 5.0, 2)
    slow = 0.55 + 0.45 * slow / np.max(np.abs(slow))
    return n * slow


def metal_modes(rng, f0):
    ratios = np.array([1.0, 2.76, 5.40, 8.93, 13.34])
    amps = np.array([1.0, 0.7, 0.45, 0.25, 0.12])
    return list(f0 * ratios * (1 + rng.uniform(-0.01, 0.01, 5))), list(amps)


def metal_hit(rng, v, ring=0.22, k=1.0):
    f0 = rng.uniform(380, 720) * k
    fr, am = metal_modes(rng, f0)
    body = modal(fr, am, [ring, ring * 0.7, ring * 0.5, ring * 0.32, ring * 0.2], 0.9, rng)
    click = tick(rng, 0.9, 1500, 6500, 0.004, 0.7)
    thud = modal([f0 * 0.5], [0.4], [0.03], 0.9, rng)
    return body * 0.55 + click + thud


def metal_step(rng, v):
    return metal_hit(rng, v, 0.07)[: int(0.3 * SR)] * 0.9


def metal_break(rng, v):
    out = np.zeros(int(1.0 * SR))
    put(out, tick(rng, 0.2, 800, 6000, 0.025, 1.0), 0.0)
    for k in range(rng.integers(5, 8)):
        at = rng.uniform(0.0, 0.5)
        put(out, metal_hit(rng, k, rng.uniform(0.08, 0.25))[: int(0.7 * SR)] * rng.uniform(0.3, 0.8) * np.exp(-at * 2.2), at)
    return out


def metal_scrape(rng, v):
    sec = 1.4
    n = bandpass(noise(rng, sec), 1200, 5200)
    slip = lowpass(noise(rng, sec), 16.0, 2)
    slip = 0.5 + 0.5 * slip / np.max(np.abs(slip))
    t = t_of(sec)
    ring = np.sin(2 * np.pi * 1180 * t) * 0.18 + np.sin(2 * np.pi * 1810 * t) * 0.1
    return n * slip * 0.7 + ring * slip ** 2 * lowpass(noise(rng, sec), 8.0, 2) * 3


def glass_hit(rng, v, ring=0.18, k=1.0):
    f0 = rng.uniform(1900, 3200) * min(k, 1.25)
    ratios = [1.0, 2.32, 4.25, 6.63]
    body = modal([f0 * r for r in ratios], [1.0, 0.55, 0.3, 0.15], [ring, ring * 0.7, ring * 0.45, ring * 0.3], 0.7, rng, 0.01)
    click = tick(rng, 0.7, 2500, 7500, 0.003, 0.6)
    low = modal([f0 * 0.31], [0.3], [0.05], 0.7, rng)
    return body * 0.5 + click + low


def glass_step(rng, v):
    return glass_hit(rng, v, 0.05)[: int(0.25 * SR)] * 0.8


def glass_break(rng, v):
    out = np.zeros(int(1.1 * SR))
    put(out, tick(rng, 0.1, 1500, 8000, 0.012, 1.0), 0.0)
    put(out, modal([420, 900], [0.8, 0.4], [0.04, 0.02], 0.2, rng), 0.0)
    for k in range(rng.integers(40, 64)):
        at = rng.uniform(0.005, 0.8) ** 1.25
        f = rng.uniform(1400, 6200)
        ping = modal([f, f * 2.3], [1.0, 0.4], [rng.uniform(0.015, 0.11)] * 2, 0.3, rng)
        put(out, ping * rng.uniform(0.08, 0.35) * np.exp(-at * 2.0), at)
    put(out, tick(rng, 0.9, 3000, 9000, 0.12, 0.25), 0.02)
    return out


def glass_scrape(rng, v):
    sec = 1.4
    n = bandpass(noise(rng, sec), 2000, 5600)
    slip = lowpass(noise(rng, sec), 12.0, 2)
    slip = 0.4 + 0.6 * np.abs(slip / np.max(np.abs(slip)))
    t = t_of(sec)
    squeal = np.sin(2 * np.pi * (2750 + 90 * np.sin(2 * np.pi * 0.7 * t)) * t) * 0.18 * slip ** 3
    return n * slip * 0.5 + squeal


def stone_hit(rng, v, k=1.0):
    f = rng.uniform(120, 190) * k
    thud = modal([f, f * 1.7], [1.0, 0.4], [0.06, 0.035], 0.35, rng)
    crack = tick(rng, 0.35, 1400, 5200, 0.008, 1.3)
    knock = modal([rng.uniform(420, 900) * k, rng.uniform(1100, 1800) * k], [0.7, 0.35], [0.03, 0.015], 0.35, rng)
    return thud * 0.6 + crack + knock


def stone_step(rng, v):
    f = rng.uniform(80, 120)
    return modal([f], [0.9], [0.045], 0.22, rng) + tick(rng, 0.22, 800, 3500, 0.012, 0.5) + grains(rng, 0.22, 6, 1500, 4000, 0.004, 0.25)


def stone_break(rng, v):
    out = np.zeros(int(1.0 * SR))
    put(out, stone_hit(rng, v) * 1.0, 0.0)
    put(out, tick(rng, 0.5, 100, 700, 0.22, 0.45), 0.01)
    for k in range(rng.integers(10, 18)):
        at = rng.uniform(0.04, 0.7) ** 1.1
        put(out, stone_hit(rng, k)[: int(0.14 * SR)] * rng.uniform(0.1, 0.4) * np.exp(-at * 2.5), at)
    return out


def stone_scrape(rng, v):
    sec = 1.4
    grind = bandpass(noise(rng, sec), 200, 1600)
    gr = grains(rng, sec, 140, 1800, 5200, 0.003, 0.5)
    slow = lowpass(noise(rng, sec), 7.0, 2)
    slow = 0.55 + 0.45 * slow / np.max(np.abs(slow))
    return (grind * 0.8 + gr) * slow


def dirt_hit(rng, v, k=1.0):
    f = rng.uniform(75, 120) * k
    thump = modal([f], [1.0], [0.06], 0.3, rng)
    spray = lowpass(noise(rng, 0.3), 2100, 2) * decay(int(0.3 * SR), 0.06) * 0.8
    return thump * 0.9 + spray + grains(rng, 0.3, 14, 900, 3000, 0.012, 0.3)


def dirt_step(rng, v):
    out = np.zeros(int(0.28 * SR))
    put(out, modal([rng.uniform(60, 90)], [0.8], [0.05], 0.28, rng), 0.0)
    put(out, grains(rng, 0.26, 22, 700, 2600, 0.01, 0.45, lambda r: r.uniform(0.0, 0.8) ** 1.4), 0.0)
    put(out, lowpass(noise(rng, 0.25), 1500, 2) * decay(int(0.25 * SR), 0.08) * 0.35, 0.0)
    return out


def dirt_break(rng, v):
    out = np.zeros(int(0.95 * SR))
    put(out, dirt_hit(rng, v) * 0.9, 0.0)
    put(out, grains(rng, 0.8, 90, 700, 3800, 0.012, 0.5, lambda r: r.uniform(0.0, 1.0) ** 1.8), 0.03)
    put(out, lowpass(noise(rng, 0.8), 1400, 2) * decay(int(0.8 * SR), 0.22) * 0.5, 0.0)
    return out


def dirt_scrape(rng, v):
    sec = 1.4
    hiss = bandpass(noise(rng, sec), 900, 5400)
    gr = grains(rng, sec, 220, 1000, 4200, 0.006, 0.4)
    slow = lowpass(noise(rng, sec), 6.0, 2)
    slow = 0.6 + 0.4 * slow / np.max(np.abs(slow))
    return (hiss * 0.45 + gr) * slow


def plastic_hit(rng, v, k=1.0):
    f0 = rng.uniform(300, 560) * k
    body = modal([f0, f0 * 2.43, f0 * 4.1], [1.0, 0.5, 0.2], [0.06, 0.035, 0.02], 0.3, rng, 0.02)
    click = tick(rng, 0.3, 1000, 4200, 0.006, 1.3)
    return body * 0.75 + click + modal([f0 * 0.5], [0.4], [0.03], 0.3, rng)


def plastic_step(rng, v):
    return plastic_hit(rng, v)[: int(0.2 * SR)] * 0.7


def plastic_break(rng, v):
    out = np.zeros(int(0.8 * SR))
    put(out, tick(rng, 0.1, 1200, 6000, 0.012, 1.0), 0.0)
    put(out, np.sin(2 * np.pi * np.cumsum(np.linspace(900, 260, int(0.06 * SR))) / SR) * decay(int(0.06 * SR), 0.025) * 0.8, 0.0)
    for k in range(rng.integers(6, 10)):
        at = rng.uniform(0.03, 0.5)
        put(out, plastic_hit(rng, k)[: int(0.15 * SR)] * rng.uniform(0.2, 0.55) * np.exp(-at * 2.8), at)
    return out


def plastic_scrape(rng, v):
    sec = 1.4
    n = bandpass(noise(rng, sec), 900, 3800)
    slip = lowpass(noise(rng, sec), 20.0, 2)
    slip = 0.35 + 0.65 * np.abs(slip / np.max(np.abs(slip)))
    t = t_of(sec)
    squeak = np.sin(2 * np.pi * (1350 + 140 * lowpass(noise(rng, sec), 4.0, 2) * 6) * t) * 0.09 * slip ** 3
    return n * slip * 0.6 + squeak


def bubble(rng, f, tau, sec):
    t = t_of(sec)
    fm = f * (1 + 2.2 * t / tau * np.exp(-t / tau))
    return np.sin(2 * np.pi * np.cumsum(fm) / SR) * np.exp(-t / tau)


def liquid_hit(rng, v, k=1.0):
    out = np.zeros(int(0.35 * SR))
    put(out, bubble(rng, rng.uniform(380, 720) * k, 0.05, 0.2) * 0.8, 0.005)
    put(out, tick(rng, 0.3, 500, 3200, 0.04, 0.65), 0.0)
    put(out, bubble(rng, rng.uniform(900, 1500) * k, 0.03, 0.15) * 0.4, 0.05)
    return out


def liquid_step(rng, v):
    out = np.zeros(int(0.3 * SR))
    put(out, lowpass(noise(rng, 0.28), 1700, 2) * decay(int(0.28 * SR), 0.06) * 0.7, 0.0)
    put(out, bubble(rng, rng.uniform(300, 520), 0.06, 0.25) * 0.6, 0.01)
    return out


def liquid_break(rng, v):
    out = np.zeros(int(0.9 * SR))
    put(out, bandpass(noise(rng, 0.6), 300, 4200) * decay(int(0.6 * SR), 0.12) * 0.9, 0.0)
    for k in range(rng.integers(6, 10)):
        at = rng.uniform(0.02, 0.55)
        put(out, bubble(rng, rng.uniform(300, 1700), rng.uniform(0.02, 0.06), 0.2) * rng.uniform(0.2, 0.5) * np.exp(-at * 2.0), at)
    return out


def liquid_scrape(rng, v):
    sec = 1.4
    n = lowpass(noise(rng, sec), 1500, 2)
    slosh = lowpass(noise(rng, sec), 9.0, 2)
    slosh = 0.5 + 0.5 * slosh / np.max(np.abs(slosh))
    out = n * slosh * 0.6
    for k in range(26):
        put(out, bubble(rng, rng.uniform(300, 900), 0.04, 0.14) * rng.uniform(0.08, 0.3), rng.uniform(0, sec - 0.15))
    return out


MAKERS = {
    "wood": (wood_hit, wood_step, wood_break, wood_scrape),
    "soft": (soft_hit, soft_step, soft_break, soft_scrape),
    "metal": (metal_hit, metal_step, metal_break, metal_scrape),
    "glass": (glass_hit, glass_step, glass_break, glass_scrape),
    "stone": (stone_hit, stone_step, stone_break, stone_scrape),
    "dirt": (dirt_hit, dirt_step, dirt_break, dirt_scrape),
    "plastic": (plastic_hit, plastic_step, plastic_break, plastic_scrape),
    "liquid": (liquid_hit, liquid_step, liquid_break, liquid_scrape),
}
SCRAPE_LP = {"wood": 6500, "soft": 6000, "metal": 4800, "glass": 6200, "stone": 6500, "dirt": 6000, "plastic": 5500, "liquid": 5000}
PITCH = [0.62, 0.85, 1.15, 1.6]   # hit variants 1-4: heavy to light
LOWPASS = {"wood": 9500, "soft": 7000, "metal": 9500, "glass": 11500, "stone": 9000, "dirt": 7500, "plastic": 9500, "liquid": 8500}


# --- fire, water, steam ----------------------------------------------------------------------------------------------

def splash(rng, size):
    """size 0 (a drop) to 3 (a barrel)."""
    sec = 0.35 + 0.3 * size
    n = int(sec * SR)
    out = np.zeros(n)
    body = bandpass(noise(rng, sec), 250, 3800 + 500 * (3 - size)) * decay(n, 0.06 + 0.05 * size)
    put(out, body * 0.9, 0.0)
    spray = bandpass(noise(rng, sec), 2500, 8000) * decay(n, 0.1 + 0.06 * size) * 0.28
    put(out, spray, 0.004)
    if size >= 1:
        t = t_of(0.4)
        bloop = np.sin(2 * np.pi * np.cumsum(np.linspace(230 - 20 * size, 55, len(t))) / SR) * decay(len(t), 0.1 + 0.03 * size)
        put(out, bloop * (0.5 + 0.12 * size), 0.01)
    for k in range(3 + 3 * size):
        put(out, bubble(rng, rng.uniform(350, 1700), rng.uniform(0.02, 0.05), 0.15) * rng.uniform(0.1, 0.35), rng.uniform(0.03, sec * 0.7))
    return out


def fire_loop(rng):
    sec = 3.4
    n = int(sec * SR)
    rumble = lowpass(noise(rng, sec), 380, 2)
    swell = lowpass(noise(rng, sec), 3.5, 2)
    rumble *= 0.55 + 0.45 * swell / np.max(np.abs(swell))
    hiss = bandpass(noise(rng, sec), 2800, 8500) * 0.05 * (0.6 + 0.4 * swell / np.max(np.abs(swell)))
    pops = np.zeros(n)
    for k in range(int(sec * 16)):
        at = rng.uniform(0, sec - 0.06)
        f = rng.uniform(1500, 5200)
        put(pops, bandpass(noise(rng, 0.04), f * 0.6, f * 1.5) * decay(int(0.04 * SR), rng.uniform(0.004, 0.012)) * rng.uniform(0.2, 1.0), at)
    return make_loop(rumble * 1.0 + hiss + pops * 0.8, 0.25)


def crackle(rng, v):
    sec = 0.35
    out = np.zeros(int(sec * SR))
    for k in range(rng.integers(3, 7)):
        f = rng.uniform(1200, 4800)
        put(out, bandpass(noise(rng, 0.05), f * 0.6, f * 1.6) * decay(int(0.05 * SR), rng.uniform(0.004, 0.014)) * rng.uniform(0.3, 1.0), rng.uniform(0, 0.28))
    out += lowpass(noise(rng, sec), 400, 2) * decay(len(out), 0.1) * 0.25
    return out


def ignite(rng, v):
    sec = 0.75
    t = t_of(sec)
    env = (1 - np.exp(-t / 0.08)) * np.exp(-t / (0.22 + 0.06 * v))
    x = noise(rng, sec)
    w = t / sec
    lo = lowpass(x, 600, 2) * (1 - w) + lowpass(x, 1500, 2) * w
    mid = bandpass(x, 600, 3200)
    w = (lo * 0.7 + mid * 0.5) * env
    out = w
    put(out, tick(rng, 0.06, 1500, 5500, 0.01, 0.7), 0.0)
    put(out, tick(rng, 0.2, 200, 900, 0.06, 0.5), 0.0)
    return out


def douse(rng, v):
    sec = 1.1
    n = int(sec * SR)
    t = t_of(sec)
    hiss = bandpass(noise(rng, sec), 2500, 8000)
    env = (1 - np.exp(-t / 0.02)) * np.exp(-t / 0.35)
    wob = lowpass(noise(rng, sec), 18.0, 2)
    mod = 0.7 + 0.3 * wob / np.max(np.abs(wob))
    puff = lowpass(noise(rng, sec), 900, 2) * np.exp(-t / 0.12) * 0.5
    out = hiss * env * mod * 0.8 + puff
    for k in range(7):
        put(out, bubble(rng, rng.uniform(500, 1500), 0.03, 0.15) * rng.uniform(0.05, 0.2), rng.uniform(0.02, 0.5))
    return out


def cook(rng, v):
    sec = 0.9
    t = t_of(sec)
    sizzle = bandpass(noise(rng, sec), 3000, 9000) * np.exp(-t / 0.4) * 0.35
    for k in range(40):
        f = rng.uniform(2200, 6500)
        put(sizzle, bandpass(noise(rng, 0.03), f * 0.7, f * 1.4) * decay(int(0.03 * SR), 0.004) * rng.uniform(0.2, 0.9), rng.uniform(0, 0.6))
    ding = np.sin(2 * np.pi * 1760 * t) * np.exp(-t / 0.18) * 0.25 + np.sin(2 * np.pi * 2637 * t) * np.exp(-t / 0.1) * 0.1
    return sizzle + ding


def ricochet(rng, v):
    sec = 0.5
    t = t_of(sec)
    f = np.linspace(rng.uniform(3600, 4600), rng.uniform(1000, 1500), len(t)) * (1 + 0.012 * np.sin(2 * np.pi * 30 * t))
    whine = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.13)
    whine += np.sin(2 * np.pi * np.cumsum(f * 1.5) / SR) * np.exp(-t / 0.07) * 0.25
    out = whine * 0.55
    put(out, tick(rng, 0.05, 2500, 8000, 0.006, 1.0), 0.0)
    return out


def main():
    count = 0
    for fam in FAMILIES:
        hit, step, brk, scrape = MAKERS[fam]
        lp = LOWPASS[fam]
        for v in range(1, 5):
            rng = np.random.default_rng(1000 + FAMILIES.index(fam) * 100 + v)
            save("%s_hit_%d" % (fam, v), finish(hit(rng, v, k=PITCH[v - 1]), "hit", lp)); count += 1
        for v in range(1, 4):
            rng = np.random.default_rng(2000 + FAMILIES.index(fam) * 100 + v)
            save("%s_step_%d" % (fam, v), finish(step(rng, v), "step", lp)); count += 1
            rng = np.random.default_rng(3000 + FAMILIES.index(fam) * 100 + v)
            save("%s_break_%d" % (fam, v), finish(brk(rng, v), "break", lp, 0.05)); count += 1
        rng = np.random.default_rng(4000 + FAMILIES.index(fam))
        save("%s_scrape_1" % fam, finish(make_loop(scrape(rng, 1), 0.15), "scrape", SCRAPE_LP[fam], loop=True)); count += 1
    for size in range(4):
        rng = np.random.default_rng(5000 + size)
        save("splash_%d" % (size + 1), finish(splash(rng, size), "misc", 9000, 0.08)); count += 1
    rng = np.random.default_rng(5100)
    save("fire_loop", finish(fire_loop(rng), "scrape", 9000, loop=True)); count += 1
    for v in range(1, 5):
        rng = np.random.default_rng(5200 + v)
        save("crackle_%d" % v, finish(crackle(rng, v), "misc", 9000, 0.05)); count += 1
    for v in range(1, 3):
        rng = np.random.default_rng(5300 + v)
        save("ignite_%d" % v, finish(ignite(rng, v), "misc", 8500, 0.12)); count += 1
        rng = np.random.default_rng(5400 + v)
        save("douse_%d" % v, finish(douse(rng, v), "misc", 10500, 0.2)); count += 1
    rng = np.random.default_rng(5500)
    save("cook_1", finish(cook(rng, 1), "misc", 10500, 0.1)); count += 1
    for v in range(1, 4):
        rng = np.random.default_rng(5600 + v)
        save("ricochet_%d" % v, finish(ricochet(rng, v), "misc", 9500, 0.12)); count += 1
    print("wrote", count, "sounds to", os.path.abspath(OUT))


if __name__ == "__main__":
    main()
