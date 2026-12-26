import collections
import json
import pathlib
import re
import subprocess
import sys

HOME = pathlib.Path.home()
ROOT = HOME / "ledger-films-shots79"
OUT = HOME / "ledger-films-docs" / "docs" / "qa" / "shots79"
COMMIT = "5b7252b0a"

RULES = [
    (r"^founding-(.*)", "start-company", r"\1"),
    (r"^fresh-home", "home-day1", "home-after-first-day"),
    (r"^fresh-company-(.*)", "new-company", r"\1"),
    (r"season|battle", "p20", "battle-pass"),
    (r"^new-(.*)", "new-company", r"\1"),
    (r"apple-sign|sign-?in$|choose-game", "p03", "sign-in"),
    (r"^terms", "p04", "terms"),
    (r"^setup-(.*)", "p05", r"face-and-name-\1"),
    (r"reminder", "p11", "reminders"),
    (r"popup-day-result|day-report|next-day", "p12", "day-report"),
    (r"popup-decision-(.*)|app-inbox-message", "p14", r"question-\1"),
    (r"alarm|gallery-popups", "p15", "alarm"),
    (r"money-trouble", "p16", "money-trouble"),
    (r"review-popup|quarter", "p18", "quarterly-review"),
    (r"^app-goals|^home-goals", "p19", "goals"),
    (r"^company-overview", "p22", "today-self"),
    (r"^second-company-overview", "p22", "today-second"),
    (r"^managed-overview", "p22", "today-manager"),
    (r"^company-manage", "p23", "manage"),
    (r"^second-company-manage", "p23", "manage-second"),
    (r"^managed-manage(?!r)(.*)", "p23", r"manage-manager\1"),
    (r"^company-results", "p24", "results"),
    (r"company-settings", "p25", "settings"),
    (r"^company-sales-item", "p27", "price"),
    (r"^managed-price", "p27", "price-manager"),
    (r"^company-sales", "p26", "selling"),
    (r"^second-company-sales", "p26", "selling-second"),
    (r"^managed-sales", "p26", "selling-manager"),
    (r"empty-customers|customers|reviews", "p28", "customers"),
    (r"^company-marketing", "p29", "marketing"),
    (r"^managed-campaign", "p29", "campaign"),
    (r"brand", "p30", "brand"),
    (r"^build-(.*place.*|own-plot|finished-building)", "p32", r"place-\1"),
    (r"^company-licences", "p33", "licences"),
    (r"contracts|projects|tender", "p34", "jobs-and-bids"),
    (r"city-jobs|services", "p35", "small-jobs"),
    (r"factory|energy|software|salmon", "p36", "what-it-makes"),
    (r"car-dealer", "p37", "car-dealer"),
    (r"^locations|open-store", "p39", "another-location"),
    (r"abroad", "p40", "abroad"),
    (r"franchise", "p41", "franchise"),
    (r"sell-company|group-company-owners", "p42", "sell-company"),
    (r"close-company", "p43", "close-company"),
    (r"^company-team", "p44", "team"),
    (r"^second-company-team", "p44", "team-second"),
    (r"^managed-team", "p44", "team-manager"),
    (r"^company-hire|^managed-hire(.*)|popup-hire-applicant-(.*)", "p45", r"hire\1\2"),
    (r"^company-worker", "p46", "worker"),
    (r"^managed-worker", "p46", "worker-manager"),
    (r"^company-perks", "p50", "perks"),
    (r"staff-plan|staffing", "p52", "staffing-plan"),
    (r"^managed-manager", "p55", "manager"),
    (r"^managed-suppliers", "p59", "supplies-manager"),
    (r"^managed-supplier-list", "p60", "choose-seller"),
    (r"^managed-supplier$", None, ""),
    (r"map-layers", "p62", "map-layers"),
    (r"^company-equipment", "p64", "equipment"),
    (r"^managed-equipment-item", "p65", "machine"),
    (r"^managed-equipment", "p64", "equipment-manager"),
    (r"^company-customise-logo", "p67", "logo"),
    (r"^company-customise-banner", "p67", "banner"),
    (r"^company-customise-name", "p68", "name-and-sign"),
    (r"^company-customise$", "p66", "company-look"),
    (r"luxury(.*)", "luxury", r"page\1"),
    (r"airstay|air-stay|world-.*stay", "airstay", "airstay"),
    (r"^first-home", "home-day1", "first-home"),
]


