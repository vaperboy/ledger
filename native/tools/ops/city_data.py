#!/usr/bin/env python3
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SOURCES = ROOT / "native" / "Engine" / "Sources"
COUNTRIES = SOURCES / "Countries" / "Resources" / "countries.json"
CITY_MARKET = SOURCES / "Countries" / "Resources" / "city_market.json"
TRADES = SOURCES / "Businesses" / "Resources" / "trades.json"
TABLES = SOURCES / "Businesses" / "Resources" / "tables.json"
STYLES = SOURCES / "Businesses" / "Resources" / "street_styles.json"
TUNING = SOURCES / "Property" / "Resources" / "city.json"
MIGRATION = ROOT / "supabase" / "migrations" / "0201_city_data.sql"

RULES = {
    "layoutVersion": 1,
    "lotsPerBlock": 4,
    "growthFullPercent": 85,
    "hoardFreeShare": 0.05,
    "hoardSteep": 7,
    "shareMinimumPlaces": 40,
    "landTaxBasePpm": 10000,
    "landTaxSharePpm": 60000,
    "emptyPlotStepPercent": 25,
    "emptyPlotCapPercent": 400,
    "emptyLeaseDays": 30,
    "sellBackPercent": 85,
    "depositMonths": 3,
    "placesPerCompany": 12,
    "missedPeriodsLimit": 3,
    "cityBusyPercent": 60,
    "botFillPercent": 30,
    "walkDistance": 4,
    "residentM2": 40,
    "workerM2": 30,
    "customerM2": 3,
}

PERCENT_TIERS = [85, 100, 100, 115, 130]
CITY_TIER_LIMITS = [30, 150, 400, 1000, 3000]
CITY_TIER_CYCLES = [2, 3, 4, 5, 6, 7]

AREAS = [
    {"name": "Centre", "district": "Centre", "pricePercent": 150, "footfall": 12000, "floorsMin": 5, "floorsMax": 11,
     "hours": [1, 1, 1, 1, 1, 2, 4, 7, 9, 8, 8, 9, 10, 9, 8, 8, 9, 10, 9, 8, 7, 6, 4, 2]},
    {"name": "Old Town", "district": "Old Town", "pricePercent": 120, "footfall": 8000, "floorsMin": 3, "floorsMax": 5,
     "hours": [1, 1, 0, 0, 0, 1, 2, 4, 5, 6, 7, 8, 9, 8, 7, 7, 8, 8, 9, 10, 9, 7, 5, 3]},
    {"name": "Riverside", "district": "Riverside", "pricePercent": 100, "footfall": 6000, "floorsMin": 3, "floorsMax": 7,
     "hours": [1, 0, 0, 0, 0, 1, 3, 5, 6, 6, 7, 8, 8, 8, 7, 7, 8, 9, 10, 10, 8, 6, 4, 2]},
    {"name": "Harbour", "district": "Outskirts", "pricePercent": 70, "footfall": 2200, "floorsMin": 1, "floorsMax": 2,
     "hours": [1, 1, 1, 1, 3, 7, 10, 9, 8, 8, 7, 6, 7, 7, 8, 9, 7, 4, 2, 1, 1, 1, 1, 1]},
    {"name": "Suburbs", "district": "Outskirts", "pricePercent": 70, "footfall": 3000, "floorsMin": 1, "floorsMax": 2,
     "hours": [0, 0, 0, 0, 0, 1, 4, 9, 7, 4, 3, 3, 4, 4, 5, 8, 10, 10, 9, 7, 5, 3, 1, 0]},
    {"name": "Countryside", "district": "Outskirts", "pricePercent": 40, "footfall": 500, "floorsMin": 1, "floorsMax": 1,
     "hours": [0, 0, 0, 0, 1, 3, 5, 6, 6, 6, 6, 7, 7, 6, 6, 6, 5, 4, 3, 2, 1, 0, 0, 0]},
]
CENTRE, OLD_TOWN, RIVERSIDE, HARBOUR, SUBURBS, COUNTRYSIDE = range(6)
LAND_KINDS = {HARBOUR: "warehouse", COUNTRYSIDE: "farm"}
MIN_SIDES = {"airline": 5, "power": 5, "indoorski": 5, "club": 10}
CELL_M2 = 144
TIMBER_CAPS = {"wooden": 5, "falured": 5, "fiwood": 5, "timber": 5, "chalet": 5, "halftimber": 5, "colombage": 5, "tudor": 5,
               "hanok": 2, "machiya": 3, "laceterrace": 4, "federation": 4}
