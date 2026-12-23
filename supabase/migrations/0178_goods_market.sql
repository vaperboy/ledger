create table private.market_classes (
  class text primary key,
  low numeric not null check (low > 0 and low <= 1),
  high numeric not null check (high >= 1),
  sensitivity numeric not null check (sensitivity > 0),
  daily_limit numeric not null check (daily_limit > 0 and daily_limit < 1)
);
insert into private.market_classes (class, low, high, sensitivity, daily_limit) values
  ('raw', 0.5, 2.5, 0.6, 0.04),
  ('processed', 0.6, 2.0, 0.5, 0.03),
  ('finished', 0.75, 1.4, 0.35, 0.02);

create table private.market_goods (
  good text primary key check (good ~ '^[A-Za-z0-9_.:-]{1,64}$'),
  class text not null references private.market_classes (class)
);

create table private.goods_prices (
  country_code text not null references public.player_market_countries (code),
  good text not null references private.market_goods (good),
  price numeric(24, 8) check (price > 0),
  base numeric(24, 8) check (base > 0),
  demand numeric(20, 4) check (demand >= 0),
  supply numeric(20, 4) check (supply >= 0),
  import_share numeric(7, 6) not null default 0 check (import_share between 0 and 1),
  baseline numeric(20, 4) not null check (baseline >= 0),
  updated_at timestamptz not null default now(),
  primary key (country_code, good)
);

create index market_goods_class on private.market_goods (class);
create index goods_prices_good on private.goods_prices (good);

create table private.goods_price_days (
  country_code text not null,
  good text not null,
  day date not null,
  price numeric(24, 8) not null,
  primary key (country_code, good, day),
  foreign key (country_code, good) references private.goods_prices (country_code, good) on delete cascade
);
create index goods_price_days_day on private.goods_price_days (day);

create table private.market_reports (
  user_id uuid primary key references public.profiles (id) on delete cascade,
  country_code text not null references public.player_market_countries (code),
  game_week int not null check (game_week >= 0),
  reported_at timestamptz not null default now()
);

create table private.market_report_lines (
  user_id uuid not null references private.market_reports (user_id) on delete cascade,
  good text not null references private.market_goods (good),
  bought numeric(20, 4) not null default 0 check (bought between 0 and 1000000000),
  wanted numeric(20, 4) not null default 0 check (wanted between 0 and 1000000000),
  produced numeric(20, 4) not null default 0 check (produced between 0 and 1000000000),
  imported numeric(20, 4) not null default 0 check (imported between 0 and 1000000000),
  primary key (user_id, good)
);

create index market_reports_country on private.market_reports (country_code);
create index market_report_lines_good on private.market_report_lines (good);
create index player_market_trades_goods_recent on public.player_market_trades (created_at) where kind = 'goods';
create index player_market_listings_goods_recent on public.player_market_listings (created_at) where kind = 'goods';

alter table private.market_classes enable row level security;
alter table private.market_goods enable row level security;
alter table private.goods_prices enable row level security;
alter table private.goods_price_days enable row level security;
alter table private.market_reports enable row level security;
alter table private.market_report_lines enable row level security;
revoke all on private.market_classes, private.market_goods, private.goods_prices, private.goods_price_days, private.market_reports, private.market_report_lines
  from public, anon, authenticated;

insert into public.player_market_rules (key, value, minimum, maximum) values
  ('goods.inflation', 1, 0.1, 100),
  ('goods.baseline_scale', 1, 0, 100),
  ('goods.player_share', 0.1, 0.001, 1),
  ('goods.half_life_days', 2, 0.04, 30),
  ('goods.window_days', 7, 1, 30),
  ('goods.import_low', 1.25, 1, 3),
  ('goods.import_high', 1.5, 1, 3),
  ('goods.import_floor', 0.4, 0.001, 10)
on conflict (key) do nothing;

insert into private.market_goods (good, class) values
  ('grain', 'raw'),
  ('grapes', 'raw'),
  ('milk', 'raw'),
  ('cotton', 'raw'),
  ('logs', 'raw'),
  ('olives', 'raw'),
  ('cocoa', 'raw'),
  ('sand', 'raw'),
  ('clay', 'raw'),
  ('limestone', 'raw'),
  ('ironOre', 'raw'),
  ('copper', 'raw'),
  ('flour', 'processed'),
  ('malt', 'processed'),
  ('fabric', 'processed'),
  ('oliveOil', 'finished'),
  ('bread', 'finished'),
  ('beer', 'finished'),
  ('wine', 'finished'),
  ('cheese', 'finished'),
  ('chocolate', 'finished'),
  ('clothes', 'finished'),
  ('furniture', 'finished'),
  ('windows', 'finished'),
  ('cement', 'processed'),
  ('steel', 'processed'),
  ('glass', 'processed'),
  ('timber', 'processed'),
  ('bricks', 'processed'),
  ('wiring', 'processed'),
  ('pipes', 'processed'),
  ('livestock', 'raw'),
  ('meat', 'finished'),
  ('salmon', 'finished'),
  ('soap', 'finished'),
  ('medsupplies', 'finished'),
  ('paper', 'finished'),
  ('fuel', 'finished'),
  ('car', 'finished'),
  ('van', 'finished'),
  ('truck', 'finished')
on conflict (good) do update set class = excluded.class;

insert into public.player_market_base_prices (country_code, subject, price)
select c.code, 'good:' || g.good, round(g.price * c.cost_index, 2)
from (values
  ('grain', 0.3),
  ('grapes', 1.2),
  ('milk', 0.6),
  ('cotton', 1.5),
  ('logs', 40),
  ('olives', 1),
  ('cocoa', 3),
  ('sand', 12),
  ('clay', 15),
  ('limestone', 18),
  ('ironOre', 60),
  ('copper', 8),
  ('flour', 0.55),
  ('malt', 0.65),
  ('fabric', 0.6),
  ('oliveOil', 7),
  ('bread', 0.85),
  ('beer', 0.6),
  ('wine', 3),
  ('cheese', 9),
  ('chocolate', 4.2),
  ('clothes', 4),
  ('furniture', 45),
  ('windows', 20),
  ('cement', 280),
  ('steel', 2300),
  ('glass', 780),
  ('timber', 950),
  ('bricks', 190),
  ('wiring', 480),
  ('pipes', 360),
  ('livestock', 2.5),
  ('meat', 6.5),
  ('salmon', 84),
  ('soap', 5),
  ('medsupplies', 2.5),
  ('paper', 1.8),
  ('fuel', 18),
  ('car', 350000),
  ('van', 450000),
  ('truck', 1400000)
) as g (good, price)
cross join (values
  ('NO', 1),
  ('SE', 0.93),
  ('PL', 0.775),
  ('LT', 0.795),
  ('DE', 0.93),
  ('UK', 0.93),
  ('FR', 0.93),
  ('ES', 0.865),
  ('NL', 0.975),
  ('US', 0.955),
  ('CA', 1.025),
  ('AU', 1.07),
  ('JP', 0.885),
  ('KR', 0.885),
  ('BR', 0.75),
  ('CH', 1.135),
  ('MX', 0.735),
  ('AE', 0.885),
  ('IT', 0.865),
  ('DK', 1.01),
  ('FI', 0.955),
  ('IE', 1),
  ('SG', 0.975)
) as c (code, cost_index)
on conflict (country_code, subject) do update set price = excluded.price;

