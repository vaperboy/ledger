#!/usr/bin/env python3
import re
import sys
from collections import defaultdict

rows = defaultdict(list)
for line in open(sys.argv[1], errors="replace"):
    m = re.search(r"FRAMEMETRIC (\S+) round=\d+ mark=\d+ frames=(\d+) seconds=([\d.]+) hitchMsPerS=([\d.]+) worstMs=([\d.]+) over25=(\d+)", line)
    if m:
        rows[m.group(1)].append((float(m.group(4)), float(m.group(5)), int(m.group(6))))
print("%-28s %14s %10s %8s" % ("screen", "hitch ms/s", "worst ms", ">25ms"))
for route, v in rows.items():
    n = len(v)
    print("%-28s %14.1f %10.1f %8.1f" % (route, sum(x[0] for x in v) / n, max(x[1] for x in v), sum(x[2] for x in v) / n))