def page_of(label):
    for pattern, page, state in RULES:
        m = re.search(pattern, label)
        if m:
            words = m.expand(state).strip("-")
            return page, words
    return None, None


def clean(human):
    name = re.sub(r"_\d+_[0-9A-F-]{36}(?=\.\w+$)", "", human)
    stem = pathlib.Path(name).stem
    step = 1
    m = re.search(r"~d(\d+)", stem)
    if m:
        step = int(m[1]) + 1
        stem = stem[: m.start()]
    stem = re.sub(r"^test\w+?-", "", stem)
    stem = re.sub(r"^(view|popup)\s+", r"\1-", stem).replace(" ", "-")
    stem = re.sub(r"^[A-Z][0-9]?-?\d+[-_]", "", stem)
    return stem, step, name


def main(sets):
    OUT.mkdir(parents=True, exist_ok=True)
    rows = []
    unfiled = []
    missed = []
    used = collections.Counter()
    for which in sets:
        for manifest in sorted((ROOT / which).glob("*/manifest.json")):
            group = manifest.parent.name
            for test in json.loads(manifest.read_text()):
                for a in test["attachments"]:
                    label, step, name = clean(a["suggestedHumanReadableName"])
                    if name.startswith("SKIPPED"):
                        text = (manifest.parent / a["exportedFileName"]).read_text(errors="replace")
                        missed.append((which, group, text.replace("SKIPPED ", "")))
                        continue
                    if not name.endswith(".png") or name.startswith(("INSTEAD", "WIDE")):
                        continue
                    page, state = page_of(label)
                    if page is None:
                        unfiled.append(label)
                        continue
                    base = f"{page}-{state}" + ("-small" if which == "small" else "")
                    key = (which, group, label, base)
                    if step == 1:
                        used[base] += 1
                        clean.number = getattr(clean, "number", {})
                        clean.number[key] = used[base]
                    n = getattr(clean, "number", {}).get(key, 1)
                    file = base + (f"-v{n}" if n > 1 else "") + (f"-{step}" if step > 1 else "") + ".jpg"
                    subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "78", "-Z", "1600",
                                    str(manifest.parent / a["exportedFileName"]), "--out", str(OUT / file)],
                                   check=True, capture_output=True)
                    rows.append((page, file, state, which, label))
    lines = ["# Build 79 page pictures", "",
             f"App: `claude/w-80-join` `{COMMIT}`, Debug build on the iOS 27 simulator. Saves: the showcase saves and tours already in the repository.", "",
             "The server address is replaced by one that cannot resolve in the build copy, so the first-run pages can be walked without creating an account.", "",
             "A file ending `-2`, `-3` is the same page scrolled further. `-small` is iPhone SE (375 wide) with large text.", "",
             "| File | Page | State | Name in the tour |", "|---|---|---|---|"]
    for page, file, state, which, label in sorted(rows, key=lambda r: r[1]):
        lines.append(f"| {file} | {page} | {state} | {label} |")
    lines += ["", "## Steps the tours could not reach", ""]
    lines += [f"- {which}, {group.split('-', 1)[-1]}: {text}" for which, group, text in missed] or ["- none"]
    (OUT / "README.md").write_text("\n".join(lines) + "\n")
    print(len(rows), "pictures;", len({r[0] for r in rows}), "pages:", " ".join(sorted({r[0] for r in rows})))
    print("unfiled:", " ".join(sorted(set(unfiled))))


main(sys.argv[1:] or ["normal"])
