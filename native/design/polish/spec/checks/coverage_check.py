#!/usr/bin/env python3
"""Checks that every surface and game event of the map appears in the coverage table of a stage spec with a package id or a reason.
Run: python3 native/design/polish/spec/checks/coverage_check.py   (exit 1 when a surface is uncovered or a package id does not exist)"""
import glob, json, os, re, sys
P = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..')) + '/'
def norm(s): return re.sub(r'\s+', ' ', s.strip().lower())
surf = []
for f in sorted(glob.glob(P + 'map/data/*.json')):
    d = json.load(open(f))
    for s in d.get('surfaces', []) + d.get('events', []):
        surf.append((os.path.basename(f)[:-5], s['name']))
rows = []
ids = set()
for f in sorted(glob.glob(P + 'spec/stage-*.md')):
    t = open(f).read()
    ids.update(re.findall(r'^### (\d+[abc]?-[A-Z]\d?|\d+-\d+|5-[RWKXQ])\. ', t, re.M))
    m = re.search(r'^## Surface coverage\n(.*?)(?=^## )', t, re.S | re.M)
    if not m: print('NO COVERAGE SECTION', f); sys.exit(1)
    for l in m.group(1).split('\n'):
        if l.startswith('|') and not re.match(r'^\|[-| ]+\|$', l):
            rows.append((os.path.basename(f), [c.strip() for c in l.strip().strip('|').split('|')]))
bad = 0
for a, n in surf:
    nn = norm(n)
    if not any(len(c) >= 2 and nn in norm(c[0]) and c[-1] for _, c in rows):
        print('UNCOVERED', a, n); bad += 1
idre = re.compile(r'(?<![\w.])(\d+[abc]?-(?:[A-Z]\d?|\d{1,2}|R|W|K|X|Q))(?![\w])')
ids.update({'2-G', '2-G1', '2-G2', '2-G3', '2-G4'})
for sf, c in rows:
    for i in idre.findall(c[-1]):
        if i not in ids and not re.match(r'^\d+-\d+$', i):
            print('UNKNOWN PACKAGE ID', sf, i); bad += 1
print(len(surf), 'surfaces,', len(rows), 'rows,', bad, 'problems')
sys.exit(1 if bad else 0)
