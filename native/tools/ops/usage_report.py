#!/usr/bin/env python3
import argparse
import json
import re
import sys
from collections import defaultdict
from datetime import datetime
from pathlib import Path

CI_POLL = re.compile(r"actions/(runs|jobs)|gh run |workflow_dispatch|dispatches")
CONTEXT_FILES = re.compile(r"CLAUDE\.md|README\.md|ARCHITECTURE\.md|PROJECT_CONTEXT\.md|HANDOFF\.md")


def stamp(value):
    try:
        return datetime.fromisoformat(value.replace("Z", "+00:00"))
    except (AttributeError, ValueError):
        return None


def scan(path):
    seen = set()
    agent = {"file": path.name, "turns": 0, "input": 0, "cache_write": 0, "cache_read": 0, "output": 0,
             "peak_context": 0, "tool_calls": 0, "ci_calls": 0, "context_reads": 0, "first": None, "last": None,
             "label": ""}
    for line in path.open(errors="replace"):
        line = line.strip()
        if not line.startswith("{"):
            continue
        try:
            row = json.loads(line)
        except json.JSONDecodeError:
            continue
        when = stamp(row.get("timestamp"))
        if when:
            agent["first"] = agent["first"] or when
            agent["last"] = when
        msg = row.get("message") or {}
        if row.get("type") == "user" and not agent["label"] and isinstance(msg.get("content"), str):
            agent["label"] = msg["content"][:70].replace("\n", " ")
        if row.get("type") != "assistant":
            continue
        for block in msg.get("content") or []:
            if isinstance(block, dict) and block.get("type") == "tool_use":
                agent["tool_calls"] += 1
                text = json.dumps(block.get("input", {}))
                if CI_POLL.search(text):
                    agent["ci_calls"] += 1
                if block.get("name") == "Read" and CONTEXT_FILES.search(text):
                    agent["context_reads"] += 1
        key = msg.get("id")
        usage = msg.get("usage")
        if not usage or key in seen:
            continue
        seen.add(key)
        agent["turns"] += 1
        i = usage.get("input_tokens", 0) or 0
        cw = usage.get("cache_creation_input_tokens", 0) or 0
        cr = usage.get("cache_read_input_tokens", 0) or 0
        agent["input"] += i
        agent["cache_write"] += cw
        agent["cache_read"] += cr
        agent["output"] += usage.get("output_tokens", 0) or 0
        agent["peak_context"] = max(agent["peak_context"], i + cw + cr)
    return agent


def main():
    p = argparse.ArgumentParser()
    p.add_argument("paths", nargs="+")
    p.add_argument("--top", type=int, default=25)
    p.add_argument("--json")
    a = p.parse_args()
    files = []
    for raw in a.paths:
        path = Path(raw)
        files += sorted(path.glob("*.output")) + sorted(path.glob("*.jsonl")) if path.is_dir() else [path]
    agents = [x for x in (scan(f) for f in files) if x["turns"]]
    if not agents:
        print("no usage rows found", file=sys.stderr)
        sys.exit(1)
    total = defaultdict(int)
    for x in agents:
        for k in ("turns", "input", "cache_write", "cache_read", "output", "tool_calls", "ci_calls", "context_reads"):
            total[k] += x[k]
    agents.sort(key=lambda x: x["cache_read"] + x["cache_write"] + x["input"], reverse=True)
    print(f"{'file':28} {'turns':>6} {'peak ctx':>9} {'in+write':>10} {'cache read':>12} {'out':>8} {'ci calls':>8} {'hours':>6}  task")
    for x in agents[:a.top]:
        hours = (x["last"] - x["first"]).total_seconds() / 3600 if x["first"] and x["last"] else 0
        print(f"{x['file'][:28]:28} {x['turns']:>6} {x['peak_context']:>9,} {x['input'] + x['cache_write']:>10,} "
              f"{x['cache_read']:>12,} {x['output']:>8,} {x['ci_calls']:>8} {hours:>6.1f}  {x['label'][:60]}")
    print(f"\nagents {len(agents)}  turns {total['turns']:,}  input+cache_write {total['input'] + total['cache_write']:,}  "
          f"cache_read {total['cache_read']:,}  output {total['output']:,}  tool calls {total['tool_calls']:,}  "
          f"CI-related calls {total['ci_calls']:,}  context-file reads {total['context_reads']:,}")
    if a.json:
        Path(a.json).write_text(json.dumps([{k: (str(v) if isinstance(v, datetime) else v) for k, v in x.items()} for x in agents], indent=1))


if __name__ == "__main__":
    main()
