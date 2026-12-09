import argparse
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SOURCES = ROOT / "native" / "Engine" / "Sources"
REFERENCE_PRICE_INDEX = 137.0
REFERENCE_COST_INDEX = 110.0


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
    parser.add_argument("--out", default=str(ROOT / "supabase" / "migrations" / "0104_player_market_base_prices.sql"))
    arguments = parser.parse_args()
    Path(arguments.out).write_text(render())
