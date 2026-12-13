#!/usr/bin/env python3
import fnmatch
import json
import re
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
APP = REPO / "native/App/Ledger"
ENG = REPO / "native/Engine/Sources"
ENG_TESTS = REPO / "native/Engine/Tests"
UIT = REPO / "native/App/LedgerUITests"
MIG = REPO / "supabase/migrations"
FUNCS = REPO / "supabase/functions"
SQLT = REPO / "supabase/tests"
GAME_MAP = REPO / "native/plans/GAME_MAP.md"
OVERRIDES = REPO / "native/plans/file_map_overrides.json"
FINDINGS = REPO / "native/plans/file_map_findings.md"
OUTPUT = REPO / "native/plans/FILE_MAP.md"

TYPE_RE = re.compile(r"^[ \t]*(?:@\w+(?:\([^)]*\))?[ \t]+)*(?:(?:public|internal|private|fileprivate|final|open)[ \t]+)*(?:struct|class|enum|actor|protocol)[ \t]+(\w+)", re.M)
ID_RE = re.compile(r'accessibilityIdentifier\("([^"\\]+)"\)')
STRING_RE = re.compile(r'"([^"\\\n]+)"')
SQL_DEF_RE = re.compile(r"(?:create\s+(?:or\s+replace\s+)?(?:table|function|view|materialized\s+view)\s+(?:if\s+not\s+exists\s+)?|alter\s+table\s+(?:if\s+exists\s+)?(?:only\s+)?|create\s+policy\s+\S+\s+on\s+)(?:\w+\.)?\"?(\w+)", re.I)
BACKTICK_RE = re.compile(r"`([^`]+)`")
CAMEL_SPLIT_RE = re.compile(r"[A-Z]?[a-z0-9]+|[A-Z]+(?![a-z])")

LAYERS = ("app", "engine", "uitests", "migrations", "functions", "sqltests")


def read(path):
    return path.read_text(encoding="utf-8", errors="replace")


def walk(root, suffixes):
    out = []
    if not root.exists():
        return out
    for p in sorted(root.rglob("*")):
        if p.is_file() and p.suffix in suffixes:
            out.append(p.relative_to(root).as_posix())
    return out


def collect():
    return {
        "app": walk(APP, {".swift"}),
        "engine": walk(ENG, {".swift", ".json"}),
        "uitests": walk(UIT, {".swift"}),
        "migrations": walk(MIG, {".sql"}),
        "functions": walk(FUNCS, {".ts"}),
        "sqltests": walk(SQLT, {".sql"}),
    }


def split_row(line):
    cells = [c.strip() for c in line.strip().strip("|").split("|")]
    return cells


def parse_game_map():
    text = read(GAME_MAP)
    lines = text.splitlines()
    features = []
    section = ""
    table_header = None
    in_shared = False
    for line in lines:
        if line.startswith("### Bottom bar"):
            section = "tabs"
            table_header = None
            continue
        if line.startswith("### Phone apps"):
            section = "apps"
            table_header = None
            continue
        if line.startswith("### Where the shared screens live"):
            section = "shared"
            continue
        if line.startswith("## 3."):
            section = "features"
            table_header = None
            continue
        if line.startswith("## ") or line.startswith("### "):
            if section in ("tabs", "apps", "shared", "features") and not (line.startswith("### Phone apps") or line.startswith("### Bottom bar") or line.startswith("### Where")):
                if line.startswith("## ") and not line.startswith("## 3."):
                    section = ""
            if line.startswith("### Home"):
                section = ""
            continue
        if section in ("tabs", "apps", "features") and line.startswith("|"):
            cells = split_row(line)
            if table_header is None:
                table_header = cells
                continue
            if set(cells[0]) <= set("-: "):
                continue
            features.append(feature_from_row(section, table_header, cells))
        elif section == "shared" and line.startswith("- "):
            name = line[2:].split(":")[0].strip()
            features.append({"name": name, "kind": "screen", "text": line, "server": "", "alias": ""})
    return dedupe(features)