TOWER_STYLES = {"glasstower", "glassca", "aetower", "krtower", "gardentower"}
MODERN_STYLES = {"nordic", "functionalist", "panel", "bauhaus", "swissmodern", "mxmodern", "dkmodern", "fimodern", "jpmodern", "coastal",
                 "modernistbr", "islamicmodern", "rationalist", "zakkyo"}
MODERN_CAP, OLD_CAP = 16, 8

USE_AREAS = {
    "office": [CENTRE, SUBURBS, OLD_TOWN],
    "shop": [OLD_TOWN, CENTRE, RIVERSIDE, SUBURBS],
    "kitchen": [CENTRE, OLD_TOWN, RIVERSIDE],
    "clinic": [CENTRE, SUBURBS],
    "gym": [RIVERSIDE, SUBURBS],
    "hotel": [CENTRE, RIVERSIDE],
    "warehouse": [HARBOUR, SUBURBS],
    "industrial": [HARBOUR, SUBURBS],
    "yard": [HARBOUR, COUNTRYSIDE, SUBURBS],
    "slope": [COUNTRYSIDE, COUNTRYSIDE],
}
TRADE_AREAS = {"farm": [COUNTRYSIDE, COUNTRYSIDE], "vineyard": [COUNTRYSIDE, COUNTRYSIDE], "salmon": [HARBOUR, HARBOUR]}
FARM_TRADES = {"farm", "vineyard"}
KIND_BY_USE = {"shop": "shopBuilding", "kitchen": "shopBuilding", "gym": "shopBuilding", "hotel": "shopBuilding",
               "office": "office", "clinic": "office", "warehouse": "warehouse", "industrial": "warehouse",
               "yard": "emptyPlot", "slope": "forest"}
EXTRA_USES = {"kitchen": ["shop"], "clinic": ["office"], "gym": ["shop"], "industrial": ["warehouse"]}

EXTRAS = {
    CENTRE: [("plot", 300), ("plot", 600), ("plot", 1600), ("house", 900), ("house", 900)],
    OLD_TOWN: [("plot", 300), ("plot", 700), ("plot", 1300), ("house", 120), ("house", 240), ("house", 900), ("house", 900)],
    RIVERSIDE: [("plot", 300), ("plot", 700), ("plot", 1700), ("house", 120), ("house", 240), ("house", 900)],
    HARBOUR: [("plot", 700), ("plot", 1300), ("plot", 3000), ("plot", 6000), ("warehouse", 400), ("warehouse", 1500)],
    SUBURBS: [("plot", 300), ("plot", 300), ("plot", 700), ("plot", 1300), ("plot", 1700),
              ("house", 120), ("house", 120), ("house", 120), ("house", 240), ("house", 360), ("house", 900)],
    COUNTRYSIDE: [("plot", 700), ("plot", 1300), ("plot", 3000), ("plot", 6000), ("plot", 6000),
                  ("farm", 2000), ("farm", 2000), ("farm", 3500), ("forest", 30000), ("forest", 80000),
                  ("house", 200), ("house", 360)],
}

