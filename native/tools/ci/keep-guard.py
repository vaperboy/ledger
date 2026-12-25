import json
import os
import re
import subprocess
import sys

LEDGER = "native/plans/REMOVALS.md"
WATCHED = ("native/Engine/", "native/App/", "supabase/")
KINDS = (".swift", ".json", ".sql", ".ts", ".webp", ".png", ".jpg", ".mp4", ".m4a", ".caf")
TEST = re.compile(r"func (test\w+)\s*\(")
MAP = "native/plans/GAME_MAP.md"


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, errors="replace")


def text(ref, path):
    return git("show", f"{ref}:{path}").stdout


def keys(node, path=""):
    found = set()
    if isinstance(node, dict):
        for name, value in node.items():
            found.add(f"{path}/{name}")
            found |= keys(value, f"{path}/{name}")
    elif isinstance(node, list):
        for value in node:
            name = value.get("id", value.get("key", value.get("trade"))) if isinstance(value, dict) else None
            if name is not None:
                found.add(f"{path}#{name}")
                found |= keys(value, f"{path}#{name}")
    return found


def top(lost):
    return [k for k in sorted(lost) if not any(k != o and k.startswith((o + "/", o + "#")) for o in lost)]


def features(body):
    rows = (line.split("|")[1].strip() for line in body.splitlines() if line.startswith("|") and line.count("|") > 2)
    return {row for row in rows if row and not set(row) <= set("-: ")}


def removed(old, new):
    ref = new if new else ""
    span = [old, new] if new else ["--cached", old]
    changes = git("diff", "--name-status", "-M60", "-l0", *span, "--", *WATCHED, MAP).stdout.splitlines()
    gone, tests_before, tests_after = [], set(), set()
    for line in changes:
        state, *paths = line.split("\t")
        before, after = paths[0], paths[-1]
        if state == "A":
            before = None
        if state == "D":
            after = None
            if before.endswith(KINDS):
                gone.append(before)
        if "Tests/" in (before or after):
            if before:
                tests_before |= set(TEST.findall(text(old, before)))
            if after:
                tests_after |= set(TEST.findall(text(ref, after)))
        if before and after and before.endswith(".json"):
            try:
                was = keys(json.loads(text(old, before)))
            except ValueError:
                continue
            try:
                now = keys(json.loads(text(ref, after)))
            except ValueError:
                gone.append(f"{after} unreadable")
                continue
            gone += [f"{after}:{key}" for key in top(was - now)]
        if before == MAP and after:
            gone += [f"feature {name}" for name in sorted(features(text(old, before)) - features(text(ref, after)))]
    return gone + [f"test {name}" for name in sorted(tests_before - tests_after)]


def merging():
    head = git("rev-parse", "-q", "--verify", "MERGE_HEAD").stdout.strip()
    return head or next((name[8:] for name in os.environ if name.startswith("GITHEAD_")), "")


def main():
    staged = "--staged" in sys.argv
    refs = [a for a in sys.argv[1:] if not a.startswith("--")]
    old, new = (refs[0] if refs else "HEAD", "") if staged else (refs[0] if refs else "origin/main", refs[1] if len(refs) > 1 else "HEAD")
    if git("rev-parse", "--verify", old).returncode:
        print(f"keep-guard: {old} not found")
        return 2
    lost = removed(old, new)
    other = merging() if staged else ""
    if other:
        base = git("merge-base", old, other).stdout.strip()
        lost = [item for item in lost if item not in set(removed(base, other))]
    allowed = set(re.findall(r"^- `([^`]+)`: \S", text(new, LEDGER), re.M))
    missing = [item for item in lost if not any(
        item == a or a.endswith("*") and item.startswith(a[:-1]) for a in allowed)]
    for item in missing:
        print(f"REMOVED WITHOUT APPROVAL: {item}")
    if missing:
        print(f"{len(missing)} removals. Restore them, or list each in {LEDGER} with who asked and when.")
        return 1
    print("keep-guard: nothing removed without approval")
    return 0


sys.exit(main())
