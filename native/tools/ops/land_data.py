#!/usr/bin/env python3
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
COUNTRIES = ROOT / "native" / "Engine" / "Sources" / "Countries" / "Resources" / "countries.json"
MIGRATION = ROOT / "supabase" / "migrations" / "0179_shared_land.sql"
SHARE = 0.0002
FLOOR_M2 = 2_000_000
BEGIN = "insert into public.land_countries (code, area_km2) values\n"
END = "\non conflict (code) do update set area_km2 = excluded.area_km2;"

AREA_KM2 = {
    "NO": 385207, "SE": 450295, "PL": 312696, "LT": 65300, "DE": 357592, "UK": 243610, "FR": 551695, "ES": 505990,
    "NL": 41850, "US": 9833517, "CA": 9984670, "AU": 7692024, "JP": 377975, "KR": 100412, "BR": 8515767, "CH": 41285,
    "MX": 1964375, "AE": 83600, "IT": 301340, "DK": 42952, "FI": 338455, "IE": 70273, "SG": 734,
}


def codes():
    return [c["code"] for c in json.loads(COUNTRIES.read_text())]


def total_m2(code):
    return max(FLOOR_M2, round(AREA_KM2[code] * 1_000_000 * SHARE))


def sanity():
    game = codes()
    missing = [c for c in game if c not in AREA_KM2]
    extra = [c for c in AREA_KM2 if c not in game]
    assert not missing, f"no area for: {missing}"
    assert not extra, f"areas for countries the game does not have: {extra}"
    assert all(500 <= a <= 17_100_000 for a in AREA_KM2.values()), "an area is out of range"
    assert min(AREA_KM2, key=AREA_KM2.get) == "SG", "Singapore should be the smallest"
    assert max(AREA_KM2, key=AREA_KM2.get) == "CA", "Canada should be the largest"
    assert AREA_KM2["SE"] > AREA_KM2["NO"] > AREA_KM2["DE"] > AREA_KM2["PL"] > AREA_KM2["UK"]
    assert AREA_KM2["FR"] > AREA_KM2["ES"] > AREA_KM2["SE"]


def block():
    rows = [f"('{c}', {AREA_KM2[c]})" for c in codes()]
    lines = [", ".join(rows[i:i + 6]) for i in range(0, len(rows), 6)]
    return BEGIN + ",\n".join("  " + line for line in lines) + END


def main():
    sanity()
    if "--totals" in sys.argv:
        for c in sorted(codes(), key=total_m2, reverse=True):
            print(c, total_m2(c))
        return
    text = MIGRATION.read_text()
    pattern = re.compile(re.escape(BEGIN) + ".*?" + re.escape(END), re.S)
    assert pattern.search(text), "the land block is missing from the migration"
    updated = pattern.sub(lambda _: block(), text)
    if "--write" in sys.argv:
        MIGRATION.write_text(updated)
    elif updated != text:
        sys.exit("0179 does not match land_data.py: run it with --write")
    print(f"land data: {len(codes())} countries, ok")


if __name__ == "__main__":
    main()
