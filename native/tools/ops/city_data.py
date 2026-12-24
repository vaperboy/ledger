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
    "growthFullPercent": 89,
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
    "cityBusyPercent": 85,
    "botFillPercent": 45,
    "borderCycles": 2,
    "growthNoticeDays": 28,
    "townNoticeDays": 7,
    "walkDistance": 4,
    "residentM2": 40,
    "workerM2": 30,
    "customerM2": 3,
}

PERCENT_TIERS = [85, 100, 100, 115, 130]
CITY_TIER_LIMITS = [30, 150, 400, 1000, 3000]
CITY_TIER_CYCLES = [2, 3, 4, 5, 6, 7]

AREAS = [
    {"name": "Centre", "district": "Centre", "pricePercent": 150, "footfall": 12000, "floorsMin": 3, "floorsMax": 11,
     "hours": [1, 1, 1, 1, 1, 2, 4, 7, 9, 8, 8, 9, 10, 9, 8, 8, 9, 10, 9, 8, 7, 6, 4, 2]},
    {"name": "Old Town", "district": "Old Town", "pricePercent": 120, "footfall": 8000, "floorsMin": 3, "floorsMax": 5,
     "hours": [1, 1, 0, 0, 0, 1, 2, 4, 5, 6, 7, 8, 9, 8, 7, 7, 8, 8, 9, 10, 9, 7, 5, 3]},
    {"name": "Riverside", "district": "Riverside", "pricePercent": 100, "footfall": 6000, "floorsMin": 2, "floorsMax": 5,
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

LABELS = {"house": "Houses", "flats": "Flats", "shop": "Small shops", "market": "Supermarkets", "food": "Cafes and restaurants",
          "nightclub": "Nightclubs", "casino": "Casinos", "craft": "Craft workshops", "hotel": "Hotels", "office": "Offices",
          "clinic": "Clinics", "gym": "Gyms", "leisure": "Entertainment", "petrol": "Filling stations", "carlot": "Car lots",
          "parking": "Parking houses", "workshop": "Workshops", "factory": "Factories", "warehouse": "Warehouses", "farm": "Farms",
          "fishfarm": "Fish farms", "nature": "Forest, mining and ski land", "power": "Power plants"}
TRADE_CATEGORY = {"barber": "shop", "estate": "shop", "kiosk": "shop", "boutique": "shop", "pcbang": "shop", "travel": "shop",
                  "grocery": "market", "cafe": "food", "restaurant": "food", "bakery": "craft", "nightclub": "nightclub",
                  "physio": "clinic", "dental": "clinic", "gym": "gym", "fun": "leisure", "hotel": "hotel", "casino": "casino",
                  "airline": "office", "skires": "nature", "pets": "warehouse", "webshop": "warehouse", "hardware": "warehouse",
                  "event": "warehouse", "courier": "warehouse", "trucking": "warehouse", "wh3pl": "warehouse", "wholesale": "warehouse",
                  "carrepair": "workshop", "construction": "workshop", "electrician": "workshop", "plumber": "workshop",
                  "laundry": "workshop", "brewery": "craft", "furniture": "craft", "factory": "factory", "cardealer": "carlot",
                  "usedcar": "carlot", "carrental": "carlot", "salmon": "fishfarm", "farm": "farm", "vineyard": "farm",
                  "power": "power", "fuelstation": "petrol"}
BUILDING_CATEGORY = {"house": "house", "apartments": "flats", "mansion": "house", "hotel": "hotel", "casino": "casino",
                     "restaurant": "food", "shop": "shop", "office": "office", "dataCentre": "factory", "factory": "factory",
                     "warehouse": "warehouse", "farm": "farm", "parking": "parking"}
NOISY = ["nightclub", "workshop", "factory"]

ZONES = [
    {"name": "Commercial zone", "inland": "Commercial zone", "maxSide": 0, "maxFloors": 0, "flatsFrom": 2,
     "rules": {"house": 0, "flats": 0, "shop": 0, "market": 0, "food": 0, "nightclub": 0, "casino": 0, "craft": 200, "hotel": 0,
               "office": 0, "clinic": 0, "gym": 0, "leisure": 0, "parking": 0, "warehouse": 500},
     "near": [1, 3, 2, 4, 5]},
    {"name": "Old town", "inland": "Old town", "maxSide": 2, "maxFloors": 5, "flatsFrom": 1,
     "rules": {"house": 0, "flats": 0, "shop": 300, "food": 300, "craft": 200, "hotel": 0, "office": 200, "clinic": 200, "parking": 0},
     "near": [0, 2, 4, 3, 5]},
    {"name": "Riverside", "inland": "Riverside", "maxSide": 0, "maxFloors": 8, "flatsFrom": 1,
     "rules": {"house": 0, "flats": 0, "shop": 300, "food": 0, "craft": 200, "hotel": 0, "office": 200, "clinic": 200, "gym": 0,
               "leisure": 0, "parking": 0, "workshop": 200},
     "near": [1, 0, 4, 3, 5]},
    {"name": "Harbour and industry", "inland": "Industrial park", "maxSide": 0, "maxFloors": 0, "flatsFrom": 1,
     "rules": {"craft": 0, "office": 600, "food": 300, "petrol": 0, "carlot": 0, "parking": 0, "workshop": 0, "factory": 0,
               "warehouse": 0, "fishfarm": 0, "power": 0},
     "near": [5, 0, 4, 1, 2]},
    {"name": "Suburbs", "inland": "Suburbs", "maxSide": 0, "maxFloors": 4, "flatsFrom": 1,
     "rules": {"house": 0, "flats": 0, "shop": 300, "market": 0, "food": 300, "craft": 200, "office": 200, "clinic": 300, "gym": 0,
               "petrol": 0, "parking": 0, "warehouse": 500},
     "near": [2, 0, 1, 5, 3]},
    {"name": "Countryside", "inland": "Countryside", "maxSide": 0, "maxFloors": 3, "flatsFrom": 1,
     "rules": {"house": 0, "craft": 0, "hotel": 0, "office": 200, "food": 300, "leisure": 0, "petrol": 0, "workshop": 0,
               "warehouse": 500, "farm": 0, "fishfarm": 0, "nature": 0, "power": 0},
     "near": [3, 4, 2, 1, 0]},
]

EXTRA_RULES = [
    {"id": "carFreeOldTown", "text": "the old town is car free", "area": OLD_TOWN, "categories": ["parking", "petrol", "carlot"], "maxFloors": 0},
    {"id": "noNewOldTownHotels", "text": "no more hotels in the old town", "area": OLD_TOWN, "categories": ["hotel"], "maxFloors": 0},
    {"id": "churchSightLine", "text": "no towers in sight of the old church", "area": CENTRE, "categories": [], "maxFloors": 8},
]

INLAND = {"NO": "roros", "SE": "uppsala orebro vasteras kiruna", "PL": "waw krk wro poz smallpl lodz lublin bialystok suwalki zakopane",
          "LT": "vln kau siau smalllt panevezys alytus druskininkai", "DE": "muc stuttgart leipzig heidelberg rothenburg",
          "UK": "bir leeds york keswick", "FR": "par tls annecy sarlat lille", "ES": "mad granada ronda",
          "NL": "utr ein breda giethoorn", "US": "den phx dal lvg boi sfe moab", "CA": "cal ott win sask ban",
          "AU": "cbr alice", "JP": "kyo", "KR": "dae dej gwj gyj anj suw", "BR": "bsb cur bh gram",
          "CH": "brn zug dav zer stm", "MX": "cdmx gdl leon qro pue oax sma tul", "AE": "aan", "IT": "bol flr ver sie",
          "DK": "billund", "FI": "tam jyv levi rov"}

KIND_BY_USE = {"shop": "shopBuilding", "kitchen": "shopBuilding", "gym": "shopBuilding", "hotel": "shopBuilding",
               "office": "office", "clinic": "office", "warehouse": "warehouse", "industrial": "warehouse",
               "yard": "emptyPlot", "slope": "forest"}
EXTRA_USES = {"kitchen": ["shop"], "clinic": ["office"], "gym": ["shop"], "industrial": ["warehouse"]}

MIX = {
    CENTRE: """
        H:house:900 H:house:900 P:office:600:Town_hall L:yard:300
        H:house:600 H:house:600 P:office:400:Fire_station L:yard:500
        F:kitchen:350 F:hotel:2200 R:kitchen:350 L:yard:300
        F:office:40 F:shop:55 R:office:40 L:yard:500
        F:office:60 F:shop:120 R:shop:90 L:yard:300
        F:office:110 F:kitchen:70 R:office:600 L:yard:1600
        F:office:90 R:kitchen:220 R:hotel:1800 L:yard:500
        H:house:900 Q:yard:300:Park R:office:800 L:yard:300
        R:clinic:140 R:office:800 L:yard:300 L:yard:1600
        R:shop:60 F:clinic:100 L:yard:500 L:yard:300
    """,
    OLD_TOWN: """
        H:house:900 H:house:240 F:office:40 L:yard:300
        H:house:900 H:house:120 F:shop:55 L:yard:500
        H:house:240 F:kitchen:70 R:office:40 L:yard:300
        F:office:60 F:shop:90 R:shop:55 L:yard:500
        F:kitchen:220 R:kitchen:70 R:house:120 L:yard:300
        F:office:110 R:shop:60 R:house:240 L:yard:500
        F:kitchen:180 R:kitchen:180 R:office:70 L:yard:300
        F:clinic:100 R:shop:90 L:yard:500 L:yard:300
        F:office:80 P:office:120:Library Q:yard:300:Park L:yard:500
        R:office:50 Q:yard:40:Bus_stop L:yard:300 L:yard:500
    """,
    RIVERSIDE: """
        H:house:900 H:house:240 F:kitchen:220 L:yard:300
        H:house:120 F:shop:120 R:house:240 L:yard:700
        F:hotel:2200 F:gym:900 R:hotel:1200 L:yard:1700
        F:kitchen:70 Q:yard:700:Park R:shop:220 L:yard:300
        R:gym:1100 R:kitchen:180 L:yard:700 L:yard:300
    """,
    HARBOUR: """
        F:warehouse:140 F:industrial:420 R:industrial:420 L:yard:2500
        F:warehouse:180 F:industrial:350 R:warehouse:180 L:yard:400
        F:warehouse:1500 F:industrial:160 R:industrial:160 L:yard:600
        F:industrial:150 F:warehouse:220 R:warehouse:400 L:yard:800
        F:industrial:700 F:warehouse:400 R:industrial:350 L:yard:1300
        F:industrial:4000 F:warehouse:600 R:industrial:4000 L:yard:700
        F:warehouse:3200 F:industrial:450 R:warehouse:3200 L:yard:3000
        F:office:80 F:warehouse:1800 R:warehouse:1800 L:yard:6000
        P:office:200:Fire_station Q:yard:40:Bus_stop R:industrial:450 L:yard:2500
        R:kitchen:70 L:yard:400 L:yard:600 L:yard:1300
    """,
    SUBURBS: """
        H:house:120 H:house:240 P:office:800:School L:yard:300
        H:house:360 H:house:900 P:office:300:Nursery L:yard:700
        H:house:120 H:house:240 P:office:600:Care_home L:yard:1300
        H:house:900 F:shop:60 R:house:120 L:yard:300
        H:house:120 F:shop:1200 R:house:240 L:yard:700
        F:clinic:100 R:house:360 R:shop:1200 L:yard:1700
        F:gym:900 R:house:900 R:shop:90 L:yard:300
        F:office:40 R:office:40 R:shop:60 L:yard:700
        R:clinic:140 Q:yard:700:Park L:yard:1300 L:yard:1700
        R:gym:1100 Q:yard:40:Bus_stop L:yard:1200 L:yard:300
    """,
    COUNTRYSIDE: """
        H:house:200 F:farm:2000 R:farm:2500 L:slope:400000
        H:house:360 F:farm:2000 R:farm:2000 L:slope:400000
        F:farm:2500 R:house:360 R:house:200 L:yard:2500
        F:farm:3500 F:warehouse:300 F:industrial:420 L:yard:600
        P:office:300:School R:hotel:1200 L:yard:1300 L:yard:6000
    """,
}

GEOGRAPHY = {
    "NO": ("sea", 70, 40), "SE": ("sea", 20, 65), "FI": ("sea", 10, 70), "DK": ("sea", 5, 12), "PL": ("river", 10, 30), "LT": ("river", 15, 33),
    "DE": ("river", 30, 32), "UK": ("river", 30, 13), "IE": ("sea", 25, 11), "FR": ("river", 30, 31), "ES": ("sea", 45, 37), "IT": ("sea", 55, 32),
    "CH": ("lake", 80, 31), "NL": ("river", 0, 11), "US": ("river", 30, 34), "CA": ("river", 25, 38), "MX": ("river", 55, 33), "BR": ("river", 30, 59),
    "AU": ("sea", 20, 17), "JP": ("sea", 70, 68), "KR": ("river", 65, 63), "AE": ("sea", 10, 1), "SG": ("sea", 5, 16),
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
        out.append({"trade": t["id"], "name": t["n"], "use": use, "m2": int(m2), "minSize": t.get("minSize", 1), "maxSize": t.get("maxSize", 1),
                    "category": TRADE_CATEGORY.get(t["id"], "office")})
    return out


ROLES = {"H": "home", "P": "public", "Q": "public", "F": "firm", "R": "ready", "L": "plot"}


def entry(token):
    parts = token.split(":")
    role, use, m2 = ROLES[parts[0]], parts[1], int(parts[2])
    civic = parts[3].replace("_", " ") if len(parts) > 3 else None
    land = use in ("yard", "slope") and parts[0] in ("L", "Q")
    if parts[0] == "H" or use == "house":
        kind, uses, use = "house", [], "house"
    elif use == "farm":
        kind, uses, use = "farm", ["yard"], "yard"
    elif parts[0] == "P":
        kind, uses = "office", []
    elif parts[0] == "Q":
        kind, uses = "emptyPlot", []
    else:
        kind, uses = KIND_BY_USE[use], [use] + EXTRA_USES.get(use, [])
    made = {"kind": kind, "use": use, "m2": m2, "uses": uses, "land": land, "role": role}
    if civic:
        made["civic"] = civic
    return made


def mixes():
    mix = []
    for area in range(len(AREAS)):
        rows = [line.split() for line in MIX[area].strip().splitlines()]
        assert all(len(r) == 4 for r in rows), area
        listed = [entry(t) for r in rows for t in r]
        count = lambda *roles: sum(1 for e in listed if e["role"] in roles) * 100
        assert count("home", "public", "firm") == 45 * len(listed), (area, "used", count("home", "public", "firm") // 100, len(listed))
        assert count("ready") == 25 * len(listed), (area, "ready", count("ready") // 100, len(listed))
        assert count("plot") == 30 * len(listed), (area, "plot", count("plot") // 100, len(listed))
        mix.append(listed)
    return mix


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
            out[code].append({"id": style, "name": name} | ({"floorsMax": cap} if cap else {}) | ({"modern": True} if style in MODERN_STYLES | TOWER_STYLES else {}))
    return out


def build():
    needs = trade_needs()
    mix = mixes()
    areas = [dict(a, **area_land(i), step=1, mix=mix[i]) for i, a in enumerate(AREAS)]
    return {"rules": RULES, "percentTiers": PERCENT_TIERS, "cityTierLimits": CITY_TIER_LIMITS, "cityTierCycles": CITY_TIER_CYCLES,
            "rates": rates(), "areas": areas, "needs": needs, "streets": streets(),
            "styles": styles(),
            "roads": roads(),
            "zones": ZONES, "categories": LABELS, "buildingCategories": BUILDING_CATEGORY, "noisy": NOISY, "extraRules": EXTRA_RULES,
            "inland": {code: ids.split() for code, ids in INLAND.items()},
            "geography": {code: {"shore": shore, "hills": hills, "forest": forest} for code, (shore, hills, forest) in GEOGRAPHY.items()}}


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
    out.append(block("city_mix", "area, idx, kind, use, m2, uses, land, min_land_m2, role, civic",
                     [[str(i), str(j), q(e["kind"]), q(e["use"]), str(e["m2"]), text_array(e["uses"]), "true" if e["land"] else "false", str(e.get("minLandM2", 0)),
                       q(e["role"]), q(e["civic"]) if "civic" in e else "null"]
                      for i, a in enumerate(data["areas"]) for j, e in enumerate(a["mix"])], "area, idx"))
    out.append(block("city_trades", "trade, use, name, m2, category, min_size, max_size",
                     [[q(n["trade"]), q(n["use"]), q(n["name"]), str(n["m2"]), q(n["category"]), str(n["minSize"]), str(n["maxSize"])] for n in data["needs"]], "trade"))
    out.append(block("city_streets", "country_code, idx, template",
                     [[q(code), str(j), q(t)] for code, names in data["streets"].items() for j, t in enumerate(names)], "country_code, idx"))
    out.append(block("city_styles", "country_code, style_id, name, floors_max, modern",
                     [[q(code), q(s["id"]), q(s["name"]), str(s.get("floorsMax", "null")), "true" if s.get("modern") else "false"] for code, listed in data["styles"].items() for s in listed], "country_code, style_id"))
    out.append(block("city_cities", "country_code, city_id, population, rent_mille, name",
                     [[q(c), q(i), str(p), str(r), q(n)] for c, i, p, r, n in cities()], "country_code, city_id"))
    out.append(block("city_floor_caps", "country_code, area, floors", floor_caps(data["roads"]), "country_code, area"))
    out.append(block("city_zones", "area, name, inland_name, max_side, max_floors, flats_from, near",
                     [[str(i), q(z["name"]), q(z["inland"]), str(z["maxSide"]), str(z["maxFloors"]), str(z["flatsFrom"]), array(z["near"])]
                      for i, z in enumerate(data["zones"])], "area"))
    out.append(block("city_categories", "category, label, noisy",
                     [[q(k), q(v), "true" if k in data["noisy"] else "false"] for k, v in data["categories"].items()], "category"))
    out.append(block("city_zone_rules", "area, category, max_m2",
                     [[str(i), q(k), str(v)] for i, z in enumerate(data["zones"]) for k, v in z["rules"].items()], "area, category"))
    out.append(block("city_building_categories", "kind, category", [[q(k), q(v)] for k, v in data["buildingCategories"].items()], "kind"))
    out.append(block("city_extra_rules", "idx, id, rule, area, categories, max_floors",
                     [[str(i), q(e["id"]), q(e["text"]), str(e["area"]), text_array(e["categories"]), str(e["maxFloors"])] for i, e in enumerate(data["extraRules"])], "idx"))
    out.append(block("city_inland", "country_code, city_id", [[q(c), q(i)] for c, ids in data["inland"].items() for i in ids], "country_code, city_id"))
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
