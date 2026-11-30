#!/usr/bin/env python3
"""Checks that every MB name used in a stage spec exists in DESIGN.md (sections 2 to 16).
Run: python3 native/design/polish/spec/checks/vocabulary_check.py"""
import glob, os, re, sys
P = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..')) + '/'
d = open(P + 'DESIGN.md').read()
names = set(re.findall(r'\bMB[A-Z][A-Za-z0-9]*\b', d)); dots = set(re.findall(r'\bMB\.[a-zA-Z][A-Za-z0-9]*(?:\.[a-z][A-Za-z0-9]*)?', d))
bad = 0
for f in sorted(glob.glob(P + 'spec/stage-*.md')):
    t = open(f).read()
    for n in sorted(set(re.findall(r'\bMB[A-Z][A-Za-z0-9]*\b', t)) - names):
        print('MISSING', os.path.basename(f), n); bad += 1
    for n in sorted(set(re.findall(r'\bMB\.[a-zA-Z][A-Za-z0-9]*(?:\.[a-z][A-Za-z0-9]*)?', t))):
        if n not in dots and n.rsplit('.', 1)[0] not in dots: print('MISSING', os.path.basename(f), n); bad += 1
print(bad, 'problems'); sys.exit(1 if bad else 0)