def feature_from_row(section, header, cells):
    name = cells[0]
    alias = ""
    m = re.match(r"^(.*?)\s*\((\w+)\)$", name)
    if m and section == "apps":
        alias = m.group(2)
    kind = {"tabs": "tab", "apps": "phone app", "features": "system"}[section]
    server = ""
    text_cells = []
    for h, c in zip(header, cells):
        if h.lower() == "server":
            server = c
        elif h.lower() != "level":
            text_cells.append(c)
    return {"name": name, "kind": kind, "text": " ".join(text_cells[1:]) if section == "features" else " ".join(text_cells[1:]), "server": server, "alias": alias}


def dedupe(features):
    def base(name):
        return re.sub(r"\s*\(.*\)$", "", name.lower())

    ordered = [f for f in features if f["kind"] != "screen"] + [f for f in features if f["kind"] == "screen"]
    out = []
    for f in ordered:
        match = None
        for o in out:
            if f["kind"] == "screen":
                if o["name"].lower().startswith(base(f["name"])) or base(f["name"]) == base(o["name"]):
                    match = o
            elif f["kind"] == "system" and o["kind"] == "phone app" and base(o["name"]) == base(f["name"]):
                match = o
        if match is None:
            out.append(f)
        elif f["kind"] == "system":
            match["text"] += " " + f["text"]
            match["server"] = (match["server"] + ", " + f["server"]).strip(", ")
    return out


def declared_types(files, root):
    index = {}
    for rel in files:
        if not rel.endswith(".swift"):
            continue
        for t in TYPE_RE.findall(read(root / rel)):
            index.setdefault(t, set()).add(rel)
    return index


def glob_match(rel, pattern):
    if "*" not in pattern and "." not in pattern.rsplit("/", 1)[-1]:
        return rel == pattern or rel == pattern + ".swift" or rel.startswith(pattern + "/")
    return fnmatch.fnmatchcase(rel, pattern)


def glob_score(pattern):
    literal = pattern.split("*", 1)[0]
    if "*" not in pattern and "." not in pattern.rsplit("/", 1)[-1]:
        return 100 + len(literal)
    return 200 + len(literal)


def stem_of(rel):
    return Path(rel).stem


def row_tokens(text):
    out = []
    for tok in BACKTICK_RE.findall(text):
        tok = tok.strip()
        if tok:
            out.append(tok)
    return out


def server_terms(text):
    text = re.sub(r"\([^)]*\)", " ", text)
    text = text.replace("RPCs", " ")
    terms = []
    last_prefix = ""
    for raw in re.split(r"[,;\s]+", text):
        raw = raw.strip()
        if not raw or raw == "-":
            continue
        if raw.startswith("_"):
            terms.append(last_prefix + raw)
            continue
        if re.fullmatch(r"[a-z][a-z0-9_*]*", raw):
            terms.append(raw)
            parts = raw.rstrip("*").split("_")
            last_prefix = "_".join(parts[:-1]) if len(parts) > 1 else raw
    return terms


def camel_words(name):
    return [w.lower() for w in CAMEL_SPLIT_RE.findall(name)]


def load_overrides():
    if not OVERRIDES.exists():
        return {"features": {}, "infrastructure": {}, "ignore": []}
    return json.loads(read(OVERRIDES))


def build_rules(feature, drop):
    rules = {"app": [], "engine": [], "stems": [], "types": []}
    dropped = set(drop)
    for tok in row_tokens(feature["text"]):
        if tok in dropped:
            continue
        if tok.startswith("A:"):
            rules["app"].append(tok[2:])
        elif tok.startswith("E:"):
            rules["engine"].append(tok[2:])
        elif re.fullmatch(r"[A-Z]\w*\*?", tok):
            if tok.endswith("*"):
                rules["stems"].append(tok)
            else:
                rules["types"].append(tok)
    return rules


def sql_objects(files):
    objects = {}
    for rel in files["migrations"]:
        for name in SQL_DEF_RE.findall(read(MIG / rel)):
            objects.setdefault(name.lower(), set()).add(rel)
    return objects


