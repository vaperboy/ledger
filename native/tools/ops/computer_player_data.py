import argparse
import json
import random
from pathlib import Path

from market_base_prices import ROOT, SOURCES, cost_index, load, number, weekly_demand

WORKER_WAGE_PER_HOUR = 22.5
MACHINES = 4
VEHICLES = 2
BUILDINGS = 3
SLOTS = 2


def quote(text):
    return "'" + str(text).replace("'", "''") + "'"


def cp_key(code, slot):
    return f"cp-{code}-{slot + 1}"


def rows(lines):
    return ",\n".join(lines)


def demand_rows(countries, goods):
    out = []
    for country in countries:
        for good in goods:
            out.append(f"  ({quote(country['code'])}, {quote(good['id'])}, {weekly_demand(country, good)})")
    return out


def recipe_rows(production):
    recipes, inputs = [], []
    listed = set()
    for recipe in production["recipes"]:
        output = recipe["outputs"][0]
        if output["good"] in listed:
            continue
        listed.add(output["good"])
        recipes.append(f"  ({quote(output['good'])}, {max(1, int(output['quantity']))}, {number(recipe['workers'] * recipe['hoursPerBatch'] * WORKER_WAGE_PER_HOUR)})")
        for item in recipe["inputs"]:
            inputs.append(f"  ({quote(output['good'])}, {quote(item['good'])}, {max(1, int(item['quantity']))})")
    return recipes, inputs


def seed_rows(countries, equipment_models, vehicle_models, premises):
    players, assets = [], []
    for country in countries:
        for slot in range(SLOTS):
            key = cp_key(country["code"], slot)
            random_source = random.Random(f"ledger-cp:{key}")
            names = country["names"]
            first = names["first"][random_source.randrange(len(names["first"]))]
            last = names["last"][random_source.randrange(len(names["last"]))]
            boldness = round(random_source.uniform(0, 0.5) if slot == 0 else random_source.uniform(0.5, 1), 3)
            players.append(f"  ({quote(key)}, {quote(country['code'])}, {slot}, {quote(first)}, {quote(last)}, {boldness})")
            item = 1
            for _ in range(MACHINES):
                model = equipment_models[random_source.randrange(len(equipment_models))]
                assets.append(f"  ({quote(key)}, 'equipment', {item}, {quote(model)}, {random_source.randrange(6)}, '', '', 0)")
                item += 1
            for _ in range(VEHICLES):
                model = vehicle_models[random_source.randrange(len(vehicle_models))]
                assets.append(f"  ({quote(key)}, 'vehicle', {item}, {quote(model)}, {random_source.randrange(6)}, '', '', 0)")
                item += 1
            for number_of_building in range(BUILDINGS):
                kind = premises[random_source.randrange(len(premises))]
                square_metres = max(15, round(20 + random_source.random() * 100))
                city = country["cities"][random_source.randrange(len(country["cities"]))]
                title = f"{kind[1]} {number_of_building + 1}, {city['name']}"
                value = round(square_metres * kind[2] * cost_index(country), 2)
                assets.append(f"  ({quote(key)}, 'building', {item}, {quote(kind[0])}, 0, {quote(title)}, {quote(city['id'])}, {number(value)})")
                item += 1
    return players, assets


def render():
    countries = load("Countries/Resources/countries.json")
    production = load("Production/Resources/production.json")
    trades = load("Businesses/Resources/trades.json")["trades"]
    tables = load("Businesses/Resources/tables.json")
    equipment_models = [f"eq.{trade_id}.{item['id']}" for trade_id in sorted(trades) for item in trades[trade_id]["eq"] if item["cost"] > 0]
    vehicle_models = [f"veh.{model_id}" for model_id in sorted(tables["VEH"])]
    premises = [(kind, value[0], value[2]) for kind, value in sorted(tables["PREM"].items()) if value[1] > 0 and value[2] > 0]
    recipes, inputs = recipe_rows(production)
    players, assets = seed_rows(countries, equipment_models, vehicle_models, premises)
    country_rows = [f"  ({quote(c['code'])}, {number(cost_index(c))})" for c in countries]
    return f"""create table private.computer_player_countries (
  country_code text primary key references public.player_market_countries (code),
  cost_index numeric(6, 3) not null check (cost_index > 0)
);
create table private.computer_player_demand (
  country_code text not null references public.player_market_countries (code),
  good text not null check (good ~ '^[A-Za-z0-9_.:-]{{1,64}}$'),
  weekly_demand int not null check (weekly_demand >= 1),
  primary key (country_code, good)
);
create table private.computer_player_recipes (
  output text primary key check (output ~ '^[A-Za-z0-9_.:-]{{1,64}}$'),
  output_quantity int not null check (output_quantity >= 1),
  overhead_base numeric(14, 2) not null check (overhead_base >= 0)
);
create table private.computer_player_recipe_inputs (
  output text not null references private.computer_player_recipes (output),
  input text not null,
  quantity int not null check (quantity >= 1),
  primary key (output, input)
);
create table private.computer_player_seed (
  cp_key text primary key check (cp_key ~ '^cp-[A-Z]{{2}}-[12]$'),
  country_code text not null references public.player_market_countries (code),
  slot int not null check (slot in (0, 1)),
  first_name text not null,
  last_name text not null,
  boldness numeric(4, 3) not null check (boldness between 0 and 1),
  unique (country_code, slot)
);
create table private.computer_player_seed_assets (
  cp_key text not null references private.computer_player_seed (cp_key),
  kind text not null check (kind in ('equipment', 'vehicle', 'building')),
  item_id int not null,
  model text not null,
  age_years int not null check (age_years between 0 and 30),
  title text not null,
  city text not null,
  value_base numeric(18, 2) not null,
  primary key (cp_key, kind, item_id)
);
revoke all on private.computer_player_countries, private.computer_player_demand, private.computer_player_recipes, private.computer_player_recipe_inputs,
  private.computer_player_seed, private.computer_player_seed_assets from public, anon, authenticated;

insert into private.computer_player_countries (country_code, cost_index) values
{rows(country_rows)};

insert into private.computer_player_demand (country_code, good, weekly_demand) values
{rows(demand_rows(countries, production["goods"]))};

insert into private.computer_player_recipes (output, output_quantity, overhead_base) values
{rows(recipes)};

insert into private.computer_player_recipe_inputs (output, input, quantity) values
{rows(inputs)};

insert into private.computer_player_seed (cp_key, country_code, slot, first_name, last_name, boldness) values
{rows(players)};

insert into private.computer_player_seed_assets (cp_key, kind, item_id, model, age_years, title, city, value_base) values
{rows(assets)};
"""


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default=str(ROOT / "supabase" / "migrations" / "0111_computer_player_data.sql"))
    arguments = parser.parse_args()
    Path(arguments.out).write_text(render())
