"""Shared helpers of the sound tools: decode any file with ffmpeg to mono float32, write 16 bit WAV, measure.
ffmpeg is looked up in .tools/ffmpeg (not in git). Usage: import snd_lib as S."""
import glob, os, subprocess, wave
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = HERE
while ROOT and not os.path.isdir(os.path.join(ROOT, ".tools")) and os.path.dirname(ROOT) != ROOT:
    ROOT = os.path.dirname(ROOT)
if "/.tools/work/" in ROOT.replace("\\", "/"):
    ROOT = ROOT.replace("\\", "/").split("/.tools/work/")[0]
FFMPEG = (glob.glob(os.path.join(ROOT, ".tools", "ffmpeg", "**", "ffmpeg.exe"), recursive=True) or ["ffmpeg"])[0]
PACKS = os.path.join(ROOT, ".tools", "dl", "packs")


def load(path, sr=None):
    """Mono float32 array and its sample rate (resampled to `sr` when given)."""
    cmd = [FFMPEG, "-v", "error", "-i", path, "-ac", "1", "-f", "f32le"]
    if sr: cmd += ["-ar", str(sr)]
    cmd += ["-"]
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    if not sr:
        info = subprocess.run([FFMPEG, "-hide_banner", "-i", path], capture_output=True).stderr.decode("utf8", "replace")
        import re
        m = re.search(r"(\d+) Hz", info)
        sr = int(m.group(1)) if m else 44100
    return np.frombuffer(raw, dtype="<f4").astype(np.float64), sr


def save(path, x, sr):
    x = np.clip(np.asarray(x, dtype=np.float64), -1.0, 1.0)
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr)
        w.writeframes((x * 32767.0).astype("<i2").tobytes())


def db(v):
    return 20.0 * np.log10(max(float(v), 1e-9))


def peak_db(x): return db(np.max(np.abs(x))) if len(x) else -120.0


def rms_db(x):
    """RMS of the part of the sound that is above -40 dB of its own peak (the tail of silence does not dilute a short sound)."""
    if len(x) == 0: return -120.0
    pk = np.max(np.abs(x))
    if pk < 1e-6: return -120.0
    live = x[np.abs(x) > pk * 0.01]
    return db(np.sqrt(np.mean(live ** 2)))


def centroid(x, sr):
    if len(x) < 64: return 0.0
    s = np.abs(np.fft.rfft(x * np.hanning(len(x))))
    f = np.fft.rfftfreq(len(x), 1.0 / sr)
    t = s.sum()
    return float((s * f).sum() / t) if t > 0 else 0.0


def centroid_power(x, sr, seconds=0.25):
    """Centre of the power spectrum of the first `seconds` (Hann window, no padding): the gun figure of docs/SOUND_TABLE.md. tests/snd_wave3.gd
    computes the same on the imported samples, so the doc and the test show one number."""
    x = x[:int(sr * seconds)]
    if len(x) < 64: return 0.0
    p = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    f = np.fft.rfftfreq(len(x), 1.0 / sr)
    return float((p * f).sum() / p.sum()) if p.sum() > 0 else 0.0


BANDS = [("low <250", 0, 250), ("lowmid 250-1k", 250, 1000), ("mid 1-4k", 1000, 4000), ("high >4k", 4000, 1e9)]


def bands(x, sr):
    """Share of the energy in four bands, in percent."""
    if len(x) < 64: return [0, 0, 0, 0]
    s = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    f = np.fft.rfftfreq(len(x), 1.0 / sr)
    tot = s.sum() or 1.0
    return [float(s[(f >= a) & (f < b)].sum() / tot * 100.0) for _, a, b in BANDS]


def loop_seam(x):
    """The jump from the last sample to the first, in units of the typical sample-to-sample step (rms of the differences) inside the
    sound: 1 means the loop point is as smooth as any other place, above about 4 a click can be heard."""
    if len(x) < 32: return 0.0
    step = np.sqrt(np.mean(np.diff(x) ** 2)) + 1e-9
    return float(abs(x[0] - x[-1]) / step)


def fade(x, a=0, b=0):
    x = x.copy()
    if a: x[:a] *= np.linspace(0, 1, a)
    if b: x[-b:] *= np.linspace(1, 0, b)
    return x


def lowpass(x, sr, fc, order=2):
    """Cheap zero-phase one-pole cascade low pass through the FFT (fine for sound design)."""
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1.0 / sr)
    return np.fft.irfft(X / (1.0 + (f / fc) ** (2 * order)), len(x))


def highpass(x, sr, fc, order=2):
    return x - lowpass(x, sr, fc, order)


def bandpass(x, sr, lo, hi, order=2):
    return lowpass(highpass(x, sr, lo, order), sr, hi, order)


def resample_pitch(x, ratio):
    """Plays x `ratio` times faster (pitch up) by linear interpolation."""
    n = int(len(x) / ratio)
    return np.interp(np.arange(n) * ratio, np.arange(len(x)), x)


def to_sr(x, sr_from, sr_to):
    if sr_from == sr_to: return x
    return np.interp(np.arange(int(len(x) * sr_to / sr_from)) * (sr_from / sr_to), np.arange(len(x)), x)