def main_build():
    files = collect()
    features = parse_game_map()
    overrides = load_overrides()
    errors = []

    names = [f["name"] for f in features]
    for key in overrides.get("features", {}):
        if key not in names:
            errors.append("override names unknown feature: " + key)

    app_types = declared_types(files["app"], APP)
    eng_types = declared_types(files["engine"], ENG)
    objects = sql_objects(files)

    candidates = {"app": {}, "engine": {}}

    def offer(layer, rel, owner, score):
        cur = candidates[layer].get(rel)
        if cur is None or score > cur[0]:
            candidates[layer][rel] = (score, owner)

    owner_order = {}
    for i, f in enumerate(features):
        owner_order[f["name"]] = i
    infra = overrides.get("infrastructure", {})
    for i, name in enumerate(sorted(infra)):
        owner_order["infra:" + name] = 10000 + i

    feature_extra = {f["name"]: {"server": [], "tours": [], "functions": []} for f in features}

    for f in features:
        ov = overrides.get("features", {}).get(f["name"], {})
        rules = build_rules(f, ov.get("drop", []))
        for layer, root_files, types_index, key in (("app", files["app"], app_types, "app"), ("engine", files["engine"], eng_types, "engine")):
            for g in rules[key]:
                for rel in root_files:
                    if glob_match(rel, g):
                        offer(layer, rel, f["name"], glob_score(g))
            for t in rules["types"]:
                for rel in types_index.get(t, ()):
                    offer(layer, rel, f["name"], 300)
                for rel in root_files:
                    if stem_of(rel) == t:
                        offer(layer, rel, f["name"], 300)
            for s in rules["stems"]:
                for rel in root_files:
                    if fnmatch.fnmatchcase(stem_of(rel), s):
                        offer(layer, rel, f["name"], 150 + len(s))
            for g in ov.get(key, []):
                matched = False
                for rel in root_files:
                    if glob_match(rel, g):
                        offer(layer, rel, f["name"], 1000 + glob_score(g))
                        matched = True
                if not matched:
                    errors.append("override matches nothing: %s -> %s" % (f["name"], g))
        terms = server_terms(f["server"]) + ov.get("server", [])
        feature_extra[f["name"]]["terms"] = terms
        feature_extra[f["name"]]["tour_globs"] = ov.get("tours", [])
        feature_extra[f["name"]]["function_globs"] = ov.get("functions", [])

    for name, spec in sorted(infra.items()):
        for layer, key, root_files in (("app", "app", files["app"]), ("engine", "engine", files["engine"])):
            for g in spec.get(key, []):
                matched = False
                for rel in root_files:
                    if glob_match(rel, g):
                        offer(layer, rel, "infra:" + name, 50)
                        matched = True
                if not matched:
                    errors.append("infrastructure matches nothing: %s -> %s" % (name, g))

    ignore = overrides.get("ignore", [])
    owned = {"app": {}, "engine": {}}
    ignored = {"app": [], "engine": []}
    orphans = {layer: [] for layer in LAYERS}
    for layer in ("app", "engine"):
        for rel in files[layer]:
            if any(glob_match(rel, g) for g in ignore):
                ignored[layer].append(rel)
                continue
            cur = candidates[layer].get(rel)
            if cur is None:
                orphans[layer].append(rel)
            else:
                owned[layer].setdefault(cur[1], []).append(rel)

    feature_server = {}
    server_used = set()
    unmatched_terms = {}
    for f in features:
        hit = set()
        for term in feature_extra[f["name"]]["terms"]:
            matched = [n for n in objects if fnmatch.fnmatchcase(n, term)]
            if not matched:
                unmatched_terms.setdefault(f["name"], []).append(term)
            for n in matched:
                hit |= objects[n]
        for g in overrides.get("features", {}).get(f["name"], {}).get("migrations", []):
            ms = [rel for rel in files["migrations"] if glob_match(rel, g)]
            if not ms:
                errors.append("migration override matches nothing: %s -> %s" % (f["name"], g))
            hit |= set(ms)
        feature_server[f["name"]] = sorted(hit)
        server_used |= hit

    func_files = {}
    for f in features:
        hit = set()
        for g in feature_extra[f["name"]]["function_globs"]:
            ms = [rel for rel in files["functions"] if glob_match(rel, g)]
            if not ms:
                errors.append("function override matches nothing: %s -> %s" % (f["name"], g))
            hit |= set(ms)
        func_files[f["name"]] = sorted(hit)
    for name, spec in sorted(infra.items()):
        for g in spec.get("functions", []):
            for rel in files["functions"]:
                if glob_match(rel, g):
                    server_used.add(rel)
        for g in spec.get("server", []):
            for rel in files["migrations"]:
                if glob_match(rel, g):
                    server_used.add(rel)
        for g in spec.get("sqltests", []):
            for rel in files["sqltests"]:
                if glob_match(rel, g):
                    server_used.add("sqltests/" + rel)
    for hits in func_files.values():
        server_used |= set(hits)
    for g in ignore:
        for rel in files["migrations"]:
            if glob_match(rel, g):
                server_used.add(rel)
        for rel in files["functions"]:
            if glob_match(rel, g):
                server_used.add(rel)

    orphans["migrations"] = [r for r in files["migrations"] if r not in server_used]
    orphans["functions"] = [r for r in files["functions"] if r not in server_used]

    sql_test_owner = {}
    for rel in files["sqltests"]:
        if "sqltests/" + rel in server_used:
            continue
        body = read(SQLT / rel).lower()
        stem = stem_of(rel).lower()
        for f in features:
            terms = feature_extra[f["name"]]["terms"]
            for term in terms:
                t = term.rstrip("*").lower()
                if len(t) >= 6 and (t in stem or stem in t):
                    sql_test_owner.setdefault(rel, []).append(f["name"])
                    break
    for f in features:
        for g in overrides.get("features", {}).get(f["name"], {}).get("sqltests", []):
            ms = [rel for rel in files["sqltests"] if glob_match(rel, g)]
            if not ms:
                errors.append("sqltest override matches nothing: %s -> %s" % (f["name"], g))
            for rel in ms:
                sql_test_owner.setdefault(rel, []).append(f["name"])
    sql_tests_for = {f["name"]: sorted(r for r, owners in sql_test_owner.items() if f["name"] in owners) for f in features}
    for rel in files["sqltests"]:
        if "sqltests/" + rel not in server_used and not sql_test_owner.get(rel):
            orphans["sqltests"].append(rel)

    app_ids = {}
    feature_of_app = {}
    for name, rels in owned["app"].items():
        for rel in rels:
            feature_of_app[rel] = name
    for rel in files["app"]:
        owner = feature_of_app.get(rel)
        if owner is None or owner.startswith("infra:"):
            continue
        for ident in ID_RE.findall(read(APP / rel)):
            if "\\(" in ident:
                continue
            app_ids.setdefault(ident, set()).add(owner)

    tours = {f["name"]: {} for f in features}
    tour_claimed = set()
    infra_tour = set()
    for rel in files["uitests"]:
        if any(glob_match(rel, g) for g in ignore):
            tour_claimed.add(rel)
            continue
        literals = set(STRING_RE.findall(read(UIT / rel)))
        hits = {}
        for ident in literals:
            owners = app_ids.get(ident)
            if owners and len(owners) == 1:
                o = next(iter(owners))
                hits[o] = hits.get(o, 0) + 1
        stem_words = set(camel_words(stem_of(rel)))
        for f in features:
            n = hits.get(f["name"], 0)
            if n >= 2:
                tours[f["name"]][rel] = n
                tour_claimed.add(rel)
            tokens = set()
            if f["kind"] in ("tab", "phone app"):
                tokens.add(re.sub(r"\s*\(.*\)$", "", f["name"]).lower())
                if f["alias"]:
                    tokens.add(f["alias"].lower())
            tokens = {t for t in tokens if len(t) >= 4}
            if tokens & stem_words:
                tours[f["name"]][rel] = max(tours[f["name"]].get(rel, 0), 1)
                tour_claimed.add(rel)
            for g in feature_extra[f["name"]]["tour_globs"]:
                if glob_match(rel, g):
                    tours[f["name"]][rel] = max(tours[f["name"]].get(rel, 0), 1)
                    tour_claimed.add(rel)
        for name, spec in infra.items():
            for g in spec.get("tours", []):
                if glob_match(rel, g):
                    tour_claimed.add(rel)
                    infra_tour.add(rel)
    for g_name, spec in infra.items():
        for g in spec.get("tours", []):
            if not any(glob_match(r, g) for r in files["uitests"]):
                errors.append("infrastructure tour matches nothing: %s -> %s" % (g_name, g))
    for f in features:
        for g in feature_extra[f["name"]]["tour_globs"]:
            if not any(glob_match(r, g) for r in files["uitests"]):
                errors.append("tour override matches nothing: %s -> %s" % (f["name"], g))
    orphans["uitests"] = [r for r in files["uitests"] if r not in tour_claimed]

    return {
        "files": files,
        "features": features,
        "owned": owned,
        "ignored": ignored,
        "orphans": orphans,
        "server": feature_server,
        "functions": func_files,
        "sqltests": sql_tests_for,
        "tours": tours,
        "unmatched_terms": unmatched_terms,
        "infra": infra,
        "errors": errors,
        "ignore": ignore,
    }


