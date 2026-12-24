\ir fixtures/market.sql
do $$
begin
  if (select price from public.player_market_base_prices where country_code = 'NO' and subject = 'good:bread') <> 17
     or (select price from public.player_market_base_prices where country_code = 'NO' and subject = 'good:steel') <> 46000 then
    raise exception 'server base prices differ from the goods catalogue';
  end if;
  if exists (select 1 from private.goods_prices s join public.player_market_base_prices b on b.country_code = s.country_code and b.subject = 'good:' || s.good
              where abs(s.base - b.price) > 0.01 * b.price or abs(s.price - s.base) > 0.01 * s.base) then
    raise exception 'market prices do not start at the new base';
  end if;
  if (select baseline from private.goods_prices where country_code = 'NO' and good = 'salmon') <> trunc(40000 * 5.5 / 84)
     or (select baseline from private.goods_prices where country_code = 'NO' and good = 'car') <> greatest(1, trunc(40000 * 5.5 / 350000)) then
    raise exception 'server baselines differ from household demand in the game';
  end if;
end $$;

do $$
declare u uuid := gen_random_uuid(); d0 numeric; p0 numeric; baseline0 numeric; i int;
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, 'Rita Report', true, now() - interval '40 days', 'NO', now());
  perform set_config('request.jwt.claim.sub', u::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  select baseline, price into baseline0, p0 from private.goods_prices where country_code = 'NO' and good = 'logs';
  for i in 1..20 loop
    perform public.report_goods_week(i, '{"logs":{"wanted":1000000000,"bought":1000000000}}');
  end loop;
  if (select count(*) from private.market_report_lines where user_id = u) <> 1 then raise exception 'reports must replace, not add up'; end if;
  update private.goods_prices set demand = baseline, supply = baseline, updated_at = now() - interval '30 days' where country_code = 'NO' and good = 'logs';
  perform private.goods_market_update();
  select demand into d0 from private.goods_prices where country_code = 'NO' and good = 'logs';
  if d0 > baseline0 * 1.1001 then raise exception 'one account moved demand past its cap: % of %', d0, baseline0; end if;
  if (select price from private.goods_prices where country_code = 'NO' and good = 'logs') > p0 * 1.06 then raise exception 'one account moved the price past 6%%'; end if;
end $$;