STYLES_BY_COUNTRY = {
    "NO": ["wooden:Wooden town house", "brick:Brick town block", "nordic:Nordic modern"],
    "SE": ["falured:Red timber house", "stucco:Stucco stone house", "functionalist:Functionalist"],
    "PL": ["tenement:Painted tenement", "gothic:Brick Gothic", "panel:Modernist slab"],
    "LT": ["oldbaroque:Old town baroque", "redbrick:Red brick", "timber:Timber house"],
    "DE": ["halftimber:Half-timbered", "altbau:Grand old apartment block", "bauhaus:Bauhaus"],
    "UK": ["victorian:Victorian brick terrace", "georgian:Georgian", "tudor:Tudor"],
    "FR": ["haussmann:Haussmann stone", "provencal:Provencal", "colombage:Timber framed"],
    "ES": ["andalusian:Andalusian white", "eixample:Eixample block", "mudejar:Mudejar brick"],
    "NL": ["canal:Canal house", "amsterdamschool:Amsterdam School"],
    "US": ["brownstone:Brownstone", "mainstreet:Main Street brick", "glasstower:Glass tower"],
    "CA": ["redbrickca:Red brick row", "chateau:Chateau style", "glassca:Glass tower"],
    "AU": ["federation:Federation", "laceterrace:Iron lace terrace", "coastal:Coastal modern"],
    "JP": ["machiya:Machiya townhouse", "zakkyo:Signboard tower", "jpmodern:Japanese modern"],
    "KR": ["hanok:Hanok", "villa:Red brick villa", "krtower:Glass tower"],
    "BR": ["colonialbr:Colonial colour", "modernistbr:Brazilian modernist"],
    "CH": ["chalet:Chalet", "oldtownch:Old town stone", "swissmodern:Swiss modern"],
    "MX": ["colonialmx:Colonial colour", "hacienda:Hacienda", "mxmodern:Mexican modern"],
    "AE": ["windtower:Wind tower", "islamicmodern:Modern arabesque", "aetower:Glass tower"],
    "IT": ["palazzo:Palazzo", "coloured:Painted harbour house", "rationalist:Rationalist"],
    "DK": ["gabled:Gabled harbour house", "dkbrick:Yellow brick", "dkmodern:Danish modern"],
    "FI": ["fiwood:Wooden house", "nationalromantic:National Romantic", "fimodern:Finnish modern"],
    "IE": ["georgianie:Georgian brick", "shopfront:Painted shopfront"],
    "SG": ["shophouse:Shophouse", "colonialsg:Colonial white", "gardentower:Garden tower"],
}

HOUSE_PRICE, HOUSE_RENT = 30000, 1400
LAND_RENT_MILLE, FOREST_LAND_SHARE = 35, 0.115
BUILDINGS = SOURCES / "Property" / "Resources" / "buildings.json"


def load(path):
    return json.loads(path.read_text())


def trade_list():
    trades = load(TRADES)["trades"]
    return list(trades.values()) if isinstance(trades, dict) else trades


def trade_needs():
    out = []
    for t in trade_list():
        prem = t.get("prem")
        if not prem or t.get("fam") == "rent" or prem[0] == "none":
            continue
        use, m2 = prem[0], prem[1]
        if use == "home":
            extra = t.get("prem45")
            use, m2 = (extra[0], extra[1]) if extra else ("office", 40)
        out.append({"trade": t["id"], "name": t["n"], "use": use, "m2": int(m2), "minSize": t.get("minSize", 1), "maxSize": t.get("maxSize", 1)})
    return out


def entry(kind, use, m2, uses, land):
    return {"kind": kind, "use": use, "m2": m2, "uses": uses, "land": land}


def mixes(needs):
    mix = [[] for _ in AREAS]
    turn = {}
    for n in needs:
        use = n["use"]
        options = USE_AREAS[use]
        i = turn.get(use, 0)
        turn[use] = i + 1
        chosen = TRADE_AREAS.get(n["trade"], [options[i % len(options)], options[(i + 1) % len(options)]])
        for area in chosen:
            kind = KIND_BY_USE[use]
            land = use in ("yard", "slope")
            if n["trade"] in FARM_TRADES:
                kind, land = "farm", False
            made = entry(kind, use, n["m2"], [use] + EXTRA_USES.get(use, []), land)
            if n["trade"] in MIN_SIDES:
                made["minLandM2"] = MIN_SIDES[n["trade"]] ** 2 * CELL_M2
            mix[area].append(made)
    for area, extras in EXTRAS.items():
        for name, m2 in extras:
            if name == "plot":
                mix[area].append(entry("emptyPlot", "yard", m2, ["yard"], True))
            elif name == "house":
                mix[area].append(entry("house", "house", m2, [], False))
            elif name == "warehouse":
                mix[area].append(entry("warehouse", "warehouse", m2, ["warehouse"], False))
            elif name == "farm":
                mix[area].append(entry("farm", "yard", m2, ["yard"], False))
            else:
                mix[area].append(entry("forest", "slope", m2, [], True))
    return mix


def coprime_step(n):
    step = max(1, round(n * 0.38))
    while math.gcd(step, n) != 1:
        step += 1
    return step


def rates():
    premises = load(TABLES)["PREM"]
    land_price = int(load(BUILDINGS)["plot"]["basePricePerM2"])
    out = {}
    for use in ("office", "shop", "kitchen", "industrial", "warehouse", "hotel", "clinic", "yard", "gym"):
        out[use] = {"price": int(premises[use][2]), "rent": int(premises[use][1])}
    out["slope"] = {"price": half_up(land_price * FOREST_LAND_SHARE), "rent": int(premises["slope"][1])}
    out["house"] = {"price": HOUSE_PRICE, "rent": HOUSE_RENT}
    out["land"] = {"price": land_price, "rent": LAND_RENT_MILLE}
    return out