def group_by_dir(rels, strip_ext=True):
    groups = {}
    for rel in sorted(rels):
        d, _, base = rel.rpartition("/")
        if strip_ext and base.endswith(".swift"):
            base = base[:-6]
        groups.setdefault(d or ".", []).append(base)
    return groups


def render_files(label, rels, prefix):
    if not rels:
        return []
    lines = ["- %s:" % label]
    for d, names in sorted(group_by_dir(rels).items()):
        shown = prefix + (d if d != "." else "")
        shown = shown.rstrip("/")
        lines.append("  - `%s/`: %s" % (shown, ", ".join(names)))
    return lines


def render(data):
    out = []
    w = out.append
    features = data["features"]
    files = data["files"]
    w("# Ledger file map")
    w("")
    w("Generated by `python3 native/tools/ops/file_map.py` from the code, `GAME_MAP.md` and `file_map_overrides.json`. Do not edit by hand.")
    w("Before changing a feature, look it up here. After adding or moving files, run the script again; CI fails when this file is out of date (`--check`).")
    w("Paths: `A:` is `native/App/Ledger/`, `E:` is `native/Engine/Sources/`, `S:` is `supabase/migrations/`, `T:` is `native/App/LedgerUITests/`.")
    w("Each app and engine file has one owner: the most specific rule wins. Server migrations and tours can serve several features.")
    w("")
    empty = []
    rows = []
    for f in features:
        a = data["owned"]["app"].get(f["name"], [])
        e = data["owned"]["engine"].get(f["name"], [])
        s = data["server"].get(f["name"], []) + data["functions"].get(f["name"], [])
        t = sorted(data["tours"][f["name"]])
        rows.append((f["name"], f["kind"], len(a), len(e), len(s), len(t)))
        if not a and not e:
            empty.append(f["name"])
    infra_totals = {}
    for key, rels in data["owned"]["app"].items():
        if key.startswith("infra:"):
            infra_totals[key[6:]] = infra_totals.get(key[6:], 0) + len(rels)
    for key, rels in data["owned"]["engine"].items():
        if key.startswith("infra:"):
            infra_totals[key[6:]] = infra_totals.get(key[6:], 0) + len(rels)
    total_orphans = sum(len(v) for v in data["orphans"].values())
    w("## Summary")
    w("")
    w("- Features mapped: %d (tabs %d, phone apps %d, systems %d, screens %d)." % (
        len(features),
        sum(1 for f in features if f["kind"] == "tab"),
        sum(1 for f in features if f["kind"] == "phone app"),
        sum(1 for f in features if f["kind"] == "system"),
        sum(1 for f in features if f["kind"] == "screen")))
    w("- Features with no files: %d." % len(empty))
    w("- Files read: app %d, engine %d, tours %d, migrations %d, server functions %d, SQL tests %d." % tuple(len(files[k]) for k in ("app", "engine", "uitests", "migrations", "functions", "sqltests")))
    w("- Shared infrastructure files (design system, core, test kits; not a feature): %d." % sum(infra_totals.values()))
    w("- Orphans (match no feature and no shared group): %d." % total_orphans)
    w("")
    w("| Feature | Kind | App | Engine | Server | Tours |")
    w("|---|---|---|---|---|---|")
    for r in rows:
        w("| %s | %s | %d | %d | %d | %d |" % r)
    w("")
    w("## Features")
    for f in features:
        a = data["owned"]["app"].get(f["name"], [])
        e = data["owned"]["engine"].get(f["name"], [])
        s = data["server"].get(f["name"], [])
        fn = data["functions"].get(f["name"], [])
        st = data["sqltests"].get(f["name"], [])
        t = sorted(data["tours"][f["name"]], key=lambda r: (-data["tours"][f["name"]][r], r))
        w("")
        w("### %s (%s)" % (f["name"], f["kind"]))
        lines = []
        lines += render_files("Screens and app logic", a, "A:")
        lines += render_files("Engine rules", e, "E:")
        if s:
            lines.append("- Server migrations: " + ", ".join(Path(x).stem for x in s))
        if fn:
            lines.append("- Server functions: " + ", ".join(sorted(fn)))
        if st:
            lines.append("- Server SQL tests: " + ", ".join(Path(x).stem for x in st))
        if t:
            shown = [Path(x).stem for x in t[:10]]
            more = len(t) - len(shown)
            lines.append("- Tours: " + ", ".join(shown) + (" (+%d more)" % more if more > 0 else ""))
        if not lines:
            lines.append("- No files.")
        out.extend(lines)
        miss = data["unmatched_terms"].get(f["name"])
        if miss:
            w("- Server names in GAME_MAP found in no migration: " + ", ".join(sorted(miss)))
    w("")
    w("## Features with no files")
    w("")
    if empty:
        for n in empty:
            w("- " + n)
    else:
        w("- None.")
    w("")
    w("## Shared infrastructure (not a feature)")
    w("")
    for name in sorted(data["infra"]):
        a = data["owned"]["app"].get("infra:" + name, [])
        e = data["owned"]["engine"].get("infra:" + name, [])
        extra = []
        for g in data["infra"][name].get("server", []) + data["infra"][name].get("functions", []) + data["infra"][name].get("tours", []):
            extra.append(g)
        w("")
        w("### %s" % name)
        out.extend(render_files("App", a, "A:"))
        out.extend(render_files("Engine", e, "E:"))
        if extra:
            w("- Server and tours: " + ", ".join(sorted(extra)))
    w("")
    w("## Orphans")
    w("")
    if total_orphans == 0:
        w("- None.")
    for layer, label, prefix in (("app", "App", "A:"), ("engine", "Engine", "E:"), ("migrations", "Server migrations", "S:"), ("functions", "Server functions", "supabase/functions/"), ("sqltests", "Server SQL tests", "supabase/tests/"), ("uitests", "Tours", "T:")):
        rels = data["orphans"][layer]
        if rels:
            w("")
            w("**%s (%d)**" % (label, len(rels)))
            out.extend(render_files(label, [], prefix))
            for d, names in sorted(group_by_dir(rels).items()):
                shown = (prefix + d).rstrip("/")
                w("- `%s/`: %s" % (shown, ", ".join(names)))
    w("")
    w("## Duplicates and dead code")
    w("")
    if FINDINGS.exists():
        w(read(FINDINGS).strip("\n"))
    else:
        w("- Findings file `native/plans/file_map_findings.md` is missing.")
    w("")
    return "\n".join(out)