insert into private.goods_prices (country_code, good, baseline) values
  ('NO', 'grain', 36666),
  ('NO', 'grapes', 9166),
  ('NO', 'milk', 18333),
  ('NO', 'cotton', 7333),
  ('NO', 'logs', 275),
  ('NO', 'olives', 11000),
  ('NO', 'cocoa', 3666),
  ('NO', 'sand', 916),
  ('NO', 'clay', 733),
  ('NO', 'limestone', 611),
  ('NO', 'ironOre', 183),
  ('NO', 'copper', 1375),
  ('NO', 'flour', 20000),
  ('NO', 'malt', 16923),
  ('NO', 'fabric', 18333),
  ('NO', 'oliveOil', 1571),
  ('NO', 'bread', 12941),
  ('NO', 'beer', 18333),
  ('NO', 'wine', 3666),
  ('NO', 'cheese', 1222),
  ('NO', 'chocolate', 2619),
  ('NO', 'clothes', 2750),
  ('NO', 'furniture', 244),
  ('NO', 'windows', 550),
  ('NO', 'cement', 39),
  ('NO', 'steel', 4),
  ('NO', 'glass', 14),
  ('NO', 'timber', 11),
  ('NO', 'bricks', 57),
  ('NO', 'wiring', 22),
  ('NO', 'pipes', 30),
  ('NO', 'livestock', 4400),
  ('NO', 'meat', 1692),
  ('NO', 'salmon', 130),
  ('NO', 'soap', 2200),
  ('NO', 'medsupplies', 4400),
  ('NO', 'paper', 6111),
  ('NO', 'fuel', 611),
  ('NO', 'car', 1),
  ('NO', 'van', 1),
  ('NO', 'truck', 1),
  ('SE', 'grain', 70000),
  ('SE', 'grapes', 17500),
  ('SE', 'milk', 35000),
  ('SE', 'cotton', 14000),
  ('SE', 'logs', 525),
  ('SE', 'olives', 21000),
  ('SE', 'cocoa', 7000),
  ('SE', 'sand', 1750),
  ('SE', 'clay', 1400),
  ('SE', 'limestone', 1166),
  ('SE', 'ironOre', 350),
  ('SE', 'copper', 2625),
  ('SE', 'flour', 38181),
  ('SE', 'malt', 32307),
  ('SE', 'fabric', 35000),
  ('SE', 'oliveOil', 3000),
  ('SE', 'bread', 24705),
  ('SE', 'beer', 35000),
  ('SE', 'wine', 7000),
  ('SE', 'cheese', 2333),
  ('SE', 'chocolate', 5000),
  ('SE', 'clothes', 5250),
  ('SE', 'furniture', 466),
  ('SE', 'windows', 1050),
  ('SE', 'cement', 75),
  ('SE', 'steel', 9),
  ('SE', 'glass', 26),
  ('SE', 'timber', 22),
  ('SE', 'bricks', 110),
  ('SE', 'wiring', 43),
  ('SE', 'pipes', 58),
  ('SE', 'livestock', 8400),
  ('SE', 'meat', 3230),
  ('SE', 'salmon', 250),
  ('SE', 'soap', 4200),
  ('SE', 'medsupplies', 8400),
  ('SE', 'paper', 11666),
  ('SE', 'fuel', 1166),
  ('SE', 'car', 1),
  ('SE', 'van', 1),
  ('SE', 'truck', 1),
  ('PL', 'grain', 250000),
  ('PL', 'grapes', 62500),
  ('PL', 'milk', 125000),
  ('PL', 'cotton', 50000),
  ('PL', 'logs', 1875),
  ('PL', 'olives', 75000),
  ('PL', 'cocoa', 25000),
  ('PL', 'sand', 6250),
  ('PL', 'clay', 5000),
  ('PL', 'limestone', 4166),
  ('PL', 'ironOre', 1250),
  ('PL', 'copper', 9375),
  ('PL', 'flour', 136363),
  ('PL', 'malt', 115384),
  ('PL', 'fabric', 125000),
  ('PL', 'oliveOil', 10714),
  ('PL', 'bread', 88235),
  ('PL', 'beer', 125000),
  ('PL', 'wine', 25000),
  ('PL', 'cheese', 8333),
  ('PL', 'chocolate', 17857),
  ('PL', 'clothes', 18750),
  ('PL', 'furniture', 1666),
  ('PL', 'windows', 3750),
  ('PL', 'cement', 267),
  ('PL', 'steel', 32),
  ('PL', 'glass', 96),
  ('PL', 'timber', 78),
  ('PL', 'bricks', 394),
  ('PL', 'wiring', 156),
  ('PL', 'pipes', 208),
  ('PL', 'livestock', 30000),
  ('PL', 'meat', 11538),
  ('PL', 'salmon', 892),
  ('PL', 'soap', 15000),
  ('PL', 'medsupplies', 30000),
  ('PL', 'paper', 41666),
  ('PL', 'fuel', 4166),
  ('PL', 'car', 1),
  ('PL', 'van', 1),
  ('PL', 'truck', 1),
  ('LT', 'grain', 18666),
  ('LT', 'grapes', 4666),
  ('LT', 'milk', 9333),
  ('LT', 'cotton', 3733),
  ('LT', 'logs', 140),
  ('LT', 'olives', 5600),
  ('LT', 'cocoa', 1866),
  ('LT', 'sand', 466),
  ('LT', 'clay', 373),
  ('LT', 'limestone', 311),
  ('LT', 'ironOre', 93),
  ('LT', 'copper', 700),
  ('LT', 'flour', 10181),
  ('LT', 'malt', 8615),
  ('LT', 'fabric', 9333),
  ('LT', 'oliveOil', 800),
  ('LT', 'bread', 6588),
  ('LT', 'beer', 9333),
  ('LT', 'wine', 1866),
  ('LT', 'cheese', 622),
  ('LT', 'chocolate', 1333),
  ('LT', 'clothes', 1400),
  ('LT', 'furniture', 124),
  ('LT', 'windows', 280),
  ('LT', 'cement', 20),
  ('LT', 'steel', 2),
  ('LT', 'glass', 7),
  ('LT', 'timber', 5),
  ('LT', 'bricks', 29),
  ('LT', 'wiring', 11),
  ('LT', 'pipes', 15),
  ('LT', 'livestock', 2240),
  ('LT', 'meat', 861),
  ('LT', 'salmon', 66),
  ('LT', 'soap', 1120),
  ('LT', 'medsupplies', 2240),
  ('LT', 'paper', 3111),
  ('LT', 'fuel', 311),
  ('LT', 'car', 1),
  ('LT', 'van', 1),
  ('LT', 'truck', 1),
  ('DE', 'grain', 560000),
  ('DE', 'grapes', 140000),
  ('DE', 'milk', 280000),
  ('DE', 'cotton', 112000),
  ('DE', 'logs', 4200),
  ('DE', 'olives', 168000),
  ('DE', 'cocoa', 56000),
  ('DE', 'sand', 14000),
  ('DE', 'clay', 11200),
  ('DE', 'limestone', 9333),
  ('DE', 'ironOre', 2800),
  ('DE', 'copper', 21000),
  ('DE', 'flour', 305454),
  ('DE', 'malt', 258461),
  ('DE', 'fabric', 280000),
  ('DE', 'oliveOil', 24000),
  ('DE', 'bread', 197647),
  ('DE', 'beer', 280000),
  ('DE', 'wine', 56000),
  ('DE', 'cheese', 18666),
  ('DE', 'chocolate', 40000),
  ('DE', 'clothes', 42000),
  ('DE', 'furniture', 3733),
  ('DE', 'windows', 8400),
  ('DE', 'cement', 600),
  ('DE', 'steel', 73),
  ('DE', 'glass', 215),
  ('DE', 'timber', 176),
  ('DE', 'bricks', 884),
  ('DE', 'wiring', 350),
  ('DE', 'pipes', 466),
  ('DE', 'livestock', 67200),
  ('DE', 'meat', 25846),
  ('DE', 'salmon', 2000),
  ('DE', 'soap', 33600),
  ('DE', 'medsupplies', 67200),
  ('DE', 'paper', 93333),
  ('DE', 'fuel', 9333),
  ('DE', 'car', 1),
  ('DE', 'van', 1),
  ('DE', 'truck', 1),
  ('UK', 'grain', 453333),
  ('UK', 'grapes', 113333),
  ('UK', 'milk', 226666),
  ('UK', 'cotton', 90666),
  ('UK', 'logs', 3400),
  ('UK', 'olives', 136000),
  ('UK', 'cocoa', 45333),
  ('UK', 'sand', 11333),
  ('UK', 'clay', 9066),
  ('UK', 'limestone', 7555),
  ('UK', 'ironOre', 2266),
  ('UK', 'copper', 17000),
  ('UK', 'flour', 247272),
  ('UK', 'malt', 209230),
  ('UK', 'fabric', 226666),
  ('UK', 'oliveOil', 19428),
  ('UK', 'bread', 160000),
  ('UK', 'beer', 226666),
  ('UK', 'wine', 45333),
  ('UK', 'cheese', 15111),
  ('UK', 'chocolate', 32380),
  ('UK', 'clothes', 34000),
  ('UK', 'furniture', 3022),
  ('UK', 'windows', 6800),
  ('UK', 'cement', 485),
  ('UK', 'steel', 59),
  ('UK', 'glass', 174),
  ('UK', 'timber', 143),
  ('UK', 'bricks', 715),
  ('UK', 'wiring', 283),
  ('UK', 'pipes', 377),
  ('UK', 'livestock', 54400),
  ('UK', 'meat', 20923),
  ('UK', 'salmon', 1619),
  ('UK', 'soap', 27200),
  ('UK', 'medsupplies', 54400),
  ('UK', 'paper', 75555),
  ('UK', 'fuel', 7555),
  ('UK', 'car', 1),
  ('UK', 'van', 1),
  ('UK', 'truck', 1),
  ('FR', 'grain', 453333),
  ('FR', 'grapes', 113333),
  ('FR', 'milk', 226666),
  ('FR', 'cotton', 90666),
  ('FR', 'logs', 3400),
  ('FR', 'olives', 136000),
  ('FR', 'cocoa', 45333),
  ('FR', 'sand', 11333),
  ('FR', 'clay', 9066),
  ('FR', 'limestone', 7555),
  ('FR', 'ironOre', 2266),
  ('FR', 'copper', 17000),
  ('FR', 'flour', 247272),
  ('FR', 'malt', 209230),
  ('FR', 'fabric', 226666),
  ('FR', 'oliveOil', 19428),
  ('FR', 'bread', 160000),
  ('FR', 'beer', 226666),
  ('FR', 'wine', 45333),
  ('FR', 'cheese', 15111),
  ('FR', 'chocolate', 32380),
  ('FR', 'clothes', 34000),
  ('FR', 'furniture', 3022),
  ('FR', 'windows', 6800),
  ('FR', 'cement', 485),
  ('FR', 'steel', 59),
  ('FR', 'glass', 174),
  ('FR', 'timber', 143),
  ('FR', 'bricks', 715),
  ('FR', 'wiring', 283),
  ('FR', 'pipes', 377),
  ('FR', 'livestock', 54400),
  ('FR', 'meat', 20923),
  ('FR', 'salmon', 1619),
  ('FR', 'soap', 27200),
  ('FR', 'medsupplies', 54400),
  ('FR', 'paper', 75555),
  ('FR', 'fuel', 7555),
  ('FR', 'car', 1),
  ('FR', 'van', 1),
  ('FR', 'truck', 1),
  ('ES', 'grain', 320000),
  ('ES', 'grapes', 80000),
  ('ES', 'milk', 160000),
  ('ES', 'cotton', 64000),
  ('ES', 'logs', 2400),
  ('ES', 'olives', 96000),
  ('ES', 'cocoa', 32000),
  ('ES', 'sand', 8000),
  ('ES', 'clay', 6400),
  ('ES', 'limestone', 5333),
  ('ES', 'ironOre', 1600),
  ('ES', 'copper', 12000),
  ('ES', 'flour', 174545),
  ('ES', 'malt', 147692),
  ('ES', 'fabric', 160000),
  ('ES', 'oliveOil', 13714),
  ('ES', 'bread', 112941),
  ('ES', 'beer', 160000),
  ('ES', 'wine', 32000),
  ('ES', 'cheese', 10666),
  ('ES', 'chocolate', 22857),
  ('ES', 'clothes', 24000),
  ('ES', 'furniture', 2133),
  ('ES', 'windows', 4800),
  ('ES', 'cement', 342),
  ('ES', 'steel', 41),
  ('ES', 'glass', 123),
  ('ES', 'timber', 101),
  ('ES', 'bricks', 505),
  ('ES', 'wiring', 200),
  ('ES', 'pipes', 266),
  ('ES', 'livestock', 38400),
  ('ES', 'meat', 14769),
  ('ES', 'salmon', 1142),
  ('ES', 'soap', 19200),
  ('ES', 'medsupplies', 38400),
  ('ES', 'paper', 53333),
  ('ES', 'fuel', 5333),
  ('ES', 'car', 1),
  ('ES', 'van', 1),
  ('ES', 'truck', 1),
  ('NL', 'grain', 119333),
  ('NL', 'grapes', 29833),
  ('NL', 'milk', 59666),
  ('NL', 'cotton', 23866),
  ('NL', 'logs', 895),
  ('NL', 'olives', 35800),
  ('NL', 'cocoa', 11933),
  ('NL', 'sand', 2983),
  ('NL', 'clay', 2386),
  ('NL', 'limestone', 1988),
  ('NL', 'ironOre', 596),
  ('NL', 'copper', 4475),
  ('NL', 'flour', 65090),
  ('NL', 'malt', 55076),
  ('NL', 'fabric', 59666),
  ('NL', 'oliveOil', 5114),
  ('NL', 'bread', 42117),
  ('NL', 'beer', 59666),
  ('NL', 'wine', 11933),
  ('NL', 'cheese', 3977),
  ('NL', 'chocolate', 8523),
  ('NL', 'clothes', 8950),
  ('NL', 'furniture', 795),
  ('NL', 'windows', 1790),
  ('NL', 'cement', 127),
  ('NL', 'steel', 15),
  ('NL', 'glass', 45),
  ('NL', 'timber', 37),
  ('NL', 'bricks', 188),
  ('NL', 'wiring', 74),
  ('NL', 'pipes', 99),
  ('NL', 'livestock', 14320),
  ('NL', 'meat', 5507),
  ('NL', 'salmon', 426),
  ('NL', 'soap', 7160),
  ('NL', 'medsupplies', 14320),
  ('NL', 'paper', 19888),
  ('NL', 'fuel', 1988),
  ('NL', 'car', 1),
  ('NL', 'van', 1),
  ('NL', 'truck', 1),
  ('US', 'grain', 2233333),
  ('US', 'grapes', 558333),
  ('US', 'milk', 1116666),
  ('US', 'cotton', 446666),
  ('US', 'logs', 16750),
  ('US', 'olives', 670000),
  ('US', 'cocoa', 223333),
  ('US', 'sand', 55833),
  ('US', 'clay', 44666),
  ('US', 'limestone', 37222),
  ('US', 'ironOre', 11166),
  ('US', 'copper', 83750),
  ('US', 'flour', 1218181),
  ('US', 'malt', 1030769),
  ('US', 'fabric', 1116666),
  ('US', 'oliveOil', 95714),
  ('US', 'bread', 788235),
  ('US', 'beer', 1116666),
  ('US', 'wine', 223333),
  ('US', 'cheese', 74444),
  ('US', 'chocolate', 159523),
  ('US', 'clothes', 167500),
  ('US', 'furniture', 14888),
  ('US', 'windows', 33500),
  ('US', 'cement', 2392),
  ('US', 'steel', 291),
  ('US', 'glass', 858),
  ('US', 'timber', 705),
  ('US', 'bricks', 3526),
  ('US', 'wiring', 1395),
  ('US', 'pipes', 1861),
  ('US', 'livestock', 268000),
  ('US', 'meat', 103076),
  ('US', 'salmon', 7976),
  ('US', 'soap', 134000),
  ('US', 'medsupplies', 268000),
  ('US', 'paper', 372222),
  ('US', 'fuel', 37222),
  ('US', 'car', 1),
  ('US', 'van', 1),
  ('US', 'truck', 1),
  ('CA', 'grain', 266666),
  ('CA', 'grapes', 66666),
  ('CA', 'milk', 133333),
  ('CA', 'cotton', 53333),
  ('CA', 'logs', 2000),
  ('CA', 'olives', 80000),
  ('CA', 'cocoa', 26666),
  ('CA', 'sand', 6666),
  ('CA', 'clay', 5333),
  ('CA', 'limestone', 4444),
  ('CA', 'ironOre', 1333),
  ('CA', 'copper', 10000),
  ('CA', 'flour', 145454),
  ('CA', 'malt', 123076),
  ('CA', 'fabric', 133333),
  ('CA', 'oliveOil', 11428),
  ('CA', 'bread', 94117),
  ('CA', 'beer', 133333),
  ('CA', 'wine', 26666),
  ('CA', 'cheese', 8888),
  ('CA', 'chocolate', 19047),
  ('CA', 'clothes', 20000),
  ('CA', 'furniture', 1777),
  ('CA', 'windows', 4000),
  ('CA', 'cement', 285),
  ('CA', 'steel', 34),
  ('CA', 'glass', 102),
  ('CA', 'timber', 84),
  ('CA', 'bricks', 421),
  ('CA', 'wiring', 166),
  ('CA', 'pipes', 222),
  ('CA', 'livestock', 32000),
  ('CA', 'meat', 12307),
  ('CA', 'salmon', 952),
  ('CA', 'soap', 16000),
  ('CA', 'medsupplies', 32000),
  ('CA', 'paper', 44444),
  ('CA', 'fuel', 4444),
  ('CA', 'car', 1),
  ('CA', 'van', 1),
  ('CA', 'truck', 1),
  ('AU', 'grain', 180000),
  ('AU', 'grapes', 45000),
  ('AU', 'milk', 90000),
  ('AU', 'cotton', 36000),
  ('AU', 'logs', 1350),
  ('AU', 'olives', 54000),
  ('AU', 'cocoa', 18000),
  ('AU', 'sand', 4500),
  ('AU', 'clay', 3600),
  ('AU', 'limestone', 3000),
  ('AU', 'ironOre', 900),
  ('AU', 'copper', 6750),
  ('AU', 'flour', 98181),
  ('AU', 'malt', 83076),
  ('AU', 'fabric', 90000),
  ('AU', 'oliveOil', 7714),
  ('AU', 'bread', 63529),
  ('AU', 'beer', 90000),
  ('AU', 'wine', 18000),
  ('AU', 'cheese', 6000),
  ('AU', 'chocolate', 12857),
  ('AU', 'clothes', 13500),
  ('AU', 'furniture', 1200),
  ('AU', 'windows', 2700),
  ('AU', 'cement', 192),
  ('AU', 'steel', 23),
  ('AU', 'glass', 69),
  ('AU', 'timber', 56),
  ('AU', 'bricks', 284),
  ('AU', 'wiring', 112),
  ('AU', 'pipes', 150),
  ('AU', 'livestock', 21600),
  ('AU', 'meat', 8307),
  ('AU', 'salmon', 642),
  ('AU', 'soap', 10800),
  ('AU', 'medsupplies', 21600),
  ('AU', 'paper', 30000),
  ('AU', 'fuel', 3000),
  ('AU', 'car', 1),
  ('AU', 'van', 1),
  ('AU', 'truck', 1),
  ('JP', 'grain', 826666),
  ('JP', 'grapes', 206666),
  ('JP', 'milk', 413333),
  ('JP', 'cotton', 165333),
  ('JP', 'logs', 6200),
  ('JP', 'olives', 248000),
  ('JP', 'cocoa', 82666),
  ('JP', 'sand', 20666),
  ('JP', 'clay', 16533),
  ('JP', 'limestone', 13777),
  ('JP', 'ironOre', 4133),
  ('JP', 'copper', 31000),
  ('JP', 'flour', 450909),
  ('JP', 'malt', 381538),
  ('JP', 'fabric', 413333),
  ('JP', 'oliveOil', 35428),
  ('JP', 'bread', 291764),
  ('JP', 'beer', 413333),
  ('JP', 'wine', 82666),
  ('JP', 'cheese', 27555),
  ('JP', 'chocolate', 59047),
  ('JP', 'clothes', 62000),
  ('JP', 'furniture', 5511),
  ('JP', 'windows', 12400),
  ('JP', 'cement', 885),
  ('JP', 'steel', 107),
  ('JP', 'glass', 317),
  ('JP', 'timber', 261),
  ('JP', 'bricks', 1305),
  ('JP', 'wiring', 516),
  ('JP', 'pipes', 688),
  ('JP', 'livestock', 99200),
  ('JP', 'meat', 38153),
  ('JP', 'salmon', 2952),
  ('JP', 'soap', 49600),
  ('JP', 'medsupplies', 99200),
  ('JP', 'paper', 137777),
  ('JP', 'fuel', 13777),
  ('JP', 'car', 1),
  ('JP', 'van', 1),
  ('JP', 'truck', 1),
  ('KR', 'grain', 340000),
  ('KR', 'grapes', 85000),
  ('KR', 'milk', 170000),
  ('KR', 'cotton', 68000),
  ('KR', 'logs', 2550),
  ('KR', 'olives', 102000),
  ('KR', 'cocoa', 34000),
  ('KR', 'sand', 8500),
  ('KR', 'clay', 6800),
  ('KR', 'limestone', 5666),
  ('KR', 'ironOre', 1700),
  ('KR', 'copper', 12750),
  ('KR', 'flour', 185454),
  ('KR', 'malt', 156923),
  ('KR', 'fabric', 170000),
  ('KR', 'oliveOil', 14571),
  ('KR', 'bread', 120000),
  ('KR', 'beer', 170000),
  ('KR', 'wine', 34000),
  ('KR', 'cheese', 11333),
  ('KR', 'chocolate', 24285),
  ('KR', 'clothes', 25500),
  ('KR', 'furniture', 2266),
  ('KR', 'windows', 5100),
  ('KR', 'cement', 364),
  ('KR', 'steel', 44),
  ('KR', 'glass', 130),
  ('KR', 'timber', 107),
  ('KR', 'bricks', 536),
  ('KR', 'wiring', 212),
  ('KR', 'pipes', 283),
  ('KR', 'livestock', 40800),
  ('KR', 'meat', 15692),
  ('KR', 'salmon', 1214),
  ('KR', 'soap', 20400),
  ('KR', 'medsupplies', 40800),
  ('KR', 'paper', 56666),
  ('KR', 'fuel', 5666),
  ('KR', 'car', 1),
  ('KR', 'van', 1),
  ('KR', 'truck', 1),
  ('BR', 'grain', 1440000),
  ('BR', 'grapes', 360000),
  ('BR', 'milk', 720000),
  ('BR', 'cotton', 288000),
  ('BR', 'logs', 10800),
  ('BR', 'olives', 432000),
  ('BR', 'cocoa', 144000),
  ('BR', 'sand', 36000),
  ('BR', 'clay', 28800),
  ('BR', 'limestone', 24000),
  ('BR', 'ironOre', 7200),
  ('BR', 'copper', 54000),
  ('BR', 'flour', 785454),
  ('BR', 'malt', 664615),
  ('BR', 'fabric', 720000),
  ('BR', 'oliveOil', 61714),
  ('BR', 'bread', 508235),
  ('BR', 'beer', 720000),
  ('BR', 'wine', 144000),
  ('BR', 'cheese', 48000),
  ('BR', 'chocolate', 102857),
  ('BR', 'clothes', 108000),
  ('BR', 'furniture', 9600),
  ('BR', 'windows', 21600),
  ('BR', 'cement', 1542),
  ('BR', 'steel', 187),
  ('BR', 'glass', 553),
  ('BR', 'timber', 454),
  ('BR', 'bricks', 2273),
  ('BR', 'wiring', 900),
  ('BR', 'pipes', 1200),
  ('BR', 'livestock', 172800),
  ('BR', 'meat', 66461),
  ('BR', 'salmon', 5142),
  ('BR', 'soap', 86400),
  ('BR', 'medsupplies', 172800),
  ('BR', 'paper', 240000),
  ('BR', 'fuel', 24000),
  ('BR', 'car', 1),
  ('BR', 'van', 1),
  ('BR', 'truck', 1),
  ('CH', 'grain', 60000),
  ('CH', 'grapes', 15000),
  ('CH', 'milk', 30000),
  ('CH', 'cotton', 12000),
  ('CH', 'logs', 450),
  ('CH', 'olives', 18000),
  ('CH', 'cocoa', 6000),
  ('CH', 'sand', 1500),
  ('CH', 'clay', 1200),
  ('CH', 'limestone', 1000),
  ('CH', 'ironOre', 300),
  ('CH', 'copper', 2250),
  ('CH', 'flour', 32727),
  ('CH', 'malt', 27692),
  ('CH', 'fabric', 30000),
  ('CH', 'oliveOil', 2571),
  ('CH', 'bread', 21176),
  ('CH', 'beer', 30000),
  ('CH', 'wine', 6000),
  ('CH', 'cheese', 2000),
  ('CH', 'chocolate', 4285),
  ('CH', 'clothes', 4500),
  ('CH', 'furniture', 400),
  ('CH', 'windows', 900),
  ('CH', 'cement', 64),
  ('CH', 'steel', 7),
  ('CH', 'glass', 23),
  ('CH', 'timber', 18),
  ('CH', 'bricks', 94),
  ('CH', 'wiring', 37),
  ('CH', 'pipes', 50),
  ('CH', 'livestock', 7200),
  ('CH', 'meat', 2769),
  ('CH', 'salmon', 214),
  ('CH', 'soap', 3600),
  ('CH', 'medsupplies', 7200),
  ('CH', 'paper', 10000),
  ('CH', 'fuel', 1000),
  ('CH', 'car', 1),
  ('CH', 'van', 1),
  ('CH', 'truck', 1),
  ('MX', 'grain', 873333),
  ('MX', 'grapes', 218333),
  ('MX', 'milk', 436666),
  ('MX', 'cotton', 174666),
  ('MX', 'logs', 6550),
  ('MX', 'olives', 262000),
  ('MX', 'cocoa', 87333),
  ('MX', 'sand', 21833),
  ('MX', 'clay', 17466),
  ('MX', 'limestone', 14555),
  ('MX', 'ironOre', 4366),
  ('MX', 'copper', 32750),
  ('MX', 'flour', 476363),
  ('MX', 'malt', 403076),
  ('MX', 'fabric', 436666),
  ('MX', 'oliveOil', 37428),
  ('MX', 'bread', 308235),
  ('MX', 'beer', 436666),
  ('MX', 'wine', 87333),
  ('MX', 'cheese', 29111),
  ('MX', 'chocolate', 62380),
  ('MX', 'clothes', 65500),
  ('MX', 'furniture', 5822),
  ('MX', 'windows', 13100),
  ('MX', 'cement', 935),
  ('MX', 'steel', 113),
  ('MX', 'glass', 335),
  ('MX', 'timber', 275),
  ('MX', 'bricks', 1378),
  ('MX', 'wiring', 545),
  ('MX', 'pipes', 727),
  ('MX', 'livestock', 104800),
  ('MX', 'meat', 40307),
  ('MX', 'salmon', 3119),
  ('MX', 'soap', 52400),
  ('MX', 'medsupplies', 104800),
  ('MX', 'paper', 145555),
  ('MX', 'fuel', 14555),
  ('MX', 'car', 1),
  ('MX', 'van', 1),
  ('MX', 'truck', 1),
  ('AE', 'grain', 68000),
  ('AE', 'grapes', 17000),
  ('AE', 'milk', 34000),
  ('AE', 'cotton', 13600),
  ('AE', 'logs', 510),
  ('AE', 'olives', 20400),
  ('AE', 'cocoa', 6800),
  ('AE', 'sand', 1700),
  ('AE', 'clay', 1360),
  ('AE', 'limestone', 1133),
  ('AE', 'ironOre', 340),
  ('AE', 'copper', 2550),
  ('AE', 'flour', 37090),
  ('AE', 'malt', 31384),
  ('AE', 'fabric', 34000),
  ('AE', 'oliveOil', 2914),
  ('AE', 'bread', 24000),
  ('AE', 'beer', 34000),
  ('AE', 'wine', 6800),
  ('AE', 'cheese', 2266),
  ('AE', 'chocolate', 4857),
  ('AE', 'clothes', 5100),
  ('AE', 'furniture', 453),
  ('AE', 'windows', 1020),
  ('AE', 'cement', 72),
  ('AE', 'steel', 8),
  ('AE', 'glass', 26),
  ('AE', 'timber', 21),
  ('AE', 'bricks', 107),
  ('AE', 'wiring', 42),
  ('AE', 'pipes', 56),
  ('AE', 'livestock', 8160),
  ('AE', 'meat', 3138),
  ('AE', 'salmon', 242),
  ('AE', 'soap', 4080),
  ('AE', 'medsupplies', 8160),
  ('AE', 'paper', 11333),
  ('AE', 'fuel', 1133),
  ('AE', 'car', 1),
  ('AE', 'van', 1),
  ('AE', 'truck', 1),
  ('IT', 'grain', 392666),
  ('IT', 'grapes', 98166),
  ('IT', 'milk', 196333),
  ('IT', 'cotton', 78533),
  ('IT', 'logs', 2945),
  ('IT', 'olives', 117800),
  ('IT', 'cocoa', 39266),
  ('IT', 'sand', 9816),
  ('IT', 'clay', 7853),
  ('IT', 'limestone', 6544),
  ('IT', 'ironOre', 1963),
  ('IT', 'copper', 14725),
  ('IT', 'flour', 214181),
  ('IT', 'malt', 181230),
  ('IT', 'fabric', 196333),
  ('IT', 'oliveOil', 16828),
  ('IT', 'bread', 138588),
  ('IT', 'beer', 196333),
  ('IT', 'wine', 39266),
  ('IT', 'cheese', 13088),
  ('IT', 'chocolate', 28047),
  ('IT', 'clothes', 29450),
  ('IT', 'furniture', 2617),
  ('IT', 'windows', 5890),
  ('IT', 'cement', 420),
  ('IT', 'steel', 51),
  ('IT', 'glass', 151),
  ('IT', 'timber', 124),
  ('IT', 'bricks', 620),
  ('IT', 'wiring', 245),
  ('IT', 'pipes', 327),
  ('IT', 'livestock', 47120),
  ('IT', 'meat', 18123),
  ('IT', 'salmon', 1402),
  ('IT', 'soap', 23560),
  ('IT', 'medsupplies', 47120),
  ('IT', 'paper', 65444),
  ('IT', 'fuel', 6544),
  ('IT', 'car', 1),
  ('IT', 'van', 1),
  ('IT', 'truck', 1),
  ('DK', 'grain', 40000),
  ('DK', 'grapes', 10000),
  ('DK', 'milk', 20000),
  ('DK', 'cotton', 8000),
  ('DK', 'logs', 300),
  ('DK', 'olives', 12000),
  ('DK', 'cocoa', 4000),
  ('DK', 'sand', 1000),
  ('DK', 'clay', 800),
  ('DK', 'limestone', 666),
  ('DK', 'ironOre', 200),
  ('DK', 'copper', 1500),
  ('DK', 'flour', 21818),
  ('DK', 'malt', 18461),
  ('DK', 'fabric', 20000),
  ('DK', 'oliveOil', 1714),
  ('DK', 'bread', 14117),
  ('DK', 'beer', 20000),
  ('DK', 'wine', 4000),
  ('DK', 'cheese', 1333),
  ('DK', 'chocolate', 2857),
  ('DK', 'clothes', 3000),
  ('DK', 'furniture', 266),
  ('DK', 'windows', 600),
  ('DK', 'cement', 42),
  ('DK', 'steel', 5),
  ('DK', 'glass', 15),
  ('DK', 'timber', 12),
  ('DK', 'bricks', 63),
  ('DK', 'wiring', 25),
  ('DK', 'pipes', 33),
  ('DK', 'livestock', 4800),
  ('DK', 'meat', 1846),
  ('DK', 'salmon', 142),
  ('DK', 'soap', 2400),
  ('DK', 'medsupplies', 4800),
  ('DK', 'paper', 6666),
  ('DK', 'fuel', 666),
  ('DK', 'car', 1),
  ('DK', 'van', 1),
  ('DK', 'truck', 1),
  ('FI', 'grain', 37333),
  ('FI', 'grapes', 9333),
  ('FI', 'milk', 18666),
  ('FI', 'cotton', 7466),
  ('FI', 'logs', 280),
  ('FI', 'olives', 11200),
  ('FI', 'cocoa', 3733),
  ('FI', 'sand', 933),
  ('FI', 'clay', 746),
  ('FI', 'limestone', 622),
  ('FI', 'ironOre', 186),
  ('FI', 'copper', 1400),
  ('FI', 'flour', 20363),
  ('FI', 'malt', 17230),
  ('FI', 'fabric', 18666),
  ('FI', 'oliveOil', 1600),
  ('FI', 'bread', 13176),
  ('FI', 'beer', 18666),
  ('FI', 'wine', 3733),
  ('FI', 'cheese', 1244),
  ('FI', 'chocolate', 2666),
  ('FI', 'clothes', 2800),
  ('FI', 'furniture', 248),
  ('FI', 'windows', 560),
  ('FI', 'cement', 40),
  ('FI', 'steel', 4),
  ('FI', 'glass', 14),
  ('FI', 'timber', 11),
  ('FI', 'bricks', 58),
  ('FI', 'wiring', 23),
  ('FI', 'pipes', 31),
  ('FI', 'livestock', 4480),
  ('FI', 'meat', 1723),
  ('FI', 'salmon', 133),
  ('FI', 'soap', 2240),
  ('FI', 'medsupplies', 4480),
  ('FI', 'paper', 6222),
  ('FI', 'fuel', 622),
  ('FI', 'car', 1),
  ('FI', 'van', 1),
  ('FI', 'truck', 1),
  ('IE', 'grain', 36000),
  ('IE', 'grapes', 9000),
  ('IE', 'milk', 18000),
  ('IE', 'cotton', 7200),
  ('IE', 'logs', 270),
  ('IE', 'olives', 10800),
  ('IE', 'cocoa', 3600),
  ('IE', 'sand', 900),
  ('IE', 'clay', 720),
  ('IE', 'limestone', 600),
  ('IE', 'ironOre', 180),
  ('IE', 'copper', 1350),
  ('IE', 'flour', 19636),
  ('IE', 'malt', 16615),
  ('IE', 'fabric', 18000),
  ('IE', 'oliveOil', 1542),
  ('IE', 'bread', 12705),
  ('IE', 'beer', 18000),
  ('IE', 'wine', 3600),
  ('IE', 'cheese', 1200),
  ('IE', 'chocolate', 2571),
  ('IE', 'clothes', 2700),
  ('IE', 'furniture', 240),
  ('IE', 'windows', 540),
  ('IE', 'cement', 38),
  ('IE', 'steel', 4),
  ('IE', 'glass', 13),
  ('IE', 'timber', 11),
  ('IE', 'bricks', 56),
  ('IE', 'wiring', 22),
  ('IE', 'pipes', 30),
  ('IE', 'livestock', 4320),
  ('IE', 'meat', 1661),
  ('IE', 'salmon', 128),
  ('IE', 'soap', 2160),
  ('IE', 'medsupplies', 4320),
  ('IE', 'paper', 6000),
  ('IE', 'fuel', 600),
  ('IE', 'car', 1),
  ('IE', 'van', 1),
  ('IE', 'truck', 1),
  ('SG', 'grain', 40000),
  ('SG', 'grapes', 10000),
  ('SG', 'milk', 20000),
  ('SG', 'cotton', 8000),
  ('SG', 'logs', 300),
  ('SG', 'olives', 12000),
  ('SG', 'cocoa', 4000),
  ('SG', 'sand', 1000),
  ('SG', 'clay', 800),
  ('SG', 'limestone', 666),
  ('SG', 'ironOre', 200),
  ('SG', 'copper', 1500),
  ('SG', 'flour', 21818),
  ('SG', 'malt', 18461),
  ('SG', 'fabric', 20000),
  ('SG', 'oliveOil', 1714),
  ('SG', 'bread', 14117),
  ('SG', 'beer', 20000),
  ('SG', 'wine', 4000),
  ('SG', 'cheese', 1333),
  ('SG', 'chocolate', 2857),
  ('SG', 'clothes', 3000),
  ('SG', 'furniture', 266),
  ('SG', 'windows', 600),
  ('SG', 'cement', 42),
  ('SG', 'steel', 5),
  ('SG', 'glass', 15),
  ('SG', 'timber', 12),
  ('SG', 'bricks', 63),
  ('SG', 'wiring', 25),
  ('SG', 'pipes', 33),
  ('SG', 'livestock', 4800),
  ('SG', 'meat', 1846),
  ('SG', 'salmon', 142),
  ('SG', 'soap', 2400),
  ('SG', 'medsupplies', 4800),
  ('SG', 'paper', 6666),
  ('SG', 'fuel', 666),
  ('SG', 'car', 1),
  ('SG', 'van', 1),
  ('SG', 'truck', 1)
