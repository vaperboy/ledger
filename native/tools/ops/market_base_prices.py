import argparse
import json
import math
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
SOURCES = ROOT / "native" / "Engine" / "Sources"
REFERENCE_PRICE_INDEX = 137.0
REFERENCE_COST_INDEX = 110.0
TOWN_SPENDING_PER_MILLION = 40000.0
PRICE_CLASSES = {"raw": "raw", "intermediate": "processed", "finished": "finished"}
RESCALE_MIGRATION = ROOT / "supabase" / "migrations" / "0195_goods_prices_match_the_game.sql"
ITEMS_MIGRATION = ROOT / "supabase" / "migrations" / "0205_market_item_prices.sql"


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


def divided_goods():
    source = (SOURCES / "SaveSystem" / "StockLotMigration.swift").read_text()
    named = {name: set(re.findall(r'"(\w+)"', re.search(name + r"[^=]*= \[(.*?)\]", source, re.S).group(1))) for name in ("rescaledGoods", "constructionGoods")}
    return named["rescaledGoods"] - named["constructionGoods"]


def render_goods_rescale():
    from computer_player_data import recipe_rows

    production = load("Production/Resources/production.json")
    prices = ",\n".join(f"  ('{g['id']}', {number(g['basePrice'])})" for g in priced_goods())
    divided = ", ".join(f"'{good}'" for good in sorted(divided_goods()))
    recipes, inputs = recipe_rows(production)
    people = ",\n".join(f"  ('{c['code']}', {number(c['population'])})" for c in load("Countries/Resources/countries.json"))
    recipes = ",\n".join(recipes)
    inputs = ",\n".join(inputs)
    return f"""create temp table goods_rescale as
select n.good, n.price::numeric as price, n.price::numeric / b.price as ratio
from (values
{prices}
) as n (good, price)
join public.player_market_base_prices b on b.country_code = 'NO' and b.subject = 'good:' || n.good;

update public.player_market_listings l set status = 'withdrawn'
  from goods_rescale r where l.status = 'live' and l.kind = 'goods' and l.good = r.good and r.ratio <> 1;

update public.player_holdings h set quantity = greatest(1, round(h.quantity / r.ratio)::int)
  from goods_rescale r where h.kind = 'stockLot' and h.good = r.good and r.ratio <> 1 and h.good in ({divided});

update private.goods_price_days d set price = d.price * r.ratio
  from goods_rescale r where d.good = r.good and r.ratio <> 1;
update public.player_market_base_prices b set price = round(r.price * c.cost_index, 2)
  from goods_rescale r, private.computer_player_countries c
 where b.subject = 'good:' || r.good and b.country_code = c.country_code;

update private.goods_prices s set price = s.price * (b.price * private.pm_num('goods.inflation')) / s.base, base = b.price * private.pm_num('goods.inflation')
  from public.player_market_base_prices b
 where b.country_code = s.country_code and b.subject = 'good:' || s.good and s.price is not null and s.base is not null;

update private.goods_prices s set baseline = greatest(1, trunc({number(TOWN_SPENDING_PER_MILLION)} * c.population / r.price)), demand = null, supply = null
  from goods_rescale r, (values
{people}
) as c (code, population)
 where s.good = r.good and s.country_code = c.code;

update private.computer_player_demand d set weekly_demand = s.baseline
  from private.goods_prices s where s.country_code = d.country_code and s.good = d.good;

delete from private.market_reports;

delete from private.computer_player_recipe_inputs;
insert into private.computer_player_recipes (output, output_quantity, overhead_base) values
{recipes}
on conflict (output) do update set output_quantity = excluded.output_quantity, overhead_base = excluded.overhead_base;
insert into private.computer_player_recipe_inputs (output, input, quantity) values
{inputs};

drop table goods_rescale;
"""


def luxury_items():
    catalogue = load("Businesses/Resources/luxury.json")
    return [(f"lux:{item['id']}", item["price"]) for category in catalogue["categories"] for item in category["items"]]


def machine_items():
    catalogue = load("Production/Resources/production.json")
    return [(f"model:mach.{machine['kind']}", machine["purchasePrice"]) for machine in catalogue["machines"]]


def render_items():
    rows = ",\n".join(f"  ('{key}', {number(price)})" for key, price in luxury_items())
    machines = ",\n".join(f"  ('{key}', {number(price)})" for key, price in machine_items())
    countries = ",\n".join(f"  ('{c['code']}', {number(cost_index(c))})" for c in load("Countries/Resources/countries.json"))
    return f"""insert into private.market_classes (class, low, high, sensitivity, daily_limit) values
  ('durable', 0.7, 1.5, 0.4, 0.015),
  ('collectible', 0.5, 3, 0.5, 0.03)
on conflict (class) do nothing;

insert into public.player_market_base_prices (country_code, subject, price)
select c.code, v.subject, v.price from (values
{rows}
) as v (subject, price)
cross join public.player_market_countries c
on conflict (country_code, subject) do update set price = excluded.price;

insert into public.player_market_base_prices (country_code, subject, price)
select c.code, m.subject, round(m.price * c.cost_index, 2) from (values
{machines}
) as m (subject, price)
cross join (values
{countries}
) as c (code, cost_index)
on conflict (country_code, subject) do update set price = excluded.price;

insert into private.market_goods (good, class)
select distinct subject, case when subject like 'lux:%' then 'collectible' else 'durable' end
  from public.player_market_base_prices
 where (subject like 'lux:%' or subject like 'model:%') and subject ~ '^[A-Za-z0-9_.:-]{{1,64}}$'
on conflict (good) do nothing;

insert into private.goods_prices (country_code, good, baseline)
select b.country_code, b.subject, 20
  from public.player_market_base_prices b
  join private.market_goods g on g.good = b.subject
 where b.subject like 'lux:%' or b.subject like 'model:%'
on conflict (country_code, good) do nothing;
"""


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
    parser.add_argument("--out", default=str(RESCALE_MIGRATION))
    Path(parser.parse_args().out).write_text(render_goods_rescale())
    ITEMS_MIGRATION.write_text(render_items())
