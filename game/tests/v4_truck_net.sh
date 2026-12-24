#!/bin/bash
# Rolling Fortress over the network: dedicated server, a rider, a watcher and a late client on the Flatgrass. Usage: tests/v4_truck_net.sh [port]
# Passes when the rider rode (stayed at its place on the deck, on the floor, no corrections), the watcher saw it stay, the crate stayed and the late client saw the crate in place.
cd "$(dirname "$0")/../.."
P=${1:-33714}
mkdir -p scratch
A="--no-save --map=flatgrass --mode=barricade --barricade_variant=1 --barricade-waves=5 --rule-scale=0.3 --test=res://tests/v4_truck_net.gd"
timeout 110 ./gd run -- --server --port=$P $A --role=server > scratch/v4tn_s.log 2>&1 &
for i in $(seq 1 60); do grep -q listening scratch/v4tn_s.log 2>/dev/null && break; sleep 0.5; done
timeout 100 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Rider $A --role=rider --report_at=44 --period=0.5 > scratch/v4tn_r.log 2>&1 &
timeout 100 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Watcher $A --role=watcher --report_at=44 > scratch/v4tn_w.log 2>&1 &
sleep 24
timeout 90 ./gd run -- --no-ui --connect=127.0.0.1:$P --name=Late $A --role=late --report_at=16 > scratch/v4tn_l.log 2>&1
wait
python - <<'PY'
import re,sys
def vecs(log, tag):
    out=[]
    for l in open(log, errors='ignore'):
        if tag in l:
            m=re.search(tag+r'\s*\(([-\d.e]+), ([-\d.e]+), ([-\d.e]+)\)', l)
            if m: out.append(tuple(float(x) for x in m.groups()))
    return out
def spread(v): return max(sum((a-b)**2 for a,b in zip(x,y))**0.5 for x in v for y in v) if v else 99
ok=True
rs=[l for l in open('scratch/v4tn_r.log', errors='ignore') if 'RIDE rel' in l]
rv=vecs('scratch/v4tn_r.log','RIDE rel')
rv=[v for v in rv if abs(v[0])<3 and abs(v[2])<6]  # (zombies of the first wave shove the rider a little; it must stay on the deck)
fl=[l for l in rs if 'on_floor true' in l and 'ride_is_truck true' in l]
sp=spread(rv[5:]) if len(rv)>6 else 99
print('rider: %d reports, %d on the floor of the truck, spread of its place on the deck %.2f m' % (len(rs), len(fl), sp))
ok &= len(fl)>=0.9*len(rs) and sp<1.0 and rv and abs(rv[-1][0])<2.0 and -4.5<rv[-1][2]<2.0
wv=[v for v in vecs('scratch/v4tn_w.log','SEE rider_rel') if abs(v[0])<3 and abs(v[2])<6]
ws=spread(wv[3:]) if len(wv)>4 else 99
print('watcher: %d reports, spread of the rider seen on the deck %.2f m' % (len(wv), ws))
ok &= ws<1.0 and wv and abs(wv[-1][0])<2.0 and -4.5<wv[-1][2]<2.0
tr=[l for l in open('scratch/v4tn_s.log', errors='ignore') if 'RIDER_AT' in l]
corr=[int(re.search(r'corrections (\d+)', l).group(1)) for l in tr]
trav=[float(re.search(r'truck_travelled ([\d.]+)', l).group(1)) for l in tr]
print('server: corrections of the rider while riding: %s, truck travelled %.1f m' % (corr[-1] if corr else '?', trav[-1] if trav else 0))
ok &= bool(corr) and corr[-1]<=2 and trav[-1]>6.0
cs=[v for v in vecs('scratch/v4tn_r.log','crate')]
cl=[l for l in open('scratch/v4tn_l.log', errors='ignore') if 'LATE truck' in l]
lv=[]
for l in cl:
    m=re.search(r'crate \(([-\d.e]+), ([-\d.e]+), ([-\d.e]+)\)', l)
    if m: lv.append(tuple(float(x) for x in m.groups()))
sv=[]
for l in open('scratch/v4tn_s.log', errors='ignore'):
    m=re.search(r'TRUCK_BEACON .*CRATE_AT \(([-\d.e]+), ([-\d.e]+), ([-\d.e]+)\)', l)
    if m: sv.append(tuple(float(x) for x in m.groups()))
d=sum((a-b)**2 for a,b in zip(lv[-1],sv[-1]))**0.5 if lv and sv else 99
print('late joiner: crate on the deck at %s, server says %s (%.2f m apart)' % (lv[-1] if lv else '?', sv[-1] if sv else '?', d))
ok &= d<0.5
print('RESULT', 'ok' if ok else 'bad')
sys.exit(0 if ok else 1)
PY
PYR=$?
ERR=$(grep -hE "SCRIPT ERROR|^ERROR:" scratch/v4tn_*.log | grep -v "max channels\|leaked at exit\|still in use at exit\|Unreferenced static string\|PagedAllocator\|Pages in use" | wc -l)
echo "error lines: $ERR"
[ "$PYR" = 0 ] && [ "$ERR" = 0 ] && echo "== v4_truck_net PASSED" || { echo "== v4_truck_net FAILED"; exit 1; }