on conflict (country_code, good) do update set baseline = excluded.baseline;

create function private.goods_target(p_base numeric, p_demand numeric, p_supply numeric, p_class text) returns numeric
language sql stable security definer set search_path = '' as $$
  select p_base * case
      when p_demand <= 0 and p_supply <= 0 then 1
      when p_supply <= 0 then c.high
      when p_demand <= 0 then c.low
      else least(c.high, greatest(c.low, power(p_demand / p_supply, c.sensitivity)))
    end
    from private.market_classes c where c.class = p_class;
$$;

create function private.goods_step(p_price numeric, p_target numeric, p_daily_limit numeric, p_days numeric) returns numeric
language sql immutable set search_path = '' as $$
  select least(greatest(p_target, p_price * power(1 - p_daily_limit, p_days)), p_price * power(1 + p_daily_limit, p_days));
$$;

create function private.goods_price(cc text, g text) returns numeric language sql stable security definer set search_path = '' as $$
  select round(s.price * (b.price * private.pm_num('goods.inflation')) / s.base, 4)
    from private.goods_prices s
    join public.player_market_base_prices b on b.country_code = s.country_code and b.subject = 'good:' || s.good
   where s.country_code = cc and s.good = g and s.price is not null and s.base is not null;
$$;

create function private.goods_import_price(p_price numeric, p_share numeric) returns numeric language sql stable security definer set search_path = '' as $$
  select round(p_price * (private.pm_num('goods.import_low') + (private.pm_num('goods.import_high') - private.pm_num('goods.import_low')) * p_share), 4);
