create temp table farm_goods (good text, class text) on commit drop;
insert into farm_goods (good, class) values
  ('potatoes', 'raw'),
  ('fruit', 'raw'),
  ('rice', 'raw'),
  ('citrus', 'raw'),
  ('coffee', 'raw'),
  ('vegetables', 'raw'),
  ('greens', 'raw'),
  ('dates', 'raw'),
  ('tea', 'raw'),
  ('avocados', 'raw'),
  ('sugarcane', 'raw'),
  ('wool', 'raw'),
  ('soybeans', 'raw'),
  ('maize', 'raw'),
  ('machineParts', 'processed'),
  ('boat', 'finished');

create temp table farm_countries (code text, cost_index numeric, population numeric) on commit drop;
insert into farm_countries (code, cost_index, population) values
  ('NO', 1, 5.5),
  ('SE', 0.93, 10.5),
  ('PL', 0.775, 37.5),
  ('LT', 0.795, 2.8),
  ('DE', 0.93, 84),
  ('UK', 0.93, 68),
  ('FR', 0.93, 68),
  ('ES', 0.865, 48),
  ('NL', 0.975, 17.9),
  ('US', 0.955, 335),
  ('CA', 1.025, 40),
  ('AU', 1.07, 27),
  ('JP', 0.885, 124),
  ('KR', 0.885, 51),
  ('BR', 0.75, 216),
  ('CH', 1.135, 9),
  ('MX', 0.735, 131),
  ('AE', 0.885, 10.2),
  ('IT', 0.865, 58.9),
  ('DK', 1.01, 6),
  ('FI', 0.955, 5.6),
  ('IE', 1, 5.4),
  ('SG', 0.975, 6);

insert into private.market_goods (good, class)
select good, class from farm_goods
on conflict (good) do update set class = excluded.class;

insert into public.player_market_base_prices (country_code, subject, price)
select c.code, 'good:' || g.good, round(g.price * c.cost_index, 2)
from (values
  ('potatoes', 4),
  ('fruit', 15),
  ('rice', 9),
  ('citrus', 14),
  ('coffee', 70),
  ('vegetables', 25),
  ('greens', 60),
  ('dates', 45),
  ('tea', 80),
  ('avocados', 40),
  ('sugarcane', 2),
  ('wool', 40),
  ('soybeans', 8),
  ('maize', 4),
  ('machineParts', 380),
  ('boat', 180000)
) as g (good, price)
cross join farm_countries c
join public.player_market_countries known on known.code = c.code
on conflict (country_code, subject) do update set price = excluded.price;

insert into private.goods_prices (country_code, good, baseline)
select c.code, g.good, greatest(1, trunc(40000 * c.population / g.price))
from (values
  ('potatoes', 4),
  ('fruit', 15),
  ('rice', 9),
  ('citrus', 14),
  ('coffee', 70),
  ('vegetables', 25),
  ('greens', 60),
  ('dates', 45),
  ('tea', 80),
  ('avocados', 40),
  ('sugarcane', 2),
  ('wool', 40),
  ('soybeans', 8),
  ('maize', 4),
  ('machineParts', 380),
  ('boat', 180000)
) as g (good, price)
cross join farm_countries c
join public.player_market_countries known on known.code = c.code
on conflict (country_code, good) do update set baseline = excluded.baseline;

insert into private.computer_player_demand (country_code, good, weekly_demand)
select s.country_code, s.good, greatest(1, s.baseline)::int
  from private.goods_prices s
  join farm_goods g on g.good = s.good
on conflict (country_code, good) do update set weekly_demand = excluded.weekly_demand;

insert into private.computer_player_recipes (output, output_quantity, overhead_base) values
  ('potatoes', 4300, 360),
  ('fruit', 1150, 360),
  ('rice', 1900, 360),
  ('citrus', 1250, 360),
  ('coffee', 250, 360),
  ('vegetables', 700, 360),
  ('greens', 290, 360),
  ('dates', 390, 360),
  ('tea', 220, 360),
  ('avocados', 430, 360),
  ('sugarcane', 8600, 360),
  ('wool', 220, 360),
  ('soybeans', 1100, 360),
  ('machineParts', 105, 360),
  ('boat', 1, 3600)
on conflict (output) do update set output_quantity = excluded.output_quantity, overhead_base = excluded.overhead_base;

insert into private.computer_player_recipe_inputs (output, input, quantity) values
  ('machineParts', 'steel', 1),
  ('boat', 'timber', 1),
  ('boat', 'steel', 1)
on conflict (output, input) do update set quantity = excluded.quantity;

select private.goods_market_update();
