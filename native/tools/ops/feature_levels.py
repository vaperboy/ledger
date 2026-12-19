#!/usr/bin/env python3
import re
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[3]
swift_table = root / "native/Engine/Sources/Businesses/Unlocks.swift"
migrations = sorted((root / "supabase/migrations").glob("*feature_level*.sql"))
row_pattern = re.compile(r"Row\(feature: \.(\w+), level: (\d+),")
removed_pattern = re.compile(r"^\s*'(\w+)',?\s*$")
value_pattern = re.compile(r"^\s*\('(\w+)', (\d+)\),?\s*$")


def engine_levels():
    levels = {}
    for line in swift_table.read_text().splitlines():
        match = row_pattern.search(line)
        if match:
            levels[match.group(1)] = int(match.group(2))
    return levels


def server_levels():
    levels = {}
    for migration in migrations:
        inside = False
        removing = False
        for line in migration.read_text().splitlines():
            if line.strip() == "-- feature_levels:end":
                inside = False
            if line.strip() == "-- feature_levels:removed:end":
                removing = False
            if inside:
                match = value_pattern.match(line)
                if match:
                    levels[match.group(1)] = int(match.group(2))
            if removing:
                match = removed_pattern.match(line)
                if match:
                    levels.pop(match.group(1), None)
            if line.strip() == "-- feature_levels:begin":
                inside = True
            if line.strip() == "-- feature_levels:removed:begin":
                removing = True
    return levels


def values_block(levels):
    rows = sorted(levels.items(), key=lambda item: (item[1], item[0]))
    return ",\n".join(f"  ('{name}', {level})" for name, level in rows)


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "--check"
    engine = engine_levels()
    if mode == "--sql":
        print(values_block(engine))
        return 0
    server = server_levels()
    problems = []
    for name in sorted(set(engine) | set(server)):
        if name not in server:
            problems.append(f"server is missing {name} (engine level {engine[name]})")
        elif name not in engine:
            problems.append(f"engine is missing {name} (server level {server[name]})")
        elif engine[name] != server[name]:
            problems.append(f"{name}: engine level {engine[name]}, server level {server[name]}")
    if not engine:
        problems.append("no engine rows found")
    for problem in problems:
        print(problem)
    if problems:
        return 1
    print(f"feature levels match: {len(engine)} features")
    return 0


sys.exit(main())
