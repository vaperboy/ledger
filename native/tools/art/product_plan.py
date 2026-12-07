#!/usr/bin/env python3
import argparse
import json
import re
from pathlib import Path

NATIVE = Path(__file__).resolve().parents[2]
RESOURCES = NATIVE / "Engine/Sources/Businesses/Resources"
SALES_ITEMS = NATIVE / "Engine/Sources/Businesses/SalesItems.swift"
CATALOGUES = ["retail_items", "food_recipes", "appointment_services", "professional_services", "transport_services",
              "industrial_items", "venue_items", "rental_units", "itemcatalog"]


def slug(name):
    return re.sub(r"[^a-z0-9]+", "_", name.lower().replace("'", "").replace("’", "")).strip("_")


def read_concepts(path):
    pictures, mapping = [], {}
    group = ""
    for line in path.read_text().splitlines():
        if line.startswith("## "):
            group = line[3:].split()[0]
            continue
        if not line or line.startswith("#"):
            continue
        kind, parts = line[0], line[1:].split("|")
        if kind == "+":
            key, desc, names = parts
            pictures.append({"key": key, "desc": desc, "group": group})
            target = "products/" + key + ".jpg"
        elif kind == "@":
            key, names = parts
            target = "items/" + key + ".jpg"
        else:
            key, names = parts
            target = "products/" + key + ".jpg"
        for name in names.split(";"):
            if "/" in name:
                trade, plain = name.split("/", 1)
                mapping.setdefault(trade + "." + slug(plain), target)
            else:
                mapping.setdefault(slug(name), target)
    return pictures, mapping


def catalogue_names():
    out = {}

    def walk(node, trade):
        if isinstance(node, dict):
            if isinstance(node.get("n"), str):
                out.setdefault(trade, [])
                if node["n"] not in out[trade]:
                    out[trade].append(node["n"])
            for value in node.values():
                walk(value, trade)
        elif isinstance(node, list):
            for value in node:
                walk(value, trade)

    for name in CATALOGUES:
        for trade, node in json.loads((RESOURCES / (name + ".json")).read_text())["trades"].items():
            walk(node, trade)
    return out


def noun_table(source, name):
    block = re.search(r"static let " + name + r": \[String: \[\(String, Double, Double\)\]\] = \[(.*?)\n    \]", source, re.S).group(1)
    return {m.group(1): re.findall(r'\("([^"]+)"', m.group(2)) for m in re.finditer(r'"(\w+)": \[(.*?)\]', block)}


def default_nouns():
    source = SALES_ITEMS.read_text()
    trades = json.loads((RESOURCES / "trades.json").read_text())["trades"]
    own, shared = noun_table(source, "tradeNouns"), noun_table(source, "familyNouns")
    return {t: (own[t], True) if t in own else (shared.get(v.get("fam", "")) or ["standard"], False) for t, v in trades.items()}


def manifest(mapping):
    cells = {k: {"file": v} for k, v in sorted(mapping.items())}
    names = catalogue_names()
    for trade, (nouns, own) in sorted(default_nouns().items()):
        pool = []
        for name in names.get(trade, []):
            target = mapping.get(trade + "." + slug(name)) or mapping.get(slug(name))
            if target and target not in pool:
                pool.append(target)
        for i, noun in enumerate(nouns):
            key = slug(noun)
            if own and key in mapping:
                continue
            if trade + "." + key in mapping or not pool:
                continue
            cells[trade + "." + key] = {"file": pool[i % len(pool)]}
    return {"sheet": "products", "cells": dict(sorted(cells.items()))}


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--concepts", default=str(Path(__file__).with_name("products.txt")))
    p.add_argument("--sheets-plan")
    p.add_argument("--manifest")
    a = p.parse_args()
    pictures, mapping = read_concepts(Path(a.concepts))
    if a.sheets_plan:
        sheets = []
        for i in range(0, len(pictures), 16):
            chunk = pictures[i:i + 16]
            cells = [{"key": c["key"], "desc": c["desc"]} for c in chunk] + [None] * (16 - len(chunk))
            sheets.append({"name": "s%02d_%s" % (i // 16, chunk[0]["group"].replace("/", "").replace("+", "_")), "cells": cells})
        Path(a.sheets_plan).write_text(json.dumps({"sheets": sheets}, indent=1))
    if a.manifest:
        Path(a.manifest).write_text(json.dumps(manifest(mapping), indent=1) + "\n")
    print(f"pictures {len(pictures)} keys {len(mapping)}")


if __name__ == "__main__":
    main()
