"""Three-way merge of one owner's files: python tools/merge3.py G .tools/gbase
A file the main project has not changed since the base is copied, others go through `git merge-file`."""
import filecmp, os, re, shutil, subprocess, sys
sys.argv, args = [sys.argv[0], '__none__'], sys.argv[1:]
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = open(os.path.join(R, 'tools', 'merge.py')).read().split('\ndef main')[0]
ns = {'__file__': os.path.join(R, 'tools', 'merge.py')}; exec(src, ns)
o, base = args[0], os.path.join(R, args[1])
W, M = os.path.join(R, '.tools', 'work', o, 'game'), os.path.join(R, 'game')
norm = lambda p: open(p, 'rb').read().replace(b'\r\n', b'\n')
n = {'new': 0, 'copied': 0, 'merged': 0, 'kept main': 0}; bad = []; nobase = []
for rel in ns['files'](W):
    if not any(rel.startswith(x) for x in ns['OWN'][o]) or os.path.basename(rel).startswith('shot_'): continue
    w, m, b = os.path.join(W, rel), os.path.join(M, rel), os.path.join(base, rel)
    if not os.path.exists(m): os.makedirs(os.path.dirname(m), exist_ok=True); shutil.copy2(w, m); n['new'] += 1; continue
    if filecmp.cmp(w, m, shallow=False) or norm(w) == norm(m): continue
    if not os.path.exists(b):
        if rel.endswith('.gd'): nobase.append(rel)
        shutil.copy2(w, m); n['copied'] += 1; continue
    if norm(m) == norm(b): shutil.copy2(w, m); n['copied'] += 1; continue
    if norm(w) == norm(b): n['kept main'] += 1; continue
    t = [p + '.m3' for p in (m, b, w)]
    for a, c in zip(t, (m, b, w)): open(a, 'wb').write(norm(c))
    r = subprocess.run(['git', 'merge-file', '-p', *t], capture_output=True)
    for a in t: os.remove(a)
    open(m, 'wb').write(r.stdout); n['merged'] += 1
    if r.returncode: bad.append((rel, r.returncode))
print(n, '\nCONFLICTS:', bad, '\nno base (copied over):', nobase)
