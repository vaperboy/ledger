#!/usr/bin/env python3
"""Assembles the decision board: inlines each mock fragment into host.html and writes index.html.

Markers in host.html:  <!--@frag NAME-->  takes NAME.html from this folder.
A fragment's trailing <!-- build-notes ... --> comment is lifted out and placed where
<!--@notes NAME--> appears, as plain text, so the page can show how each option would be built.
"""
import html
import re
import sys
from pathlib import Path

HERE = Path(__file__).parent
NOTES = re.compile(r"<!--\s*build-notes(.*?)-->", re.S)


def load(name: str) -> tuple[str, str]:
    path = HERE / f"{name}.html"
    if not path.exists():
        return f'<p class="missing">Mock "{name}" is not built yet.</p>', ""
    text = path.read_text()
    found = NOTES.search(text)
    notes = found.group(1).strip() if found else ""
    return NOTES.sub("", text), notes


def main() -> int:
    host = (HERE / "host.html").read_text()
    cache: dict[str, tuple[str, str]] = {}

    def frag(match: re.Match) -> str:
        name = match.group(1)
        cache.setdefault(name, load(name))
        return cache[name][0]

    def notes(match: re.Match) -> str:
        name = match.group(1)
        cache.setdefault(name, load(name))
        return html.escape(cache[name][1])

    out = re.sub(r"<!--@frag ([\w-]+)-->", frag, host)
    out = re.sub(r"<!--@notes ([\w-]+)-->", notes, out)
    (HERE / "index.html").write_text(out)
    used = sorted(set(re.findall(r'assets/[\w./-]+', out)))
    missing = [a for a in used if not (HERE / a).exists()]
    total = sum((HERE / a).stat().st_size for a in used if (HERE / a).exists())
    print(f"index.html {len(out) / 1024:.0f} KB, {len(used)} assets, {total / 1024:.0f} KB")
    if missing:
        print("missing assets:", *missing, sep="\n  ")
    (HERE / "_assets.txt").write_text("\n".join(used) + "\n")
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