def half_up(x):
    return int(math.floor(x + 0.5))


def cities():
    overlay = load(CITY_MARKET)["countries"]
    out = []
    for country in load(COUNTRIES):
        code = country["code"]
        patch = overlay.get(code, {})
        listed = [dict(c, **patch.get("cities", {}).get(c["id"], {})) for c in country["cities"]]
        known = {c["id"] for c in listed}
        listed += [c for c in patch.get("add", []) if c["id"] not in known]
        out += [(code, c["id"], half_up(c.get("pop", 0)), half_up(c.get("rent", 1) * 1000), c.get("name", c["id"])) for c in listed]
    return out


def street_templates(country, style):
    lasts = []
    for name in country.get("names", {}).get("last", []):
        if name not in lasts:
            lasts.append(name)
    lasts = lasts[:40] or ["Nova"]
    out = []
    for i, last in enumerate(lasts):
        compact = last.replace(" ", "")
        if compact.startswith("de"):
            compact = compact[2:]
        forms = {
            "german": [compact + s + " {n}" for s in ("straße", "weg", "allee", "platz")],
            "dutch": [compact + s + " {n}" for s in ("straat", "laan", "weg")],
            "norwegian": [compact + s + " {n}" for s in ("s gate", "veien", "gata")],
            "swedish": [compact + s + " {n}" for s in ("gatan", "vägen")],
            "danish": [compact + s + " {n}" for s in ("s Allé", "vej", "gade")],
            "finnish": [compact + s + " {n}" for s in ("nkatu", "ntie")],
            "polish": ["ul. " + last + " {n}"],
            "lithuanian": [last + " g. {n}"],
            "french": ["{n} " + s + " " + last for s in ("Rue", "Avenue", "Boulevard", "Place")],
            "spanish": [s + " " + last + ", {n}" for s in ("Calle", "Avenida", "Paseo")],
            "italian": [s + " " + last + " {n}" for s in ("Via", "Corso", "Viale")],
            "portuguese": [s + " " + last + ", {n}" for s in ("Rua", "Avenida", "Travessa")],
            "japanese": [last + " {n}-chome"],
            "korean": [last + "-ro {n}"],
            "american": ["{n} " + last + " " + s for s in ("Street", "Avenue", "Boulevard", "Drive")],
        }.get(style, ["{n} " + last + " " + s for s in ("Street", "Road", "Lane", "Way", "Row")])
        out.append(forms[i % len(forms)])
    return out


def streets():
    styles = load(STYLES)
    return {c["code"]: street_templates(c, styles.get(c["code"], "")) for c in load(COUNTRIES)}


def roads():
    listed = json.loads((ROOT / "docs" / "city_roads.json").read_text())
    out = {}
    for code, r in listed.items():
        out[code] = {
            "pattern": r["pattern"], "curviness": round(r["curviness"] * 100),
            "roundabouts": round(r["junctionShare"]["roundabout"] * 100), "lights": round(r["junctionShare"]["lights"] * 100),
            "driveSide": r["driveSide"], "centreLine": r["centreLine"], "edgeLine": r["edgeLine"],
            "trams": r["trams"], "cycleTracks": r["cycleTracks"], "trees": round(r["treeDensity"] * 100),
            "floorsMax": r["floorsMax"], "towerFloorsMax": r["towerDistrictFloorsMax"],
        }
    return out


def floor_caps(listed):
    rows = []
    for code, r in listed.items():
        by_area = [r["floorsMax"]["centre"], r["floorsMax"]["centre"], r["floorsMax"]["inner"], r["towerFloorsMax"], r["floorsMax"]["suburb"], r["floorsMax"]["industry"]]
        rows += [[q(code), str(area), str(cap)] for area, cap in enumerate(by_area)]
    return rows


def area_land(index):
    kind = LAND_KINDS.get(index, "house")
    return {"landKind": kind, "landMille": round(load(BUILDINGS)["kinds"][kind]["landPriceFactor"] * 1000)}


def style_cap(code, style):
    if style in TIMBER_CAPS:
        return TIMBER_CAPS[style]
    if style in TOWER_STYLES:
        return None
    return MODERN_CAP if style in MODERN_STYLES else OLD_CAP


