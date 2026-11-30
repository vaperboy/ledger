#!/usr/bin/env python3
"""Lists files created by more than one package, and files deleted by a package of one stage and changed or created by a package of a later stage (within a stage the waves of its Order section decide).
Run: python3 native/design/polish/spec/checks/ownership_check.py"""
import collections, glob, os, re, sys
P = os.path.abspath(os.path.join(os.path.dirname(__file__), '..')) + '/'
order = ['0', '1', '2', '3', '4', '5', '6', '7a', '7b', '7c', '8a', '8b', '8c', '9', '10', '11']
cr = collections.defaultdict(set); dl = collections.defaultdict(set); ch = collections.defaultdict(set)
for f in sorted(glob.glob(P + 'stage-*.md')):
    t = open(f).read().split('\n'); cur = None; kind = None
    for l in t:
        m = re.match(r'^### (\d+[abc]?-[A-Z]\d?|\d+-\d+|5-[RWKXQ])\. ', l)
        if m: cur = m.group(1); continue
        if re.match(r'^(## |### (Reference|Common|Rules))', l): cur = None
        if cur is None: continue
        mm = re.match(r'^  - (Create|Change|Delete|Create, Delete|2-G\d \w+)\b', l)
        if mm: kind = 'Change' if mm.group(1).startswith('2-G') else mm.group(1).split()[0].rstrip(',')
        elif not l.startswith('    '): kind = None
        if kind is None: continue
        for p in re.findall(r'`([^`\s]+\.(?:swift|yml|py|sh|json|md|txt|jpg|png|caf|plist|ttf)[^`]*)`', l):
            p = p.split(':')[0]
            {'Create': cr, 'Delete': dl}.get(kind, ch)[p].add(cur)
st = lambda i: order.index(i.split('-')[0])
bad = 0
for k, v in sorted(cr.items()):
    if len(v) > 1: print('CREATED BY MORE THAN ONE PACKAGE', k, sorted(v)); bad += 1
for k, v in sorted(dl.items()):
    for d in v:
        for t in (cr.get(k, set()) | ch.get(k, set())) - {d}:
            if st(t) > st(d): print('TOUCHED AFTER ITS DELETION', k, 'deleted by', d, 'touched by', t); bad += 1
print(bad, 'problems')
sys.exit(1 if bad else 0)
