"""Generates the missing sound effects and the music loop as 16-bit mono .wav files into assets/sounds/.
Run:  python tools_dev/gen_sounds.py   (numpy only, nothing is downloaded)."""
import os
import wave
import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")
rng = np.random.default_rng(7)


def t_of(sec, sr=SR):
    return np.arange(int(sec * sr)) / sr


def env(n, attack=0.005, release=0.05, sr=SR):
    e = np.ones(n)
    a = max(1, int(attack * sr))
    r = max(1, int(release * sr))
    e[:a] = np.linspace(0, 1, a)
    e[-r:] = np.minimum(e[-r:], np.linspace(1, 0, r))
    return e


def decay(n, k, sr=SR):
    return np.exp(-np.arange(n) / sr * k)


def sine(f, sec, sr=SR):
    return np.sin(2 * np.pi * f * t_of(sec, sr))


def sweep(f0, f1, sec, sr=SR):
    t = t_of(sec, sr)
    f = f0 + (f1 - f0) * (t / sec)
    return np.sin(2 * np.pi * np.cumsum(f) / sr)


def square(f, sec, sr=SR):
    return np.sign(sine(f, sec, sr)) * 0.6


def saw_sweep(f0, f1, sec):
    t = t_of(sec)
    f = f0 + (f1 - f0) * (t / sec)
    ph = np.cumsum(f) / SR
    return 2 * (ph % 1.0) - 1


def noise(sec):
    return rng.uniform(-1, 1, int(sec * SR))


def lowpass(x, cutoff):
    a = 1 - np.exp(-2 * np.pi * cutoff / SR)
    y = np.empty_like(x)
    acc = 0.0
    for i, v in enumerate(x):
        acc += a * (v - acc)
        y[i] = acc
    return y


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def at(x, delay, total=None):
    pad = np.zeros(int(delay * SR))
    y = np.concatenate([pad, x])
    return y


def save(name, x, gain=0.8, sr=SR):
    peak = np.max(np.abs(x)) or 1.0
    y = np.clip(x / peak * gain, -1, 1)
    y = (y * 32767).astype(np.int16)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(y.tobytes())
    print("wrote", name, round(len(y) / sr, 2), "s")


def blip(f, sec, k=12.0, f1=None):
    s = sweep(f, f1, sec) if f1 else sine(f, sec)
    return s * decay(len(s), k) * env(len(s), 0.002, 0.01)


def note(f, sec, k=6.0):
    s = sine(f, sec) + 0.4 * sine(f * 2, sec) + 0.15 * sine(f * 3, sec)
    return s * decay(len(s), k) * env(len(s), 0.004, 0.03)