def styles():
    out = {}
    for code, listed in STYLES_BY_COUNTRY.items():
        out[code] = []
        for entry_ in listed:
            style, name = entry_.split(":", 1)
            cap = style_cap(code, style)
            out[code].append({"id": style, "name": name} | ({"floorsMax": cap} if cap else {}))
    return out


def build():
    needs = trade_needs()
    mix = mixes(needs)
    areas = [dict(a, **area_land(i), step=coprime_step(len(mix[i])), mix=mix[i]) for i, a in enumerate(AREAS)]
    return {"rules": RULES, "percentTiers": PERCENT_TIERS, "cityTierLimits": CITY_TIER_LIMITS, "cityTierCycles": CITY_TIER_CYCLES,
            "rates": rates(), "areas": areas, "needs": needs, "streets": streets(),
            "styles": styles(),
            "roads": roads()}


def q(text):
    return "'" + text.replace("'", "''") + "'"


def array(values):
    return "array[" + ", ".join(str(v) for v in values) + "]" if values else "'{}'"


def text_array(values):
    return "array[" + ", ".join(q(v) for v in values) + "]::text[]" if values else "'{}'::text[]"


def block(table, columns, rows, keys):
    body = ",\n".join("  (" + ", ".join(r) + ")" for r in rows)
    return f"insert into public.{table} ({columns}) values\n{body}\non conflict ({keys}) do nothing;\n"


def sql(data):
    out = []
    rule_rows = [[q(k), str(v)] for k, v in data["rules"].items()]
    out.append(block("city_rules", "key, value", rule_rows, "key"))
    out.append(block("city_lists", "key, numbers", [[q("percentTiers"), array(data["percentTiers"])], [q("cityTierLimits"), array(data["cityTierLimits"])],
                                                   [q("cityTierCycles"), array(data["cityTierCycles"])]], "key"))
    out.append(block("city_rates", "use, price, rent", [[q(k), str(v["price"]), str(v["rent"])] for k, v in data["rates"].items()], "use"))
    out.append(block("city_area_kinds", "area, name, district, price_percent, footfall, floors_min, floors_max, step, hours, land_mille",
                     [[str(i), q(a["name"]), q(a["district"]), str(a["pricePercent"]), str(a["footfall"]), str(a["floorsMin"]), str(a["floorsMax"]),
                       str(a["step"]), array(a["hours"]), str(a["landMille"])] for i, a in enumerate(data["areas"])], "area"))
    out.append(block("city_mix", "area, idx, kind, use, m2, uses, land, min_land_m2",
                     [[str(i), str(j), q(e["kind"]), q(e["use"]), str(e["m2"]), text_array(e["uses"]), "true" if e["land"] else "false", str(e.get("minLandM2", 0))]
                      for i, a in enumerate(data["areas"]) for j, e in enumerate(a["mix"])], "area, idx"))
    out.append(block("city_trades", "trade, use, name, m2", [[q(n["trade"]), q(n["use"]), q(n["name"]), str(n["m2"])] for n in data["needs"]], "trade"))
    out.append(block("city_streets", "country_code, idx, template",
                     [[q(code), str(j), q(t)] for code, names in data["streets"].items() for j, t in enumerate(names)], "country_code, idx"))
    out.append(block("city_styles", "country_code, style_id, name, floors_max",
                     [[q(code), q(s["id"]), q(s["name"]), str(s.get("floorsMax", "null"))] for code, listed in data["styles"].items() for s in listed], "country_code, style_id"))
    out.append(block("city_cities", "country_code, city_id, population, rent_mille, name",
                     [[q(c), q(i), str(p), str(r), q(n)] for c, i, p, r, n in cities()], "country_code, city_id"))
    out.append(block("city_floor_caps", "country_code, area, floors", floor_caps(data["roads"]), "country_code, area"))
    return "\n".join(out)


def main():
    data = build()
    wanted = {TUNING: json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n", MIGRATION: sql(data)}
    if "--check" in sys.argv:
        stale = [str(p.relative_to(ROOT)) for p, text in wanted.items() if not p.exists() or p.read_text() != text]
        if stale:
            print("out of date: " + ", ".join(stale))
            return 1
        print("city data up to date")
        return 0
    for path, text in wanted.items():
        path.write_text(text)
        print(f"wrote {path.relative_to(ROOT)} ({len(text)} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
