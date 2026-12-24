"""Measures every sound file of the game and writes docs/SOUND_TABLE.md: peak and RMS in dBFS, centroid, band shares, loop seam, per
group, with the trim the game applies (audio/sfx.gd TRIM). Also prints suggested trims (--trims) and the gun comparison with pictures.
Run: python tools_dev/snd_table.py [--trims] [--pics <folder>]   (numpy, Pillow and .tools/ffmpeg needed)."""
import os, re, sys, glob
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import snd_lib as S

GAME = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SND = os.path.join(GAME, "assets", "sounds")
DOCS = os.path.join(os.path.dirname(GAME), "docs")

# group -> (Sfx names, peak target dBFS after trim, RMS target dBFS after trim): the trim satisfies both, never more than 0
GROUPS = [
    ("Interface", ["click", "hover", "toggle", "chat", "countdown", "coin", "pickup", "error", "deny"], -8.0, -16.0),
    ("Stingers", ["round_start", "round_win", "round_lose"], -6.0, -17.0),
    ("Tools", ["tool", "spawn", "remove", "weld", "rope", "physgun_grab", "physgun_release", "punt", "freeze", "unfreeze", "undo", "rotate", "snap"], -8.0, -18.0),
    ("Body and blocks", ["jump", "land", "step", "place"], -9.0, -22.0),
    ("Breaks and impacts", ["break", "impact"], -6.0, -20.0),
    ("Hits", ["hit"], -9.0, -20.0),
    ("Kill", ["kill"], -10.5, -22.0),
    ("Damage", ["hurt", "death"], -6.0, -17.0),
    ("Explosion", ["explode"], -3.0, -15.0),
    ("Vehicle one-shots", ["horn", "veh_enter", "veh_exit", "engine_start", "engine_stop", "skid", "engine"], -8.0, -18.0),
]
LOOPS = ["physgun_hum", "physgun_strain", "engine_lo", "engine_hi", "engine_bike_lo", "engine_bike_hi", "engine_whine", "tyre_roll", "horn_loop",
         "mach_belt", "mach_press", "mach_water", "mach_steam", "mach_gen", "mach_drill", "music"]


def read_map():
    text = open(os.path.join(GAME, "audio", "sfx.gd"), encoding="utf8").read()
    a = text.index("const MAP := {"); b = text.index("const POOL_2D")
    m = {}
    for k, v in re.findall(r'"([A-Za-z0-9_]+)":\s*\[([^\]]*)\]', text[a:b]):
        m[k] = re.findall(r'"([^"]+)"', v)
    trims = {}
    tm = re.search(r"const TRIM := \{(.*?)\}", text, re.S)
    if tm:
        for k, v in re.findall(r'"([A-Za-z0-9_]+)":\s*(-?[0-9.]+)', tm.group(1)): trims[k] = float(v)
    return m, trims


PADDED = set()   # files whose last sample repeats the first (wave 3 loops, see snd_wave3.py out(loop=True)): the loop is the file without it


def measure(path):
    x, sr = S.load(path)
    return {"x": x, "sr": sr, "dur": len(x) / sr, "pk": S.peak_db(x), "rms": S.rms_db(x), "cen": S.centroid_power(x, sr), "bands": S.bands(x, sr), "seam": S.loop_seam(x[:-1] if os.path.basename(path) in PADDED else x)}


def d40(x, sr):
    w = max(int(sr * 0.005), 1); n = len(x) // w
    if n < 2: return 0.0
    env = np.sqrt(np.mean(x[:n * w].reshape(n, w) ** 2, axis=1))
    idx = np.where(env > env.max() * 10 ** (-40 / 20))[0]
    return (idx[-1] + 1) * w / sr if len(idx) else 0.0


