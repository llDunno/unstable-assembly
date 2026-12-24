"""Checks for a finished trailer file: ffprobe facts, loudness and true peak, black and frozen frame detection, contact sheet (one frame per 0.5 s)."""
import os, re, subprocess, sys, json
import edit

def check(path, work):
    ff, fp = edit.FF, edit.FP
    name = os.path.splitext(os.path.basename(path))[0]
    j = json.loads(edit.run([fp, "-v", "error", "-show_entries", "stream=codec_name,codec_type,width,height,r_frame_rate,pix_fmt,duration,nb_frames,sample_rate,channels:format=duration", "-of", "json", path]))
    v = [s for s in j["streams"] if s["codec_type"] == "video"][0]; a = [s for s in j["streams"] if s["codec_type"] == "audio"][0]
    print("[%s] %s %sx%s %s %s %s frames, audio %s %s Hz, container %.3f s, video %.3f s, audio %.3f s" % (
        name, v["codec_name"], v["width"], v["height"], v["r_frame_rate"], v["pix_fmt"], v.get("nb_frames"), a["codec_name"], a["sample_rate"],
        float(j["format"]["duration"]), float(v["duration"]), float(a["duration"])))
    assert abs(float(v["duration"]) - 60.0) <= 0.05 and abs(float(j["format"]["duration"]) - 60.0) <= 0.1
    assert v["width"] == 1920 and v["height"] == 1080 and v["pix_fmt"] == "yuv420p"
    out = edit.run([ff, "-hide_banner", "-nostats", "-i", path, "-af", "ebur128=peak=true", "-f", "null", "-"])
    tail = out[out.rfind("Summary:"):]
    print("   loudness I=%s LUFS, true peak=%s dBTP" % (re.search(r"I:\s+(\S+) LUFS", tail).group(1), re.search(r"Peak:\s+(\S+) dBFS", tail).group(1)))
    bl = edit.run([ff, "-hide_banner", "-nostats", "-i", path, "-vf", "blackdetect=d=0.04:pix_th=0.10,freezedetect=n=-60dB:d=0.4", "-an", "-f", "null", "-"])
    ev = [l.strip() for l in bl.splitlines() if "black_start" in l or "freeze_start" in l or "freeze_end" in l]
    print("   black/frozen events:", ev if ev else "none")
    sheet = os.path.join(work, name + "_sheet.png")
    edit.run([ff, "-y", "-hide_banner", "-loglevel", "error", "-i", path, "-vf", "fps=2,scale=240:-1,tile=12x10:padding=2", "-frames:v", "1", sheet])
    print("   contact sheet:", sheet)