$$;

create function private.goods_market_update() returns int language plpgsql security definer set search_path = '' as $$
declare
  since timestamptz := now() - make_interval(days => private.pm_num('goods.window_days')::int);
  today date := (now() at time zone 'utc')::date;
  scale numeric := private.pm_num('goods.baseline_scale');
  share numeric := private.pm_num('goods.player_share');
  floor_share numeric := private.pm_num('goods.import_floor');
  half numeric := private.pm_num('goods.half_life_days');
  inflation numeric := private.pm_num('goods.inflation');
  n int;
begin
  perform pg_advisory_xact_lock(hashtextextended('goods_market_update', 0));

  with reported as (
    select r.user_id, r.country_code, l.good, l.bought, l.wanted, l.produced, l.imported
      from private.market_reports r join private.market_report_lines l on l.user_id = r.user_id
     where r.reported_at > since and not private.is_computer(r.user_id)
  ), purchases as (
    select t.buyer_id as user_id, t.country_code, substr(t.subject, 6) as good, sum(t.quantity)::numeric as quantity
      from public.player_market_trades t
     where t.kind = 'goods' and t.created_at > since and t.buyer_id is not null and t.seller_id is not null
       and not private.is_computer(t.buyer_id)
       and (private.is_computer(t.seller_id) or not private.linked(t.seller_id, t.buyer_id))
     group by 1, 2, 3
  ), offers as (
    select l.seller_id as user_id, l.country_code, l.good,
           sum(case when l.status = 'live' then l.quantity_listed else l.quantity_listed - l.quantity end)::numeric as quantity
      from public.player_market_listings l
     where l.kind = 'goods' and l.created_at > since and not private.is_computer(l.seller_id)
     group by 1, 2, 3
  ), players as (
    select user_id, country_code, good, sum(bought) as bought, sum(wanted) as wanted, sum(produced) as produced, sum(imported) as imported,
           sum(traded) as traded, sum(listed) as listed
      from (
        select user_id, country_code, good, bought, wanted, produced, imported, 0::numeric as traded, 0::numeric as listed from reported
        union all select user_id, country_code, good, 0, 0, 0, 0, quantity, 0 from purchases
        union all select user_id, country_code, good, 0, 0, 0, 0, 0, quantity from offers) u
     group by 1, 2, 3
  ), totals as (
    select p.country_code, p.good,
           sum(least(s.baseline * scale * share, p.bought + p.traded + p.wanted)) as demand,
           sum(least(s.baseline * scale * share, greatest(p.produced, p.listed))) as supply,
           sum(least(s.baseline * scale * share, p.bought + p.traded)) as bought,
           sum(least(s.baseline * scale * share, p.imported)) as imported
      from players p join private.goods_prices s on s.country_code = p.country_code and s.good = p.good
     group by 1, 2
  ), elapsed as (
    select s.country_code, s.good, c.daily_limit, c.class, b.price * inflation as base, s.price,
           s.baseline * scale as computers,
           coalesce(s.demand, s.baseline * scale) as demand, coalesce(s.supply, s.baseline * scale) as supply, s.import_share,
           least(30, greatest(0, extract(epoch from now() - s.updated_at) / 86400))::numeric as days
      from private.goods_prices s
      join private.market_goods g on g.good = s.good
      join private.market_classes c on c.class = g.class
      join public.player_market_base_prices b on b.country_code = s.country_code and b.subject = 'good:' || s.good
  ), smoothed as (
    select e.country_code, e.good, e.daily_limit, e.class, e.base, e.price, e.days,
           e.demand + (1 - power(0.5, e.days / half)) * (e.computers + coalesce(t.demand, 0) - e.demand) as demand,
           e.supply + (1 - power(0.5, e.days / half)) * (e.computers + coalesce(t.supply, 0) - e.supply) as supply,
           e.import_share + (1 - power(0.5, e.days / half)) * (
             coalesce(least(1, t.imported / nullif(greatest(t.bought, floor_share * e.computers), 0)), 0) - e.import_share) as import_share
      from elapsed e left join totals t on t.country_code = e.country_code and t.good = e.good
  )
  update private.goods_prices s set
      base = x.base,
      price = case when x.price is null then x.base
                   else greatest(0.00000001, private.goods_step(x.price, private.goods_target(x.base, x.demand, x.supply, x.class), x.daily_limit, x.days)) end,
      demand = round(greatest(0, x.demand), 4),
      supply = round(greatest(0, x.supply), 4),
      import_share = round(least(1, greatest(0, x.import_share)), 6),
      updated_at = now()
    from smoothed x
   where s.country_code = x.country_code and s.good = x.good;
  get diagnostics n = row_count;

  insert into private.goods_price_days (country_code, good, day, price)
    select country_code, good, today, price from private.goods_prices where price is not null
    on conflict (country_code, good, day) do update set price = excluded.price;
  delete from private.goods_price_days where day < today - 40;
  delete from private.market_reports where reported_at < since - interval '7 days';
  return n;
