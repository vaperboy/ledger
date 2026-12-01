#!/usr/bin/env python3
import json
import re
import sys

TARGETS_MS = {
    "DayCompute": 300,
    "DayApply": 16,
    "DayAdvance": 1300,
    "ScreenOpen": 150,
    "TabSwitch": 50,
    "PopupShow": 17,
    "ImageDecode": 4,
    "AvatarFlatten": 12,
    "Launch": 1500,
}

SECOND_UNITS = {"s", "sec", "seconds"}


def to_ms(value, unit):
    if unit in SECOND_UNITS:
        return value * 1000.0
    return value


def parse(path):
    results = {}
    current = ""
    with open(path, errors="replace") as f:
        for line in f:
            m = re.search(r"Test Case '-\[\S+ (\w+)\]' started", line)
            if m:
                current = m.group(1)
            m = re.search(r"measured \[([^\]]+)\] average: ([0-9.]+)", line)
            if m:
                name, unit = split(m.group(1))
                t = re.search(r"-\[\S+ (\w+)\]", line)
                test = t.group(1) if t else current
                results[test + "|" + name] = to_ms(float(m.group(2)), unit)
    return results


def split(label):
    parts = [p.strip() for p in label.split(",")]
    unit = parts[-1] if len(parts) > 1 else ""
    return parts[0], unit


def target_for(key):
    metric = key.split("|", 1)[1]
    for name, ms in TARGETS_MS.items():
        if name in metric:
            return ms
    return None


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    write = "--write-baseline" in sys.argv
    if len(args) < 2:
        print("usage: perf_compare.py <log> <baseline.json> [--write-baseline]")
        return 2
    results = parse(args[0])
    if write:
        with open(args[1], "w") as f:
            json.dump(results, f, indent=2, sort_keys=True)
            f.write("\n")
        print("wrote %d metrics" % len(results))
        return 0
    try:
        with open(args[1]) as f:
            baseline = json.load(f)
    except (OSError, ValueError):
        baseline = {}
    failed = False
    print("%-60s %12s %12s %10s" % ("metric", "value", "baseline", "target"))
    for key in sorted(set(results) | set(baseline)):
        value = results.get(key)
        base = baseline.get(key)
        target = target_for(key)
        if value is None:
            print("%-60s %12s %12s %10s" % (key, "not reported", "" if base is None else "%.2f" % base, "" if target is None else target))
            continue
        bad = (base is not None and base > 0 and value > 1.25 * base) or (target is not None and value > target)
        failed = failed or bad
        print("%-60s %12.2f %12s %10s%s" % (key, value, "" if base is None else "%.2f" % base, "" if target is None else target, "  FAIL" if bad else ""))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
