insert into private.market_classes (class, low, high, sensitivity, daily_limit) values
  ('durable', 0.7, 1.5, 0.4, 0.015),
  ('collectible', 0.5, 3, 0.5, 0.03)
on conflict (class) do nothing;

insert into public.player_market_base_prices (country_code, subject, price)
select c.code, v.subject, v.price from (values
  ('lux:c15', 1300000),
  ('lux:c1', 1800000),
  ('lux:c11', 2700000),
  ('lux:c10', 3000000),
  ('lux:c7', 3300000),
  ('lux:c8', 3600000),
  ('lux:c9', 4100000),
  ('lux:c2', 4200000),
  ('lux:c4', 4500000),
  ('lux:c3', 4800000),
  ('lux:c14', 7500000),
  ('lux:c13', 8000000),
  ('lux:c12', 9500000),
  ('lux:c5', 38000000),
  ('lux:c6', 42000000),
  ('lux:w2', 140000),
  ('lux:w1', 380000),
  ('lux:w5', 650000),
  ('lux:w3', 900000),
  ('lux:w4', 1500000),
  ('lux:w6', 2600000),
  ('lux:w7', 6500000),
  ('lux:w8', 9800000),
  ('lux:a1', 120000),
  ('lux:a2', 250000),
  ('lux:a3', 600000),
  ('lux:a4', 400000),
  ('lux:a5', 18000000),
  ('lux:y1', 5000000),
  ('lux:y2', 38000000),
  ('lux:y3', 320000000),
  ('lux:j1', 60000000),
  ('lux:j2', 160000000),
  ('lux:j4', 380000000),
  ('lux:j3', 520000000),
  ('lux:j5', 900000000),
  ('lux:h3', 45000000),
  ('lux:h4', 70000000),
  ('lux:h1', 260000000),
  ('lux:h2', 420000000),
  ('lux:e4', 40000000),
  ('lux:e3', 55000000),
  ('lux:e1', 85000000),
  ('lux:e5', 140000000),
  ('lux:e2', 260000000)
) as v (subject, price)
cross join public.player_market_countries c
on conflict (country_code, subject) do update set price = excluded.price;

insert into public.player_market_base_prices (country_code, subject, price)
select c.code, m.subject, round(m.price * c.cost_index, 2) from (values
  ('model:mach.harvester', 2400000),
  ('model:mach.mill', 1200000),
  ('model:mach.oven', 1000000),
  ('model:mach.kiln', 1800000),
  ('model:mach.furnace', 3000000),
  ('model:mach.sawmill', 1600000),
  ('model:mach.press', 1400000),
  ('model:mach.loom', 1800000),
  ('model:mach.workshop', 800000),
  ('model:mach.still', 1600000),
  ('model:mach.dairy', 1400000),
  ('model:mach.wireDrawer', 1700000),
  ('model:mach.assemblyLine', 3000000),
  ('model:mach.office', 400000)
) as m (subject, price)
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

insert into private.market_goods (good, class)
select distinct subject, case when subject like 'lux:%' then 'collectible' else 'durable' end
  from public.player_market_base_prices
 where (subject like 'lux:%' or subject like 'model:%') and subject ~ '^[A-Za-z0-9_.:-]{1,64}$'
on conflict (good) do nothing;

insert into private.goods_prices (country_code, good, baseline)
select b.country_code, b.subject, 20
  from public.player_market_base_prices b
  join private.market_goods g on g.good = b.subject
 where b.subject like 'lux:%' or b.subject like 'model:%'
on conflict (country_code, good) do nothing;
