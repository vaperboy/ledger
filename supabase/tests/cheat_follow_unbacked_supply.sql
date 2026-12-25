create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', 'NO', now());
  return u;
end $$;
create temp table us_cast (k text primary key, id uuid);
insert into us_cast values ('a', pg_temp.mk('Unbacked Ann'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from us_cast where k = $1 $$;
update public.player_market_rules set value = 1 where key = 'goods.min_players';

create function pg_temp.supply() returns numeric language plpgsql as $$
begin
  update private.goods_prices set updated_at = now() - interval '30 days', supply = baseline where country_code = 'NO' and good = 'logs';
  perform private.goods_market_update();
  return (select supply from private.goods_prices where country_code = 'NO' and good = 'logs');
end $$;
create function pg_temp.machines() returns numeric language plpgsql as $$
begin
  return pg_temp.supply();
end $$;

do $$
declare a uuid := pg_temp.id('a'); n int; base numeric; backed numeric; unbacked numeric; half numeric;
begin
  select round(baseline * private.pm_num('goods.baseline_scale') * private.pm_num('goods.player_share') / 2)::int into n from private.goods_prices where country_code = 'NO' and good = 'logs';
  if n < 4 then raise exception 'the test needs a larger market'; end if;
  base := pg_temp.supply();
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (a, 'stockLot', 1, 'logs', n, 0);
  insert into public.player_market_listings (seller_id, kind, country_code, currency, good, assets, asset_keys, quantity_listed, quantity, unit_price, expires_at)
    values (a, 'goods', 'NO', 'NOK', 'logs', '[]', '{}', n, n, 1, now() + interval '1 day');
  backed := pg_temp.supply();
  if backed <= base then raise exception 'held stock on offer must count: % then %', base, backed; end if;
  update public.player_holdings set quantity = n / 2 where owner_id = a;
  half := pg_temp.supply();
  if half >= backed or half <= base then raise exception 'only the held part counts: % % %', base, half, backed; end if;
  delete from public.player_holdings where owner_id = a;
  unbacked := pg_temp.supply();
  if unbacked <> base then raise exception 'stock nobody holds still counts as supply: % not %', unbacked, base; end if;
  update public.player_market_listings set status = 'sold', quantity = 0 where seller_id = a;
  if pg_temp.supply() <> backed then raise exception 'sold stock must still count'; end if;
end $$;