def build():
    os.makedirs(OUT, exist_ok=True)
    save("click", mix(blip(1500, 0.05, 60), 0.3 * blip(3000, 0.03, 80)), 0.6)
    save("hover", blip(900, 0.04, 70), 0.35)
    n = noise(0.12)
    save("hit", mix(lowpass(n, 3000) * decay(len(n), 35), blip(220, 0.12, 30, 90)), 0.8)
    s = saw_sweep(320, 110, 0.22)
    save("hurt", s * decay(len(s), 9) * env(len(s), 0.003, 0.05) * 0.8 + 0.2 * lowpass(noise(0.22), 1500) * decay(len(s), 14), 0.8)
    s = saw_sweep(520, 55, 0.7)
    save("death", (s * decay(len(s), 4.0) * 0.7 + 0.5 * blip(70, 0.7, 5)) * env(len(s), 0.004, 0.2), 0.85)
    n = lowpass(noise(1.4), 900)
    save("explode", mix(n * decay(len(n), 3.2) * 1.4, blip(60, 1.0, 5, 30) * 1.2, 0.5 * lowpass(noise(0.12), 6000) * decay(int(0.12 * SR), 30)), 0.95)
    save("pickup", mix(blip(1047, 0.18, 14), at(blip(1319, 0.18, 14), 0.07), at(blip(1568, 0.25, 11), 0.14)), 0.7)
    n = noise(0.18)
    save("weld", mix(lowpass(n, 5000) * decay(len(n), 25) * 0.7, blip(1800, 0.16, 22, 900), 0.4 * blip(120, 0.15, 25)), 0.75)
    save("rope", mix(blip(280, 0.16, 10, 520) * 0.9, 0.3 * blip(560, 0.16, 12, 1040)), 0.6)
    save("physgun_grab", blip(220, 0.16, 8, 700), 0.7)
    save("physgun_release", blip(650, 0.16, 9, 180), 0.7)
    t = t_of(1.0)
    hum = 0.6 * np.sin(2 * np.pi * 110 * t) + 0.35 * np.sin(2 * np.pi * 165 * t) + 0.2 * np.sin(2 * np.pi * 220 * t + 2 * np.sin(2 * np.pi * 4 * t))
    save("physgun_hum", hum, 0.35)
    n = lowpass(noise(0.2), 2200)
    save("punt", mix(n * decay(len(n), 22), blip(140, 0.2, 18, 55) * 1.3), 0.9)
    save("freeze", mix(blip(2093, 0.4, 7), blip(3136, 0.4, 9) * 0.6, at(blip(2637, 0.3, 9), 0.05) * 0.5), 0.6)
    save("unfreeze", mix(blip(1568, 0.35, 8, 1046), at(blip(1046, 0.3, 9), 0.06) * 0.5), 0.6)
    save("undo", mix(blip(700, 0.1, 18), at(blip(440, 0.14, 14), 0.08)), 0.6)
    save("spawn", mix(blip(260, 0.14, 12, 900), at(blip(1800, 0.12, 25), 0.1) * 0.5), 0.7)
    n = lowpass(noise(0.18), 3000)
    save("remove", mix(n * decay(len(n), 22), blip(500, 0.15, 20, 160) * 0.6), 0.7)
    s = square(180, 0.2)
    save("error", mix(s * env(len(s), 0.003, 0.02) * (t_of(0.2) < 0.08), at(square(150, 0.2) * env(int(0.2 * SR), 0.003, 0.05), 0.11)), 0.55)
    save("chat", mix(blip(1175, 0.08, 30), at(blip(1568, 0.08, 30), 0.04)), 0.45)
    save("countdown", mix(blip(880, 0.2, 14), 0.3 * blip(1760, 0.2, 18)), 0.7)
    save("round_start", mix(note(392, 0.5, 4), at(note(523, 0.5, 4), 0.14), at(note(784, 0.9, 3), 0.28)), 0.8)
    save("round_win", mix(note(523, 0.3), at(note(659, 0.3), 0.14), at(note(784, 0.3), 0.28), at(note(1047, 1.0, 3), 0.42), at(note(784, 1.0, 3), 0.42) * 0.6), 0.8)
    save("round_lose", mix(note(392, 0.5, 4), at(note(330, 0.5, 4), 0.2), at(note(262, 1.0, 3), 0.4), at(note(196, 1.0, 3), 0.4) * 0.6), 0.75)
    music()


def music():
    sr = 22050
    bpm = 96
    beat = 60.0 / bpm
    bars = 8
    total = int(bars * 4 * beat * sr)
    out = np.zeros(total + sr)
    chords = [[261.6, 329.6, 392.0], [220.0, 261.6, 329.6], [174.6, 220.0, 261.6], [196.0, 246.9, 392.0]]
    pent = [523.3, 587.3, 659.3, 784.0, 880.0, 1046.5]

    def tone(f, sec, k):
        t = np.arange(int(sec * sr)) / sr
        s = np.sin(2 * np.pi * f * t) + 0.25 * np.sin(4 * np.pi * f * t)
        e = np.exp(-t * k)
        a = int(0.01 * sr)
        e[:a] *= np.linspace(0, 1, a)
        return s * e

    for bar in range(bars):
        ch = chords[bar % 4]
        start = int(bar * 4 * beat * sr)
        for f in ch:
            s = tone(f / 2, 4 * beat, 0.5) * 0.22
            out[start:start + len(s)] += s
        for b in range(8):
            f = pent[int(rng.integers(0, len(pent)))] if b % 2 == 0 or rng.random() < 0.4 else None
            if f:
                s = tone(f, beat, 3.5) * 0.16
                p = start + int(b * beat / 2 * sr)
                out[p:p + len(s)] += s
    wrap = out[total:]
    out = out[:total]
    out[:len(wrap)] += wrap[:len(out)]
    out /= np.max(np.abs(out))
    save("music_loop", out * 0.5, 0.5, sr)


if __name__ == "__main__":
    build()
