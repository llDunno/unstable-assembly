#!/usr/bin/env python3
"""Unstable Assembly trailer editor. One command:  python game/trailer/edit.py   (run from the repo root or anywhere)

Reads game/trailer/cutlist.txt, the raw takes in trailer_out/raw/<ID>.mp4 and the music bed trailer_out/music.wav,
and writes build/trailer/trailer_music.mp4 and build/trailer/trailer_game_sounds.mp4 (1920x1080, 60 fps, exactly 60.0 s,
H.264 yuv420p + AAC, faststart). Options: --out DIR, --skip-checks, --keep (keep work files), --enc NAME.
Only the game's own sound is used (no outside sounds); the music is the project's generated bed."""
import argparse, json, os, re, shlex, subprocess, sys, glob, shutil

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))          # repo / worktree root
FPS = 60
TOTAL = 60.0
HANDLE = 0.5
FONT_CAP = "game/assets/fonts/BarlowCondensed-Bold.ttf"          # relative: ffmpeg runs with cwd=ROOT (no drive colon in filters)
AMBER = "0xFFB000"
TARGET_LUFS = -16.0
SHOT_LUFS = -18.0                                                # per-shot game audio target before the mix

def find_tool(name):
    pats = [os.path.join(ROOT, "..", "..", "ffmpeg", "win64", "*", "bin", name + ".exe"),
            os.path.join(ROOT, "..", "ffmpeg", "win64", "*", "bin", name + ".exe"),
            os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../.tools/ffmpeg/win64/*/bin/") + name + ".exe"]
    for p in pats:
        g = sorted(glob.glob(p))
        if g: return g[-1]
    return shutil.which(name) or name

FF, FP = find_tool("ffmpeg"), find_tool("ffprobe")

def run(args, capture=False):
    r = subprocess.run(args, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0:
        sys.exit("FAILED: " + " ".join(shlex.quote(a) for a in args[:6]) + " ...\n" + r.stderr[-2500:])
    return r.stderr + r.stdout

def parse_cutlist(path):
    shots = []
    for ln in open(path, encoding="utf-8"):
        ln = ln.split("#", 1)[0].strip() if not ln.lstrip().startswith("#") else ""
        if not ln: continue
        t = shlex.split(ln)
        s = {"id": t[0], "start": float(t[1]), "dur": float(t[2]), "off": HANDLE, "cap": "", "cs": 0.3, "ce": 0.0,
             "tail": 0.0, "zoom": 1.0, "gain": 0.0, "title": "", "ts": 0.5, "te": 3.0, "cpos": "bl"}
        for kv in t[3:]:
            k, v = kv.split("=", 1)
            s[k] = v if k in ("cap", "title", "cpos") else float(v)
        if s["cap"] and s["ce"] <= 0: s["ce"] = s["dur"] - 0.2
        shots.append(s)
    return shots

def check_modes():
    txt = open(os.path.join(ROOT, "game", "core", "registry.gd"), encoding="utf-8").read()
    body = re.search(r"const MODES := \{(.*?)\n\}", txt, re.S).group(1)
    n = len(re.findall(r'^\t"[a-z_0-9]+":', body, re.M))
    assert n >= 21, "Registry.MODES has only %d entries, '20+ MODES' would not be true" % n
    return n

def validate(shots, raw):
    t = 0.0
    for s in shots:
        assert abs(s["start"] - t) < 1e-6, "%s starts at %s, expected %s (hole or overlap)" % (s["id"], s["start"], t)
        assert abs(s["start"] * 2 - round(s["start"] * 2)) < 1e-6 and abs(s["dur"] * 2 - round(s["dur"] * 2)) < 1e-6, s["id"] + " off the 0.5 s grid"
        f = raw(s["id"]); assert os.path.exists(f), "missing " + f
        d = float(run([FP, "-v", "error", "-select_streams", "v:0", "-show_entries", "stream=duration", "-of", "csv=p=0", f]).strip().splitlines()[0])
        assert s["off"] >= 0 and s["off"] + s["dur"] <= d + 1e-3, "%s: window %.2f+%.2f exceeds file %.2f" % (s["id"], s["off"], s["dur"], d)
        assert s["tail"] <= HANDLE
        t += s["dur"]
    assert abs(t - TOTAL) < 1e-6, "cut list totals %.3f s" % t

def measure_lufs(args_in, af):
    out = run([FF, "-hide_banner", "-nostats"] + args_in + ["-af", af + ",ebur128=peak=true", "-f", "null", "-"])
    tail = out[out.rfind("Summary:"):]
    i = float(re.search(r"I:\s+(-?[\d.]+|-inf)\s+LUFS", tail).group(1).replace("-inf", "-70"))
    m = re.search(r"Peak:\s+(-?[\d.]+|-inf) dBFS", tail)
    return i, (float(m.group(1)) if m and m.group(1) != "-inf" else -99.0)

def video_graph(shots, caps=True):
    L = []
    for i, s in enumerate(shots):
        z = s["zoom"]
        chain = "[%d:v]trim=start=%.4f:duration=%.4f,setpts=PTS-STARTPTS,fps=%d,scale=1920:1080:flags=lanczos,setsar=1" % (i, s["off"], s["dur"], FPS)
        if z != 1.0:
            chain += ",scale=w='1920*(1+(%.3f-1)*t/%.3f)':h=-2:eval=frame:flags=bicubic,crop=1920:1080:'(in_w-1920)/2':'(in_h-1080)/2'" % (z, s["dur"])
        # one light, identical grade for every shot: a touch of contrast and saturation, nothing more
        chain += ",curves=all='0/0 0.25/0.235 0.75/0.775 1/1',hue=s=1.06,format=yuv420p[v%d]" % i
        L.append(chain)
    L.append("".join("[v%d]" % i for i in range(len(shots))) + "concat=n=%d:v=1:a=0[vc]" % len(shots))
    last = "vc"
    k = 0
    M = 96                                                        # margin of the caption from the picture edge
    for s in shots:
        if not s["cap"]: continue
        a, b = s["start"] + s["cs"], s["start"] + s["ce"]
        fd = 3.0 / FPS                                            # a 3 frame snap in and out, on the beat, instead of a slow fade
        alpha = "if(lt(t,%.4f),0,if(lt(t,%.4f),(t-%.4f)/%.4f,if(lt(t,%.4f),1,if(lt(t,%.4f),(%.4f-t)/%.4f,0))))" % (a, a + fd, a, fd, b - fd, b, b, fd)
        txt = s["cap"].replace("'", "").replace(":", "\\:")
        pos = s["cpos"]
        x = {"l": str(M), "r": "w-text_w-%d" % M, "c": "(w-text_w)/2"}[pos[1] if len(pos) > 1 else "l"]
        y = {"t": str(M), "b": "h-text_h-%d" % (M + 10), "c": "(h-text_h)/2"}[pos[0]]
        if pos in ("bl", "br", "tl", "tr", "bc", "tc", "cc"): pass
        L.append("[%s]drawtext=fontfile=%s:text='%s':fontsize=118:fontcolor=%s:alpha='%s':x=%s:y=%s:"
                 "borderw=2:bordercolor=0x000000@0.35:shadowcolor=0x000000@0.65:shadowx=4:shadowy=4[c%d]" % (last, FONT_CAP, txt, AMBER, alpha, x, y, k))
        last = "c%d" % k; k += 1
    for s in shots:
        if not s["title"]: continue
        a, b = s["start"] + s["ts"], s["start"] + s["te"]
        alpha = "if(lt(t,%.3f),0,if(lt(t,%.3f),(t-%.3f)/0.35,1))" % (a, a + 0.35, a)
        L.append("[%s]drawtext=fontfile=%s:text='%s':fontsize=300:fontcolor=%s:alpha='%s':x=(w-text_w)/2:y=h*0.13:shadowcolor=0x000000@0.45:shadowx=5:shadowy=5[c%d]"
                 % (last, FONT_CAP, s["title"], AMBER, alpha, k))
        last = "c%d" % k; k += 1
    L.append("[%s]scale=in_range=auto:out_range=tv:out_color_matrix=bt709,format=yuv420p[vout]" % last)
    return ";\n".join(L)

SND = os.path.join(ROOT, "game", "assets", "sounds")
AMBIENCE_DB = -15.0                                              # the game's own outdoor ambience loop, a quiet bed under the whole film (no digital silence)

def parse_sfx(path, shots):
    """sfx.txt -> list of (file, absolute_start_s, gain_db). Files come from game/assets/sounds only."""
    by = {s["id"]: s for s in shots}; out = []
    if not os.path.exists(path): return out
    for ln in open(path, encoding="utf-8"):
        ln = ln.split("#", 1)[0].strip()
        if not ln: continue
        t = ln.split()
        sid, t0, files, g = t[0], float(t[1]), t[2].split(","), float(t[3])
        kv = dict(x.split("=") for x in t[4:])
        n, step = int(kv.get("n", 1)), float(kv.get("step", 0.1))
        if sid not in by: continue                                  # shot dropped from the cut list
        s = by[sid]
        for k in range(n):
            at = t0 + k * step
            if at >= s["dur"] - 0.02: continue
            f = files[k % len(files)]
            assert os.path.exists(os.path.join(SND, f)), "not a game sound: " + f
            out.append((f, s["start"] + at, g))
    return out

def audio_graph(shots, gains, cues, first_cue_input, amb_input):
    L = []; n = len(shots)
    ff = 1.0 / 30.0                                              # two frames at 60 fps
    for i, s in enumerate(shots):
        has_tail = s["tail"] > 0
        length = s["dur"] + s["tail"]
        fo = s["tail"] if has_tail else ff
        L.append("[%d:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,atrim=start=%.4f:duration=%.4f,asetpts=PTS-STARTPTS,"
                 "volume=%.2fdB,afade=t=in:d=%.4f,afade=t=out:st=%.4f:d=%.4f,adelay=%d|%d,apad=whole_dur=%.3f[a%d]"
                 % (i, s["off"], length, gains[i] + s["gain"], ff, length - fo, fo, round(s["start"] * 1000), round(s["start"] * 1000), TOTAL, i))
    parts = ["[a%d]" % i for i in range(n)]
    for j, (f, at, g) in enumerate(cues):
        L.append("[%d:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,volume=%.2fdB,adelay=%d|%d,apad=whole_dur=%.3f[q%d]"
                 % (first_cue_input + j, g, round(at * 1000), round(at * 1000), TOTAL, j))
        parts.append("[q%d]" % j)
    L.append("[%d:a]aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo,atrim=0:%.3f,asetpts=PTS-STARTPTS,volume=%.1fdB,afade=t=in:d=0.4,apad=whole_dur=%.3f[amb]"
             % (amb_input, TOTAL, AMBIENCE_DB, TOTAL))
    parts.append("[amb]")
    L.append("".join(parts) + "amix=inputs=%d:normalize=0:duration=longest,atrim=0:%.3f,asetpts=PTS-STARTPTS,"
             "acompressor=threshold=0.18:ratio=2.5:attack=6:release=140:makeup=1[game]" % (len(parts), TOTAL))
    return ";\n".join(L)

def pick_encoder(forced):
    cands = [forced] if forced else ["h264_nvenc", "h264_mf", "libopenh264"]
    for e in cands:
        args = {"h264_nvenc": ["-c:v", "h264_nvenc", "-preset", "p7", "-rc", "vbr", "-cq", "17", "-b:v", "0", "-maxrate", "40M", "-bf", "2", "-profile:v", "high"],
                "h264_mf": ["-c:v", "h264_mf", "-b:v", "30M", "-rate_control", "cbr"],
                "libopenh264": ["-c:v", "libopenh264", "-b:v", "30M", "-allow_skip_frames", "0", "-profile:v", "high"]}[e]
        r = subprocess.run([FF, "-v", "error", "-f", "lavfi", "-i", "testsrc2=size=1920x1080:rate=60:duration=0.5", "-pix_fmt", "yuv420p"] + args + ["-f", "null", "-"],
                           cwd=ROOT, capture_output=True, text=True)
        if r.returncode == 0: return e, args
    sys.exit("no usable H.264 encoder")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "..", "..", "..", "build", "trailer"))
    ap.add_argument("--cutlist", default=os.path.join(HERE, "cutlist.txt"))
    ap.add_argument("--enc", default="")
    ap.add_argument("--keep", action="store_true")
    ap.add_argument("--skip-checks", action="store_true")
    a = ap.parse_args()
    out = os.path.abspath(a.out); os.makedirs(out, exist_ok=True)
    work = os.path.join(ROOT, "trailer_out", "edit_work"); os.makedirs(work, exist_ok=True)
    raw = lambda i: os.path.join(ROOT, "trailer_out", "raw", i + ".mp4")
    music = os.path.join(ROOT, "trailer_out", "music.wav")
    shots = parse_cutlist(a.cutlist)
    validate(shots, raw)
    assert os.path.exists(music), "missing music bed (run game/tools_dev/gen_trailer_music.py)"
    modes = check_modes(); print("Registry.MODES entries:", modes, "-> '20+ MODES' is true")

    # 1. per-shot game audio level (cut window only), gain toward a common level, only where there is real sound
    gains = []
    for s in shots:
        lufs, pk = measure_lufs(["-ss", "%.4f" % s["off"], "-t", "%.4f" % s["dur"], "-i", raw(s["id"])], "aresample=48000")
        g = 0.0 if lufs < -55 else max(-10.0, min(12.0, SHOT_LUFS - lufs))
        gains.append(g); s["lufs"] = lufs
        print("  %s game audio %.1f LUFS -> gain %+.1f dB" % (s["id"], lufs, g))

    inputs = []
    for s in shots: inputs += ["-i", raw(s["id"])]

    # 2. video, encoded once
    vg = os.path.join(work, "video.fcs"); open(vg, "w", encoding="utf-8").write(video_graph(shots))
    enc, encargs = pick_encoder(a.enc); print("encoder:", enc)
    vid = os.path.join(work, "video_only.mp4")
    run([FF, "-y", "-hide_banner", "-loglevel", "error"] + inputs + ["-filter_complex_script", vg, "-map", "[vout]", "-r", str(FPS)] + encargs +
        ["-pix_fmt", "yuv420p", "-color_range", "tv", "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709", "-an", "-t", "%.3f" % TOTAL, "-movflags", "+faststart", vid])

    # 3. game track
    cues = parse_sfx(os.path.join(HERE, "sfx.txt"), shots)
    ain = list(inputs)
    for f, at, g in cues: ain += ["-i", os.path.join(SND, f)]
    ain += ["-stream_loop", "-1", "-i", os.path.join(SND, "ambience.ogg")]
    ag = os.path.join(work, "audio.fcs"); open(ag, "w", encoding="utf-8").write(audio_graph(shots, gains, cues, len(shots), len(shots) + len(cues)))
    game = os.path.join(work, "game.wav")
    print("sound cues from the game's own files:", len(cues))
    run([FF, "-y", "-hide_banner", "-loglevel", "error"] + ain + ["-filter_complex_script", ag, "-map", "[game]", "-ar", "48000", "-c:a", "pcm_f32le", game])

    # 4. two mixes
    mix_music = os.path.join(work, "mix_music.wav")
    hit = os.path.join(SND, "explode.wav")
    duck = ("[1:a]volume='if(lt(t,8),1.9,1)':eval=frame[mu];[2:a]aresample=48000,aformat=channel_layouts=stereo,lowpass=f=140,volume=-3dB,apad=whole_dur=%.3f[hit];"
            "[mu][0:a]sidechaincompress=threshold=0.035:ratio=3:attack=4:release=220:level_sc=1.0:makeup=1[m];"
            "[0:a][m][hit]amix=inputs=3:normalize=0:duration=longest,atrim=0:%.3f,asetpts=PTS-STARTPTS[o]" % (TOTAL, TOTAL))
    run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", game, "-i", music, "-i", hit, "-filter_complex", duck, "-map", "[o]", "-ar", "48000", "-c:a", "pcm_f32le", mix_music])
    results = {}
    for name, src in (("trailer_music", mix_music), ("trailer_game_sounds", game)):
        g = 0.0; lim = "alimiter=limit=0.80:attack=2:release=60:level=disabled"
        for it in range(4):                                        # loudness first, then limiter, then re-measure the result
            filt = "volume=%.2fdB,%s" % (g, lim)
            lufs, pk = measure_lufs(["-i", src], filt)
            if abs(lufs - TARGET_LUFS) < 0.25: break
            g += TARGET_LUFS - lufs
        wav = os.path.join(work, name + ".wav")
        run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", src, "-af", filt + ",apad=whole_dur=%.3f,atrim=0:%.3f" % (TOTAL, TOTAL), "-ar", "48000", "-c:a", "pcm_f32le", wav])
        dst = os.path.join(out, name + ".mp4")
        run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", vid, "-i", wav, "-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-b:a", "256k", "-ar", "48000",
             "-t", "%.3f" % TOTAL, "-movflags", "+faststart", dst])
        results[name] = (dst, lufs, g)
        print("%s: gain %+.1f dB, %.1f LUFS before final stage" % (name, g, lufs))
    json.dump({k: v[0] for k, v in results.items()}, open(os.path.join(work, "outputs.json"), "w"))
    if not a.skip_checks:
        import verify
        for k, v in results.items(): verify.check(v[0], work)
        sheet = os.path.join(out, "contact_sheet.jpg")                # one frame every half second of the music version, 12 x 10
        run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", results["trailer_music"][0], "-vf", "fps=2,scale=320:-1,tile=12x10:padding=2:margin=2", "-frames:v", "1", "-q:v", "3", sheet])
        print("contact sheet:", sheet)
    if not a.keep:
        for f in (vid, game, mix_music): pass                       # work files are small enough to keep for the report scripts
    print("done:", out)

if __name__ == "__main__":
    sys.path.insert(0, HERE)
    main()