def findings_problems():
    problems = []
    if not FINDINGS.exists():
        return ["native/plans/file_map_findings.md is missing"]
    for tok in BACKTICK_RE.findall(read(FINDINGS)):
        if tok.startswith(("A:", "E:", "T:", "S:")) and "*" not in tok:
            root = {"A": APP, "E": ENG, "T": UIT, "S": MIG}[tok[0]]
            if not (root / tok[2:]).exists():
                problems.append("findings name a missing file: " + tok)
    return problems


def audit():
    files = collect()
    app_text = {rel: read(APP / rel) for rel in files["app"]}
    eng_text = {rel: read(ENG / rel) for rel in files["engine"] if rel.endswith(".swift")}
    test_text = {}
    for p in sorted(ENG_TESTS.rglob("*.swift")):
        test_text[p.relative_to(ENG_TESTS).as_posix()] = read(p)
    ui_text = {rel: read(UIT / rel) for rel in files["uitests"]}
    app_types = {}
    for rel, t in app_text.items():
        for name in TYPE_RE.findall(t):
            app_types.setdefault(name, set()).add(rel)
    word = {}
    for blob in (app_text, eng_text, test_text, ui_text):
        for t in blob.values():
            for w_ in set(re.findall(r"[A-Za-z_]\w*", t)):
                word[w_] = word.get(w_, 0) + 1
    print("== types declared in more than one app file")
    for name in sorted(app_types):
        if len(app_types[name]) > 1:
            print(name, sorted(app_types[name]))
    refs = {rel: set() for rel in app_text}
    for rel, t in app_text.items():
        words = set(re.findall(r"[A-Za-z_]\w*", t))
        for name in words:
            for target in app_types.get(name, ()):
                if target != rel:
                    refs[rel].add(target)
    member_re = re.compile(r"^[ \t]*(?:@\w+[ \t]+)*(?:(?:public|internal|private|fileprivate|static|final|mutating|nonisolated|override)[ \t]+)*(?:func|var|let|case)[ \t]+(\w+)", re.M)
    member_home = {}
    for rel, t in app_text.items():
        for name in set(member_re.findall(t)):
            member_home.setdefault(name, set()).add(rel)
    for rel, t in app_text.items():
        words = set(re.findall(r"[A-Za-z_]\w*", t))
        for name in words:
            homes = member_home.get(name)
            if homes and len(homes) == 1 and len(name) >= 6:
                target = next(iter(homes))
                if target != rel:
                    refs[rel].add(target)
    roots = {"LedgerApp.swift"}
    seen = set(roots)
    stack = list(roots)
    while stack:
        cur = stack.pop()
        for nxt in refs.get(cur, ()):
            if nxt not in seen:
                seen.add(nxt)
                stack.append(nxt)
    print("== app files not reachable from LedgerApp.swift")
    for rel in sorted(app_text):
        if rel not in seen:
            print(rel)
    print("== engine funcs with no caller")
    from collections import Counter
    word_re = re.compile(r"[A-Za-z_]\w*")

    def counts(blob):
        c = Counter()
        for t in blob.values():
            c.update(word_re.findall(t))
        return c

    c_prod = counts(app_text) + counts(eng_text)
    c_test = counts(test_text) + counts(ui_text)
    decl_re = re.compile(r"^[ \t]*(?:@\w+[ \t]+)*(?:(?:public|internal|private|fileprivate|static|final|mutating|nonisolated|override)[ \t]+)*func[ \t]+(\w+)", re.M)
    decl_count = Counter()
    for t in eng_text.values():
        decl_count.update(decl_re.findall(t))
    for t in app_text.values():
        decl_count.update(decl_re.findall(t))
    skip = {"body", "init", "encode", "hash", "makeBody", "updateUIView", "makeUIView", "makeCoordinator", "reduce", "path", "sizeThatFits", "layoutSubviews", "==", "<"}
    for rel in sorted(eng_text):
        names = sorted(set(n for n in decl_re.findall(eng_text[rel]) if n not in skip))
        dead = []
        tests_only = []
        for n in names:
            if c_prod[n] - decl_count[n] <= 0:
                (tests_only if c_test[n] else dead).append(n)
        if dead:
            print("DEAD", rel, ", ".join(dead))
        if tests_only:
            print("TESTS-ONLY", rel, ", ".join(tests_only))


def main(argv):
    if "--audit" in argv:
        audit()
        return 0
    data = main_build()
    problems = data["errors"] + findings_problems()
    text = render(data)
    if "--check" in argv:
        current = read(OUTPUT) if OUTPUT.exists() else ""
        if problems:
            print("file_map: problems:")
            for p in problems:
                print("  " + p)
            return 1
        if current != text:
            print("file_map: native/plans/FILE_MAP.md is out of date. Run: python3 native/tools/ops/file_map.py")
            return 1
        print("file_map: FILE_MAP.md is current")
        return 0
    if problems:
        print("file_map: problems:")
        for p in problems:
            print("  " + p)
        return 1
    OUTPUT.write_text(text, encoding="utf-8")
    print("file_map: wrote %s" % OUTPUT.relative_to(REPO))
    total_orphans = sum(len(v) for v in data["orphans"].values())
    print("features %d, orphans %d" % (len(data["features"]), total_orphans))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
