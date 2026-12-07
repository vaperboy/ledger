#!/usr/bin/env python3
import argparse
import json
import subprocess
from collections import Counter, defaultdict
from datetime import datetime

MAC_WORKFLOWS = ("Native iOS (SwiftUI) build and test", "Native iOS feature tours", "Native iOS TestFlight")


def api(path):
    out = subprocess.run(["gh", "api", path], check=True, capture_output=True, text=True).stdout
    return json.loads(out)


def when(value):
    return datetime.fromisoformat(value.replace("Z", "+00:00")) if value else None


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--since", required=True)
    p.add_argument("--repo", default="vaperboy/ledger")
    p.add_argument("--pages", type=int, default=10)
    a = p.parse_args()
    runs = []
    for page in range(1, a.pages + 1):
        batch = api(f"repos/{a.repo}/actions/runs?per_page=100&page={page}&created=>={a.since}")["workflow_runs"]
        runs += batch
        if len(batch) < 100:
            break
    mac = [r for r in runs if r["name"].startswith(MAC_WORKFLOWS)]
    outcome = Counter(r["conclusion"] or r["status"] for r in mac)
    per_sha = defaultdict(list)
    for r in mac:
        per_sha[(r["head_sha"], r["name"], r.get("display_title"))].append(r)
    repeats = sum(len(v) - 1 for v in per_sha.values() if len(v) > 1)
    queue_hours = 0.0
    run_hours = 0.0
    for r in mac:
        created, started, updated = when(r["created_at"]), when(r.get("run_started_at")), when(r["updated_at"])
        if started and created:
            queue_hours += max((started - created).total_seconds(), 0) / 3600
        if started and updated and r["status"] == "completed":
            run_hours += max((updated - started).total_seconds(), 0) / 3600
    branches = Counter(r["head_branch"] for r in mac)
    print(f"Mac workflow runs since {a.since}: {len(mac)} across {len(branches)} branches")
    print("outcomes:", dict(outcome))
    print(f"same commit + same workflow run more than once: {repeats}")
    print(f"summed wait before the run started: {queue_hours:.1f} h; summed run duration incl. job queue: {run_hours:.1f} h")
    print("busiest branches:", ", ".join(f"{b} {n}" for b, n in branches.most_common(8)))


if __name__ == "__main__":
    main()
