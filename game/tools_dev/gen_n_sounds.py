"""Generates the weapon and zombie sounds assets/sounds/n_*.wav (numpy only), reusing the helpers of gen_sounds.py.
Run:  python tools_dev/gen_n_sounds.py"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_sounds as g  # noqa: E402
from gen_sounds import SR, noise, lowpass, decay, env, mix, at, blip, sweep, saw_sweep, sine, save  # noqa: E402


def hp(x, cutoff):
    return x - lowpass(x, cutoff)


def crack(sec, k, cut):
    n = noise(sec)
    return lowpass(n, cut) * decay(len(n), k)


def build():
    os.makedirs(g.OUT, exist_ok=True)
    # shotgun: wide noise burst with a low thump
    save("n_shotgun", mix(crack(0.5, 9, 4500) * 1.2, blip(95, 0.35, 11, 45) * 1.2, crack(0.08, 40, 9000)), 0.95)
    save("n_rifle", mix(crack(0.28, 16, 6000) * 1.1, blip(140, 0.18, 22, 60) * 0.9, hp(crack(0.05, 70, 12000), 3000) * 0.8), 0.9)
    save("n_sniper", mix(crack(0.9, 6, 3500) * 1.2, blip(70, 0.7, 7, 35) * 1.3, hp(crack(0.06, 60, 14000), 4000), at(crack(0.5, 7, 1500) * 0.4, 0.12)), 0.98)
    save("n_launcher", mix(crack(0.35, 8, 2500), blip(110, 0.4, 9, 40) * 1.2, at(lowpass(noise(0.6), 1200) * decay(int(0.6 * SR), 5), 0.05) * 0.6), 0.95)
    s = sweep(500, 260, 0.14)
    save("n_throw", mix(lowpass(noise(0.25), 1800) * env(int(0.25 * SR), 0.06, 0.12) * 0.5, s * decay(len(s), 18) * 0.25), 0.55)
    n = noise(0.22)
    swing = hp(lowpass(n, 3500), 400) * np.sin(np.linspace(0, np.pi, len(n))) ** 2
    save("n_swing", swing, 0.65)
    save("n_melee_hit", mix(lowpass(noise(0.14), 2200) * decay(int(0.14 * SR), 30), blip(170, 0.14, 26, 70) * 1.1), 0.9)
    save("n_reload", mix(blip(1800, 0.03, 120), at(blip(900, 0.05, 80), 0.07) * 0.9, at(mix(blip(300, 0.07, 60), crack(0.05, 70, 3000)), 0.36) * 1.1,
                         at(blip(1200, 0.03, 120), 0.5) * 0.8, at(mix(blip(420, 0.05, 80), crack(0.04, 80, 3500)), 0.62)), 0.7)
    save("n_empty", mix(blip(2200, 0.02, 150), at(blip(1500, 0.03, 120), 0.015) * 0.5), 0.45)
    save("n_use", mix(lowpass(noise(0.4), 900) * env(int(0.4 * SR), 0.1, 0.2) * 0.4, blip(400, 0.3, 6, 700) * 0.4), 0.45)
    save("n_equip", mix(blip(600, 0.05, 80), at(crack(0.04, 70, 3000), 0.04) * 0.8), 0.45)
    # zombies: gravelly saw voice with vibrato, low formant
    def voice(f0, f1, sec, k):
        s = saw_sweep(f0, f1, sec)
        t = np.arange(len(s)) / SR
        s = s * (1 + 0.35 * np.sin(2 * np.pi * 9 * t))
        s = lowpass(s, 700) * 1.4 + 0.5 * lowpass(noise(sec), 500)
        return s * decay(len(s), k) * env(len(s), 0.05, 0.2)
    save("n_zgroan_a", voice(95, 70, 1.1, 1.8), 0.7)
    save("n_zgroan_b", voice(120, 85, 0.9, 2.2) + 0.4 * voice(180, 130, 0.9, 3)[:len(voice(120, 85, 0.9, 2.2))], 0.7)
    save("n_zattack", mix(voice(160, 260, 0.35, 5) * 1.2, crack(0.12, 25, 2500)), 0.8)
    save("n_zdeath", mix(voice(150, 40, 0.9, 3), at(lowpass(noise(0.3), 800) * decay(int(0.3 * SR), 14), 0.5) * 0.7), 0.85)
    save("n_zwindup", voice(110, 190, 0.5, 4) * 0.8, 0.55)


if __name__ == "__main__":
    build()
