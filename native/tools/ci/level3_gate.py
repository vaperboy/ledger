#!/usr/bin/env python3
import argparse
import fnmatch
import sys
from pathlib import Path

FULL_JOBS = {"proof", "screens", "popup", "perf", "launch", "tours"}


def allowed_refs():
    path = Path(__file__).with_name("level3-refs.txt")
    return [line.strip() for line in path.read_text().splitlines() if line.strip()]


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--event", required=True)
    p.add_argument("--ref", required=True)
    p.add_argument("--job", required=True)
    p.add_argument("--only", default="")
    a = p.parse_args()
    if a.event != "workflow_dispatch" or a.job not in FULL_JOBS:
        print(f"level 3 gate: {a.event} {a.job} on {a.ref} needs no check")
        return
    patterns = allowed_refs()
    if any(fnmatch.fnmatchcase(a.ref, pat) for pat in patterns):
        print(f"level 3 gate: {a.ref} is an integration ref, full {a.job} allowed")
        return
    if a.only.strip() and a.job in {"proof", "tours", "perf"}:
        print(f"level 3 gate: targeted {a.job} on {a.ref}: {a.only.strip()}")
        return
    print(f"level 3 gate: full {a.job} runs only on integration refs ({', '.join(patterns)}). "
          f"On {a.ref} use which=build, or a targeted run with only=<methods>, "
          f"or add the ref to native/tools/ci/level3-refs.txt.", file=sys.stderr)
    sys.exit(1)


if __name__ == "__main__":
    main()