end $$;

create function public.report_goods_week(p_week int, p_goods jsonb, p_country text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := private.require_player();
  cc text; e record; field record; taken int := 0; ignored int := 0;
begin
  if private.is_computer(uid) then raise exception 'invalid_report' using errcode = 'P0001'; end if;
  if p_week is null or p_week < 0 or p_week > 100000 or p_goods is null or jsonb_typeof(p_goods) <> 'object' or octet_length(p_goods::text) > 16384 then
    raise exception 'invalid_report' using errcode = 'P0001';
  end if;
  for e in select key, value from jsonb_each(p_goods) loop
    if jsonb_typeof(e.value) <> 'object' then raise exception 'invalid_report' using errcode = 'P0001'; end if;
    for field in select key, value from jsonb_each(e.value) loop
      if field.key not in ('bought', 'wanted', 'produced', 'imported') or jsonb_typeof(field.value) <> 'number' then raise exception 'invalid_report' using errcode = 'P0001'; end if;
      if (field.value #>> '{}')::numeric < 0 or (field.value #>> '{}')::numeric > 1000000000 then raise exception 'invalid_report' using errcode = 'P0001'; end if;
    end loop;
    if coalesce((e.value ->> 'imported')::numeric, 0) > coalesce((e.value ->> 'bought')::numeric, 0) then raise exception 'invalid_report' using errcode = 'P0001'; end if;
  end loop;
  select c.code into cc from public.profiles p join public.player_market_countries c on c.code = p.country_code where p.id = uid;
  if cc is null then select code into cc from public.player_market_countries where code = p_country; end if;
  if cc is null then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('report_goods_week:' || uid::text, 0));
  if exists (select 1 from private.market_reports where user_id = uid and game_week = p_week) then raise exception 'already_reported' using errcode = 'P0001'; end if;
  insert into private.market_reports (user_id, country_code, game_week, reported_at) values (uid, cc, p_week, now())
    on conflict (user_id) do update set country_code = excluded.country_code, game_week = excluded.game_week, reported_at = excluded.reported_at;
  delete from private.market_report_lines where user_id = uid;
  for e in select key, value from jsonb_each(p_goods) loop
    if not exists (select 1 from private.market_goods g where g.good = e.key) then
      ignored := ignored + 1;
      continue;
    end if;
    insert into private.market_report_lines (user_id, good, bought, wanted, produced, imported)
      values (uid, e.key, coalesce((e.value ->> 'bought')::numeric, 0), coalesce((e.value ->> 'wanted')::numeric, 0),
              coalesce((e.value ->> 'produced')::numeric, 0), coalesce((e.value ->> 'imported')::numeric, 0));
    taken := taken + 1;
  end loop;
  return jsonb_build_object('week', p_week, 'country', cc, 'goods', taken, 'ignored', ignored);
end $$;

create function public.goods_market(p_country text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cur text; today date := (now() at time zone 'utc')::date;
begin
  select currency into cur from public.player_market_countries where code = p_country;
  if cur is null then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  return jsonb_build_object(
    'country', p_country,
    'currency', cur,
    'updatedAt', (select floor(extract(epoch from max(updated_at))) from private.goods_prices where country_code = p_country),
    'imports', jsonb_build_object('low', private.pm_num('goods.import_low'), 'high', private.pm_num('goods.import_high')),
    'classes', (select jsonb_object_agg(c.class, jsonb_build_object('low', c.low, 'high', c.high, 'sensitivity', c.sensitivity, 'dailyLimit', c.daily_limit)) from private.market_classes c),
    'goods', coalesce((
      select jsonb_agg(jsonb_build_object('good', x.good, 'class', x.class, 'price', x.price, 'base', x.base, 'demand', round(x.demand, 2), 'supply', round(x.supply, 2),
               'importPrice', private.goods_import_price(x.price, x.import_share), 'importShare', round(x.import_share, 4),
               'change7d', coalesce(round(x.raw / nullif(x.before, 0) - 1, 4), 0)) order by x.good)
        from (
          select s.good, g.class, private.goods_price(s.country_code, s.good) as price,
                 round(b.price * private.pm_num('goods.inflation'), 4) as base, s.demand, s.supply, s.import_share, s.price as raw,
                 coalesce(
                   (select d.price from private.goods_price_days d where d.country_code = s.country_code and d.good = s.good and d.day <= today - 7 order by d.day desc limit 1),
                   (select d.price from private.goods_price_days d where d.country_code = s.country_code and d.good = s.good order by d.day limit 1)) as before
            from private.goods_prices s
            join private.market_goods g on g.good = s.good
            join public.player_market_base_prices b on b.country_code = s.country_code and b.subject = 'good:' || s.good
           where s.country_code = p_country and s.price is not null) x), '[]'::jsonb));
end $$;

create function public.goods_market_history(p_country text, p_good text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); today date := (now() at time zone 'utc')::date;
begin
  if not exists (select 1 from private.goods_prices where country_code = p_country and good = p_good) then raise exception 'not_found' using errcode = 'P0001'; end if;
  return jsonb_build_object('country', p_country, 'good', p_good,
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', d.day, 'price', round(d.price, 4)) order by d.day)
                        from private.goods_price_days d where d.country_code = p_country and d.good = p_good and d.day > today - 30), '[]'::jsonb));
