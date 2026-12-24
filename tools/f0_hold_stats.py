import csv, sys, statistics as st
def load(p): return list(csv.DictReader(open(p)))
def stats(p):
    r = load(p); az = [float(x["az_deg"]) for x in r]; t = [float(x["t"]) for x in r]
    dt = 1/60
    v = [(az[i+1]-az[i])/dt for i in range(len(az)-1)]
    a = [(v[i+1]-v[i])/dt for i in range(len(v)-1)]
    jerk = [(a[i+1]-a[i])/dt for i in range(len(a)-1)]
    lag = [float(x["angle_deg"]) for x in r]
    # frame to frame speed ratio: stutter shows as big changes in frame step size while the view moves smoothly
    return dict(peak_lag=max(lag), peak_speed=max(abs(x) for x in v), peak_acc=max(abs(x) for x in a), rms_jerk=(sum(j*j for j in jerk)/len(jerk))**.5)
for tool in sys.argv[2:]:
    for lab in ("before", "after"):
        s = stats("%s/%s/hold_%s.csv" % (sys.argv[1], lab, tool))
        print(tool, lab, " ".join("%s %.0f" % kv for kv in s.items()))
