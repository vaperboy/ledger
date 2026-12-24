create temp table goods_rescale as
select n.good, n.price::numeric as price, n.price::numeric / b.price as ratio
from (values
  ('grain', 6),
  ('grapes', 24),
  ('milk', 12),
  ('cotton', 30),
  ('logs', 800),
  ('olives', 20),
  ('cocoa', 60),
  ('sand', 240),
  ('clay', 300),
  ('limestone', 360),
  ('ironOre', 1200),
  ('copper', 160),
  ('flour', 11),
  ('malt', 13),
  ('fabric', 12),
  ('oliveOil', 140),
  ('bread', 17),
  ('beer', 12),
  ('wine', 60),
  ('cheese', 180),
  ('chocolate', 84),
  ('clothes', 80),
  ('furniture', 900),
  ('windows', 400),
  ('cement', 5600),
  ('steel', 46000),
  ('glass', 15600),
  ('timber', 19000),
  ('bricks', 3800),
  ('wiring', 9600),
  ('pipes', 7200),
  ('livestock', 50),
  ('meat', 130),
  ('salmon', 84),
  ('soap', 100),
  ('medsupplies', 50),
  ('paper', 36),
  ('fuel', 18),
  ('car', 350000),
  ('van', 450000),
  ('truck', 1400000)
) as n (good, price)
join public.player_market_base_prices b on b.country_code = 'NO' and b.subject = 'good:' || n.good;

update public.player_market_listings l set status = 'withdrawn'
  from goods_rescale r where l.status = 'live' and l.kind = 'goods' and l.good = r.good and r.ratio <> 1;

update public.player_holdings h set quantity = greatest(1, round(h.quantity / r.ratio)::int)
  from goods_rescale r where h.kind = 'stockLot' and h.good = r.good and r.ratio <> 1 and h.good in ('beer', 'bread', 'cheese', 'chocolate', 'clay', 'clothes', 'cocoa', 'copper', 'cotton', 'fabric', 'flour', 'furniture', 'grain', 'grapes', 'ironOre', 'limestone', 'livestock', 'logs', 'malt', 'meat', 'medsupplies', 'milk', 'oliveOil', 'olives', 'paper', 'sand', 'soap', 'windows', 'wine');

update private.goods_price_days d set price = d.price * r.ratio
  from goods_rescale r where d.good = r.good and r.ratio <> 1;
update public.player_market_base_prices b set price = round(r.price * c.cost_index, 2)
  from goods_rescale r, private.computer_player_countries c
 where b.subject = 'good:' || r.good and b.country_code = c.country_code;

update private.goods_prices s set price = s.price * (b.price * private.pm_num('goods.inflation')) / s.base, base = b.price * private.pm_num('goods.inflation')
  from public.player_market_base_prices b
 where b.country_code = s.country_code and b.subject = 'good:' || s.good and s.price is not null and s.base is not null;

update private.goods_prices s set baseline = greatest(1, trunc(40000 * c.population / r.price)), demand = null, supply = null
  from goods_rescale r, (values
  ('NO', 5.5),
  ('SE', 10.5),
  ('PL', 37.5),
  ('LT', 2.8),
  ('DE', 84),
  ('UK', 68),
  ('FR', 68),
  ('ES', 48),
  ('NL', 17.9),
  ('US', 335),
  ('CA', 40),
  ('AU', 27),
  ('JP', 124),
  ('KR', 51),
  ('BR', 216),
  ('CH', 9),
  ('MX', 131),
  ('AE', 10.2),
  ('IT', 58.9),
  ('DK', 6),
  ('FI', 5.6),
  ('IE', 5.4),
  ('SG', 6)
) as c (code, population)
 where s.good = r.good and s.country_code = c.code;

update private.computer_player_demand d set weekly_demand = s.baseline
  from private.goods_prices s where s.country_code = d.country_code and s.good = d.good;

delete from private.market_reports;

delete from private.computer_player_recipe_inputs;
insert into private.computer_player_recipes (output, output_quantity, overhead_base) values
  ('grain', 2900, 360),
  ('grapes', 720, 360),
  ('milk', 1400, 360),
  ('cotton', 700, 540),
  ('logs', 26, 540),
  ('olives', 860, 360),
  ('cocoa', 290, 360),
  ('sand', 72, 360),
  ('clay', 58, 360),
  ('limestone', 48, 360),
  ('ironOre', 17, 540),
  ('copper', 130, 540),
  ('flour', 3600, 270),
  ('bread', 2700, 540),
  ('malt', 2600, 270),
  ('beer', 4600, 675),
  ('glass', 3, 675),
  ('windows', 130, 540),
  ('timber', 3, 360),
  ('furniture', 70, 675),
  ('cement', 13, 675),
  ('bricks', 14, 450),
  ('steel', 2, 900),
  ('pipes', 11, 540),
  ('wiring', 6, 360),
  ('wine', 1400, 675),
  ('cheese', 310, 360),
  ('fabric', 4300, 360),
  ('clothes', 800, 900),
  ('oliveOil', 440, 360),
  ('chocolate', 690, 540),
  ('livestock', 350, 360),
  ('meat', 630, 360),
  ('soap', 460, 360),
  ('medsupplies', 1000, 540),
  ('paper', 1600, 360),
  ('car', 2, 9900),
  ('van', 2, 20700),
  ('truck', 1, 37800),
  ('salmon', 1000, 2700),
  ('fuel', 20000, 3600),
  ('legal', 160, 900),
  ('accounting', 160, 900),
  ('marketing', 160, 900),
  ('tempstaff', 160, 900),
  ('guards', 160, 900),
  ('power', 100, 900)
on conflict (output) do update set output_quantity = excluded.output_quantity, overhead_base = excluded.overhead_base;
insert into private.computer_player_recipe_inputs (output, input, quantity) values
  ('flour', 'grain', 3000),
  ('bread', 'flour', 1000),
  ('malt', 'grain', 2000),
  ('beer', 'malt', 800),
  ('glass', 'sand', 30),
  ('glass', 'limestone', 3),
  ('windows', 'glass', 1),
  ('windows', 'timber', 1),
  ('timber', 'logs', 40),
  ('furniture', 'timber', 1),
  ('cement', 'limestone', 80),
  ('cement', 'clay', 16),
  ('bricks', 'clay', 62),
  ('steel', 'ironOre', 37),
  ('pipes', 'steel', 1),
  ('wiring', 'copper', 190),
  ('wine', 'grapes', 1600),
  ('cheese', 'milk', 2000),
  ('fabric', 'cotton', 790),
  ('clothes', 'fabric', 1500),
  ('oliveOil', 'olives', 1500),
  ('chocolate', 'cocoa', 400),
  ('meat', 'livestock', 990),
  ('soap', 'oliveOil', 97),
  ('medsupplies', 'fabric', 600),
  ('medsupplies', 'soap', 100),
  ('paper', 'logs', 32),
  ('car', 'steel', 4),
  ('car', 'glass', 2),
  ('car', 'wiring', 7),
  ('car', 'pipes', 5),
  ('van', 'steel', 5),
  ('van', 'glass', 1),
  ('van', 'wiring', 6),
  ('van', 'pipes', 4),
  ('truck', 'steel', 8),
  ('truck', 'glass', 1),
  ('truck', 'wiring', 3),
  ('truck', 'pipes', 5);

drop table goods_rescale;