def main():
    args = sys.argv[1:]
    mp, trims = read_map()
    for n in LOOPS:
        if n != "music":
            for f in mp.get(n, []): PADDED.add(f)
    file_name = {}
    for n, fl in mp.items():
        for f in fl: file_name[f] = n
    rows = []   # dict per file
    for path in sorted(glob.glob(SND + "/**/*", recursive=True)):
        if not path.lower().endswith((".wav", ".ogg")): continue
        rel = os.path.relpath(path, SND).replace("\\", "/")
        m = measure(path); m["rel"] = rel
        m["name"] = file_name.get(rel, "")
        rows.append(m)
    by_rel = {r["rel"]: r for r in rows}

    if "--trims" in args:
        for g, names, target, rt in GROUPS:
            for n in names:
                rs = [by_rel[f] for f in mp.get(n, []) if f in by_rel]
                if rs:
                    print('"%s": %.1f,' % (n, min(0.0, round(min(target - max(r["pk"] for r in rs), rt - max(r["rms"] for r in rs)), 1))), end=" ")
        print()
        return

    def trim_of(r): return trims.get(r["name"], 0.0)

    o = []
    o.append("# Sound table\n")
    o.append("Every sound file of the game, measured by `game/tools_dev/snd_table.py` (peak and RMS in dBFS, spectral centroid, share of the energy in four bands). "
             "RMS is taken over the part of the sound above 1 % of its own peak, so a short sound is not diluted by silence. The trim column is what `audio/sfx.gd` (`TRIM`) adds "
             "to the name when it plays; the master bus has a hard limiter at -1.5 dBFS. Sizes: see the end.\n")
    o.append("Targets after trim, peak / RMS in dBFS: interface -8 / -16, tools -8 / -18, body and blocks -9 / -22, breaks and impacts -6 / -20, hits -9 / -20, kill -10.5 / -22 (a small chime, no louder on average than the guns), damage -6 / -17, "
             "explosion -3 / -15, vehicle one-shots -8 / -18, stingers -6 / -17; gun near layers peak -2.5 to -8.5 by size of the gun. Loops are quiet beds: RMS about -18 (engines) and -26 (machines).\n")
    o.append("The material sounds in `mat/` are levelled in code by `MatSound` (steps -15 dB, hits -9, breaks -3, scrapes -14, fire -12), so their raw peaks below are not what the player hears; "
             "footsteps add +6 dB to that, walking about -17 dBFS at the foot, sprinting about -11, an enemy 2.5 dB more.\n")
    o.append("## By group (after trim)\n")
    o.append("| Group | Files | Peak min..max dBFS | RMS min..max dBFS |\n|---|---|---|---|")
    grouped = set()
    for g, names, target, _rt in GROUPS:
        rs = [by_rel[f] for n in names for f in mp.get(n, []) if f in by_rel]
        for r in rs: grouped.add(r["rel"])
        if rs:
            tp = [r["pk"] + trim_of(r) for r in rs]; tr = [r["rms"] + trim_of(r) for r in rs]
            o.append("| %s | %d | %.1f .. %.1f | %.1f .. %.1f |" % (g, len(rs), min(tp), max(tp), min(tr), max(tr)))
    lp = [by_rel[f] for n in LOOPS for f in mp.get(n, []) if f in by_rel]
    if lp:
        o.append("| Loops | %d | %.1f .. %.1f | %.1f .. %.1f |" % (len(lp), min(r["pk"] for r in lp), max(r["pk"] for r in lp), min(r["rms"] for r in lp), max(r["rms"] for r in lp)))
    voices = [r for r in rows if r["rel"].startswith("voice/")]
    near = [r for r in voices if "_far_" not in r["rel"]]; far = [r for r in voices if "_far_" in r["rel"]]
    o.append("| Gun, reload and swing voices (near) | %d | %.1f .. %.1f | %.1f .. %.1f |" % (len(near), min(r["pk"] for r in near), max(r["pk"] for r in near), min(r["rms"] for r in near), max(r["rms"] for r in near)))
    o.append("| Gun far layers | %d | %.1f .. %.1f | %.1f .. %.1f |" % (len(far), min(r["pk"] for r in far), max(r["pk"] for r in far), min(r["rms"] for r in far), max(r["rms"] for r in far)))
    mat = [r for r in rows if r["rel"].startswith("mat/")]
    o.append("| Material sounds (mat/) | %d | %.1f .. %.1f | %.1f .. %.1f |" % (len(mat), min(r["pk"] for r in mat), max(r["pk"] for r in mat), min(r["rms"] for r in mat), max(r["rms"] for r in mat)))
    o.append("")

    # guns compared
    o.append("## Pistol, submachine gun and rifle told apart (no one can listen here, so these are measured)\n")
    o.append("Near layer, mean of the three takes. `time to -40 dB` is how long the sound stays audible after the crack; `centroid` is the centre of the spectrum; "
             "the bands are the share of the energy below 250 Hz, 250 Hz to 1 kHz, 1 to 4 kHz and above 4 kHz in the first 250 ms. The centroid is the centre of the power spectrum of "
             "the first 250 ms (Hann window, Hz): `snd_lib.centroid_power`, and the same computation runs in the engine on the imported samples (`tests/snd_wave3.gd`), so the doc and the test agree. The picture next to this file "
             "(`docs/polish/snd_guns_spectra.png`) shows the third-octave spectra of the crack and the decay curves.\n")
    o.append("| Weapon | Voice | Takes | Peak dBFS | RMS dBFS | Time to -40 dB | Centroid Hz | Low / lowmid / mid / high % | Far layer peak | Far length |\n|---|---|---|---|---|---|---|---|---|---|")
    W = [("Blaster (pistol)", "blaster"), ("Repeater (carbine)", "repeater"), ("Bee SMG", "smg"), ("Field Rifle", "rifle"), ("Longshot (bolt rifle)", "sniper"),
         ("Scattergun (shotgun)", "shotgun"), ("Thumper (launcher)", "launcher"), ("Grenade throw", "throw"), ("Knife swing", "swing_knife"), ("Bat swing", "swing_bat"), ("Axe swing", "swing_axe")]
    cens = {}
    for label, v in W:
        ns = [r for r in rows if re.match(r"voice/%s/%s_\d\.wav$" % (v, v), r["rel"])]
        fs = [r for r in rows if re.match(r"voice/%s/%s_far_\d\.wav$" % (v, v), r["rel"])]
        if not ns: continue
        cen = np.mean([S.centroid_power(r["x"], r["sr"]) for r in ns]); cens[v] = cen
        bd = np.mean([S.bands(r["x"][:int(r["sr"] * 0.25)], r["sr"]) for r in ns], axis=0)
        o.append("| %s | `%s` | %d | %.1f | %.1f | %.2f s | %.0f | %d / %d / %d / %d | %s | %s |" % (
            label, v, len(ns), np.mean([r["pk"] for r in ns]), np.mean([r["rms"] for r in ns]), np.mean([d40(r["x"], r["sr"]) for r in ns]), cen, *[int(round(b)) for b in bd],
            ("%.1f" % np.mean([r["pk"] for r in fs])) if fs else "-", ("%.1f s" % np.mean([r["dur"] for r in fs])) if fs else "-"))
    o.append("")
    o.append("How they differ: the pistol is a sharp crack with a short body (about 0.17 s, centroid near %.1f kHz, almost nothing below 150 Hz); the SMG is a thin, high snap that is gone in 0.08 s (centroid %.1f kHz, nothing below 600 Hz), "
             "so thirteen shots a second stay separate; the rifle has a low thump under the crack (a quarter of its energy below 250 Hz, centroid %.1f kHz) and stays audible for 0.3 s. The bolt rifle and the shotgun are "
             "lower and longer still; the launcher is a thump with no crack at all (97 %% below 250 Hz). The three weapons the player fires most are %.0f, %.0f and %.0f Hz in centroid (first 250 ms, power spectrum), 0.17, 0.08 and 0.32 s long, and 5.5, 8.6 and 3.6 dB under full scale: apart in pitch, in length and in level.\n"
             % (cens["blaster"] / 1000, cens["smg"] / 1000, cens["rifle"] / 1000, cens["blaster"], cens["smg"], cens["rifle"]))

    # full table
    o.append("## Every file\n")
    o.append("Seam = the jump from the last sample to the first in units of the usual step inside the sound (1 = as smooth as anywhere; above about 6, or bigger than 99.5 % of the ordinary steps, a loop clicks: tests/snd_wave3.gd checks both on the imported samples; the roughest is `physgun_strain`, a noisy whine, at 4.1). Only loops matter.\n")
    o.append("| File | Name | Dur s | Peak | RMS | Trim | Peak after trim | Centroid Hz (first 250 ms) | Bands % (<250, <1k, <4k, >4k) | Seam |\n|---|---|---|---|---|---|---|---|---|---|")
    for r in rows:
        isloop = r["name"] in LOOPS
        o.append("| `%s` | %s | %.2f | %.1f | %.1f | %s | %.1f | %.0f | %s | %s |" % (
            r["rel"], ("`%s`" % r["name"]) if r["name"] else "", r["dur"], r["pk"], r["rms"], ("%.1f" % trim_of(r)) if trim_of(r) else "", r["pk"] + trim_of(r), r["cen"],
            " / ".join("%d" % round(b) for b in r["bands"]), ("%.1f" % r["seam"]) if isloop else ""))
    tot = sum(os.path.getsize(p) for p in glob.glob(SND + "/**/*", recursive=True) if p.lower().endswith((".wav", ".ogg")))
    o.append("\nSound files: %d, %.1f MB in `assets/sounds`. Wave 3 added about 4.0 MB of new files and removed 0.5 MB of unused ones (net +3.5 MB)." % (len(rows), tot / 1e6))
    open(os.path.join(DOCS, "SOUND_TABLE.md"), "w", encoding="utf8", newline="\n").write("\n".join(o) + "\n")
    print("wrote", os.path.join(DOCS, "SOUND_TABLE.md"), len(rows), "files")

    if "--pics" in args:
        import snd_plot as P
        pdir = args[args.index("--pics") + 1]; os.makedirs(pdir, exist_ok=True)
        items = []
        for label, v in W[:7]:
            r = by_rel.get("voice/%s/%s_1.wav" % (v, v))
            if r: items.append((v, r["x"], r["sr"]))
        P.spectra_plot(items, os.path.join(pdir, "snd_guns_spectra.png"), title="Gun cracks: third-octave spectra of the first 46 ms (take 1), each scaled to its own peak")
        P.envelope_plot(items, os.path.join(pdir, "snd_guns_decay.png"), 0.5, title="Gun decay: level in dBFS over time (take 1)")
        print("pictures in", pdir)


if __name__ == "__main__":
    main()
