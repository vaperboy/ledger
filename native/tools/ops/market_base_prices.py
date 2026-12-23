import argparse
import json
import math
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SOURCES = ROOT / "native" / "Engine" / "Sources"
REFERENCE_PRICE_INDEX = 137.0
REFERENCE_COST_INDEX = 110.0
TOWN_SPENDING_PER_MILLION = 2000.0
PRICE_CLASSES = {"raw": "raw", "intermediate": "processed", "finished": "finished"}
GOODS_MIGRATION = ROOT / "supabase" / "migrations" / "0178_goods_market.sql"


def load(relative):
    return json.loads((SOURCES / relative).read_text())


def round_half_up(value, digits):
    factor = 10 ** digits
    return math.floor(value * factor + 0.5) / factor


def cost_index(country):
    economy_index = country.get("economyIndex")
    if economy_index:
        price_level = round_half_up(economy_index["costIndex"] / REFERENCE_COST_INDEX, 2)
    else:
        price_level = round_half_up(country["economy"]["priceIndex"] / REFERENCE_PRICE_INDEX, 2)
    return 0.5 + 0.5 * price_level


def number(value):
    text = f"{value:.4f}".rstrip("0").rstrip(".")
    return text or "0"


def weekly_demand(country, good):
    return max(1, int(TOWN_SPENDING_PER_MILLION * country["population"] / good["basePrice"]))


def priced_goods():
    return [good for good in load("Production/Resources/production.json")["goods"] if good["kind"] in PRICE_CLASSES]


def render_goods():
    countries = load("Countries/Resources/countries.json")
    goods = priced_goods()
    classes = ",\n".join(f"  ('{g['id']}', '{PRICE_CLASSES[g['kind']]}')" for g in goods)
    prices = ",\n".join(f"  ('{g['id']}', {number(g['basePrice'])})" for g in goods)
    indices = ",\n".join(f"  ('{c['code']}', {number(cost_index(c))})" for c in countries)
    volumes = ",\n".join(f"  ('{c['code']}', '{g['id']}', {weekly_demand(c, g)})" for c in countries for g in goods)
    return (
        "insert into private.market_goods (good, class) values\n" + classes + "\n"
        "on conflict (good) do update set class = excluded.class;\n"
        "\n"
        "insert into public.player_market_base_prices (country_code, subject, price)\n"
        "select c.code, 'good:' || g.good, round(g.price * c.cost_index, 2)\n"
        "from (values\n" + prices + "\n) as g (good, price)\n"
        "cross join (values\n" + indices + "\n) as c (code, cost_index)\n"
        "on conflict (country_code, subject) do update set price = excluded.price;\n"
        "\n"
        "insert into private.goods_prices (country_code, good, baseline) values\n" + volumes + "\n"
        "on conflict (country_code, good) do update set baseline = excluded.baseline;\n"
    )


def write_goods(path):
    pattern = re.compile(r"insert into private\.market_goods .*?do update set baseline = excluded\.baseline;\n", re.S)
    text, count = pattern.subn(lambda _: render_goods(), path.read_text())
    if count != 1:
        raise SystemExit(f"goods block not found in {path}")
    path.write_text(text)


def subjects():
    rows = []
    for good in load("Production/Resources/production.json")["goods"]:
        rows.append((f"good:{good['id']}", good["basePrice"], "flat"))
    trades = load("Businesses/Resources/trades.json")["trades"]
    for trade_id in sorted(trades):
        for equipment in trades[trade_id]["eq"]:
            rows.append((f"model:eq.{trade_id}.{equipment['id']}", equipment["cost"], "cost"))
    for model_id, model in sorted(load("Businesses/Resources/tables.json")["VEH"].items()):
        rows.append((f"model:veh.{model_id}", model[1], "flat"))
    return rows


def render():
    countries = load("Countries/Resources/countries.json")
    country_lines = ",\n".join(f"  ('{c['code']}', {number(cost_index(c))})" for c in countries)
    subject_lines = ",\n".join(f"  ('{s}', {number(p)}, '{k}')" for s, p, k in subjects())
    return (
        "insert into public.player_market_base_prices (country_code, subject, price)\n"
        "select c.code, b.subject, round(b.price * case b.scaling when 'cost' then c.cost_index else 1 end, 2)\n"
        "from (values\n" + subject_lines + "\n) as b (subject, price, scaling)\n"
        "cross join (values\n" + country_lines + "\n) as c (code, cost_index)\n"
        "on conflict (country_code, subject) do update set price = excluded.price;\n"
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(GOODS_MIGRATION))
    write_goods(Path(parser.parse_args().out))