end $$;

create or replace function private.pm_reference(cc text, subj text, declared numeric) returns numeric
language plpgsql stable security definer set search_path = '' as $$
declare need int := private.pm_num('reference.min_trades')::int; s record; base numeric;
begin
  if subj like 'good:%' then
    base := private.goods_price(cc, substr(subj, 6));
    if base is not null then return base; end if;
  end if;
  if subj like 'model:%' and exists (select 1 from public.player_market_base_prices where country_code = cc and subject = subj) then return private.pm_reference_server(cc, subj, 0); end if;
  select * into s from private.pm_clean_median(cc, subj);
  select price into base from public.player_market_base_prices where country_code = cc and subject = subj;
  if base is not null then
    if s.n >= need and s.pairs >= private.pm_num('reference.min_pairs') then
      return least(base * private.pm_num('reference.drift_high'), greatest(base * private.pm_num('reference.drift_low'), s.med));
    end if;
    return base;
  end if;
  if s.n >= need and s.pairs >= private.pm_num('reference.min_pairs') then return s.med; end if;
  if declared is null or declared <= 0 then raise exception 'no_reference_price' using errcode = 'P0001'; end if;
  return declared;
end $$;

create or replace function private.pm_reference_server(cc text, subj text, age numeric default 0) returns numeric
language plpgsql stable security definer set search_path = '' as $$
declare need int := private.pm_num('reference.min_trades')::int; s record; base numeric; eff numeric;
begin
  if subj like 'good:%' then
    eff := private.goods_price(cc, substr(subj, 6));
    if eff is not null then return eff; end if;
  end if;
  select price into base from public.player_market_base_prices where country_code = cc and subject = subj;
  if base is null then raise exception 'no_reference_price' using errcode = 'P0001'; end if;
  eff := base;
  if subj like 'model:%' then
    eff := base * private.pm_num('used.base_factor') * power(private.pm_num('used.yearly_factor'), least(30, coalesce(age, 0)));
  end if;
  select * into s from private.pm_clean_median(cc, subj);
  if s.n >= need and s.pairs >= private.pm_num('reference.min_pairs') then
    if subj like 'model:%' then
      return least(base * private.pm_num('used.base_factor') * private.pm_num('reference.drift_high'),
                   greatest(base * private.pm_num('used.base_factor') * power(private.pm_num('used.yearly_factor'), 30) * private.pm_num('reference.drift_low'), s.med));
    end if;
    return least(eff * private.pm_num('reference.drift_high'), greatest(eff * private.pm_num('reference.drift_low'), s.med));
  end if;
  return eff;
end $$;

do $$
declare
  jobs text := pg_get_functiondef('private.run_due_jobs()'::regprocedure);
  marker text := $a$      elsif j.name = 'analytics' then perform private.analytics_run();$a$;
begin
  if position(marker in jobs) = 0 then raise exception 'run_due_jobs has changed: the analytics branch was not found'; end if;
  execute replace(jobs, marker, marker || E'\n      elsif j.name = ''goods_market'' then perform private.goods_market_update();');
end $$;
insert into public.job_runs (name, every) values ('goods_market', interval '1 hour') on conflict (name) do nothing;

select private.goods_market_update();

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('report_goods_week', 6, 500, true, true);

revoke all on function private.goods_target(numeric, numeric, numeric, text), private.goods_step(numeric, numeric, numeric, numeric), private.goods_price(text, text),
  private.goods_import_price(numeric, numeric), private.goods_market_update() from public, anon, authenticated;
revoke execute on function public.report_goods_week(int, jsonb, text), public.goods_market(text), public.goods_market_history(text, text) from public, anon, authenticated;
grant execute on function public.report_goods_week(int, jsonb, text), public.goods_market(text), public.goods_market_history(text, text) to authenticated;
