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


def parse_metrics(path):
    try:
        with open(path) as f:
            data = json.load(f)
    except (OSError, ValueError):
        return {}
    samples = {}

    def walk(node, test):
        if isinstance(node, list):
            for child in node:
                walk(child, test)
        elif isinstance(node, dict):
            found = node.get("testIdentifier")
            if isinstance(found, str):
                test = found.rstrip("()").rsplit("/", 1)[-1]
            values = node.get("measurements")
            name = node.get("displayName") or node.get("identifier")
            if name and isinstance(values, list) and values:
                unit = node.get("unitOfMeasurement") or ""
                samples.setdefault(test + "|" + name, []).extend(to_ms(float(v), unit) for v in values)
            for child in node.values():
                walk(child, test)

    walk(data, "")
    return {key: sum(values) / len(values) for key, values in samples.items()}


def option(argv, name):
    if name in argv:
        i = argv.index(name)
        if i + 1 < len(argv):
            return argv[i + 1], argv[:i] + argv[i + 2:]
    return None, argv


def target_for(key):
    metric = key.split("|", 1)[1]
    for name, ms in TARGETS_MS.items():
        if name in metric:
            return ms
    return None


def main():
    metrics, argv = option(sys.argv[1:], "--metrics")
    args = [a for a in argv if not a.startswith("--")]
    write = "--write-baseline" in argv
    if len(args) < 2:
        print("usage: perf_compare.py <log> <baseline.json> [--metrics results.json] [--write-baseline]")
        return 2
    results = parse(args[0])
    if metrics:
        results.update(parse_metrics(metrics))
    if not results:
        print("no metrics found in %s%s" % (args[0], " or " + metrics if metrics else ""))
        return 1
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
