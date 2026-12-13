#!/usr/bin/env python3
import argparse
import json
import re
import subprocess
import sys
from pathlib import Path

REPO = "vaperboy/ledger"
STEP = re.compile(r"STEP (\d+) (.*?) \| start ([\d.]+) \| end ([\d.]+) \|")
SEGMENT = re.compile(r"SEGMENT (\S+(?: \S+)*?) (start|end) ([\d.]+)")


def sh(*args):
    return subprocess.run(args, capture_output=True, text=True)


def download(run, out):
    out.mkdir(parents=True, exist_ok=True)
    r = sh("gh", "run", "download", run, "-R", REPO, "-D", str(out))
    if r.returncode:
        sys.exit(r.stderr)


def video_clock(out):
    start = float((next(out.rglob("record-start.txt"))).read_text().strip())
    return start


def video_file(out):
    return next(out.rglob("*.mp4"))


def read_steps(out):
    steps = []
    for f in out.rglob("result.txt"):
        for line in f.read_text(errors="replace").splitlines():
            m = STEP.search(line)
            if m:
                steps.append((int(m.group(1)), m.group(2), float(m.group(3)), float(m.group(4))))
    seen = {}
    for s in steps:
        seen[(s[0], s[1], s[2])] = s
    return sorted(seen.values(), key=lambda s: s[2])


def frame_times(video):
    r = sh("ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "packet=pts_time", "-of", "csv=p=0", str(video))
    return [float(x) for x in r.stdout.split() if x.strip()]


def window_stats(times, a, b):
    inside = [t for t in times if a <= t <= b]
    if len(inside) < 3:
        return None
    gaps = [y - x for x, y in zip(inside, inside[1:])]
    longest = max(gaps)
    slow = [g for g in gaps if g > 0.034]
    span = inside[-1] - inside[0]
    return {
        "frames": len(inside),
        "fps": round((len(inside) - 1) / span, 1) if span else 0,
        "longest_gap_ms": round(longest * 1000),
        "gaps_over_34ms": len(slow),
        "stall_ms": round(sum(slow) * 1000),
    }


def frame_changes(video, a, b):
    r = sh("ffmpeg", "-loglevel", "info", "-ss", str(a), "-t", str(b - a), "-i", str(video), "-vf", "mpdecimate,showinfo", "-f", "null", "-")
    kept = len(re.findall(r"pts_time:", r.stderr))
    return kept


def strip(video, a, b, path, fps=20):
    span = max(b - a, 0.5)
    sh("ffmpeg", "-loglevel", "error", "-y", "-ss", str(a), "-t", str(span), "-i", str(video),
       "-vf", f"fps={fps},scale=240:-2,drawtext=text='%{{eif\\:n*1000/{fps}\\:d}} ms':x=6:y=6:fontsize=18:fontcolor=white:box=1:boxcolor=black@0.6,tile=10x3:padding=3:color=black",
       "-frames:v", "1", "-q:v", "4", str(path))


def dump_metrics(out):
    for f in out.rglob("metrics.json"):
        data = json.loads(f.read_text() or "[]")
        print(f"metrics.json: {len(data) if hasattr(data, '__len__') else '?'} top entries")
        (out / "metrics-pretty.json").write_text(json.dumps(data, indent=1))
        return data
    return []


def main():
    p = argparse.ArgumentParser()
    p.add_argument("run")
    p.add_argument("out")
    p.add_argument("--strips-over-ms", type=int, default=50)
    a = p.parse_args()
    out = Path(a.out)
    download(a.run, out)
    video = video_file(out)
    offset = video_clock(out)
    times = frame_times(video)
    steps = read_steps(out)
    dump_metrics(out)
    rows = []
    strips = out / "strips"
    strips.mkdir(exist_ok=True)
    for number, name, start, end in steps:
        va, vb = start - offset, end - offset
        st = window_stats(times, va, vb)
        if not st:
            rows.append((number, name, va, vb, None))
            continue
        rows.append((number, name, va, vb, st))
        if st["longest_gap_ms"] >= a.strips_over_ms:
            safe = re.sub(r"[^A-Za-z0-9]+", "_", name)[:50]
            strip(video, va, min(vb, va + 6), strips / f"{number:03d}-{safe}.jpg")
    lines = ["step | name | video start s | fps | longest gap ms | gaps over 34 ms | stall ms"]
    for number, name, va, vb, st in rows:
        if st is None:
            lines.append(f"{number:03d} | {name} | {va:.1f} | no frames")
        else:
            lines.append(f"{number:03d} | {name} | {va:.1f} | {st['fps']} | {st['longest_gap_ms']} | {st['gaps_over_34ms']} | {st['stall_ms']}")
    (out / "film-report.txt").write_text("\n".join(lines))
    print("\n".join(lines))
    print(f"strips for steps with a gap of {a.strips_over_ms} ms or more: {strips}")


if __name__ == "__main__":
    main()
