"""Markdown table of the wave 6 light measurement (game/tests/pl1l_light.gd), both views.
    python -I tools/light_table.py <picture folder> <after tag> [<before tag> [<medium tag> <low tag>]]
Columns: look of the map; for the eye view and the high view the mean luma, the share of near-black and near-white pixels after the change (eye also the contrast, p95-p5);
the sun elevation and azimuth; the eye and high mean before the change; the eye / high mean on Medium and Low when those tags are given.
Prints the range (min, max of the means) of the day maps at the end, so the text of docs/DESIGN.md says what the table says."""
import csv, os, sys, re

src, after = sys.argv[1], sys.argv[2]
before = sys.argv[3] if len(sys.argv) > 3 else None
med, low = (sys.argv[4], sys.argv[5]) if len(sys.argv) > 5 else (None, None)


def load(tag, view):
    p = os.path.join(src, tag, tag + "_light.csv")
    return {r["map"]: r for r in csv.DictReader(open(p)) if r["view"] == view}


def look_of(m):
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game")
    for d in ("maps", "lessons"):
        f = os.path.join(root, d, m + ".gd")
        if os.path.exists(f):
            mm = re.search(r'LightLook\.of\("(\w+)"', open(f).read())
            if mm:
                return mm.group(1)
    return "clear_day" if m.startswith("surf_") else "?"


def mean(D, m): return "%.2f" % float(D[m]["mean"]) if m in D else "-"


def pct(r, k): return "%d%%" % round(100 * float(r[k]))


AE, AH = load(after, "eye"), load(after, "high")
BE, BH = (load(before, "eye"), load(before, "high")) if before else ({}, {})
ME, MH = (load(med, "eye"), load(med, "high")) if med else ({}, {})
LE, LH = (load(low, "eye"), load(low, "high")) if low else ({}, {})
head = "| Map | Look | Eye mean | Eye contrast | Eye black, white | High mean | High black, white | Sun up / az | Before eye, high mean |" + (" Medium eye, high | Low eye, high |" if med else "")
print(head)
print("|" + "---|" * (head.count("|") - 1))
day = []
for m, r in AE.items():
    h = AH[m]
    row = "| %s | %s | %.2f | %.2f | %s, %s | %.2f | %s, %s | %d / %d | %s, %s |" % (m, look_of(m), float(r["mean"]), float(r["contrast"]), pct(r, "black"), pct(r, "white"),
        float(h["mean"]), pct(h, "black"), pct(h, "white"), round(float(r["sun_elev"])), round(float(r["sun_az"])), mean(BE, m), mean(BH, m))
    if med: row += " %s, %s | %s, %s |" % (mean(ME, m), mean(MH, m), mean(LE, m), mean(LH, m))
    print(row)
    if look_of(m) in ("clear_day", "overcast", "indoor"): day += [(float(r["mean"]), m, "eye"), (float(h["mean"]), m, "high")]
if day:
    day.sort()
    print("\nDay maps (clear_day, overcast, indoor), both views: mean from %.2f (%s, %s) to %.2f (%s, %s)." % (day[0][0], day[0][1], day[0][2], day[-1][0], day[-1][1], day[-1][2]))
    print("Black share above 10%%: %s" % (", ".join("%s %s" % (m, v) for m, v in [(m, "eye") for m in AE if float(AE[m]["black"]) > 0.10] + [(m, "high") for m in AH if float(AH[m]["black"]) > 0.10]) or "none"))
