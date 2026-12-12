create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at) values (u, nm, true, now() - interval '40 days');
  return u;
end $$;

create function pg_temp.gold(u uuid) returns int language sql as $$ select coalesce((select balance from public.gold_wallets where user_id = u), 0) $$;

create function pg_temp.expect_error(q text, code text) returns void language plpgsql as $$
begin
  execute q;
  raise exception 'expected % but the call worked: %', code, q;
exception when others then
  if sqlerrm not like code || '%' then raise; end if;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids select 'p', pg_temp.mk_player('Pia Player');
insert into cast_ids select 'q', pg_temp.mk_player('Quin Quick');
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

update private.store_seasons set starts = private.utc_today() - 100 where season = 1;

do $$
declare p uuid := pg_temp.id('p'); q uuid := pg_temp.id('q'); s jsonb; d jsonb; r jsonb; g0 int; again jsonb; day int := private.era_day(); n int;
begin
  perform private.store_credit(p, 5000, 'test', '');
  perform private.store_credit(q, 5000, 'test', '');
  perform pg_temp.as_user(p);
  s := private.store_state_for(p);
  if jsonb_array_length(s -> 'deals' -> 'items') <> 3 then raise exception 'three deals expected: %', s -> 'deals'; end if;
  if (select count(*) from private.daily_deals(day)) <> 3 or (select count(*) from private.season_picks(private.current_season())) <> 4 then raise exception 'deal counts'; end if;
  if exists (select 1 from private.daily_deals(day) d join private.season_picks(private.current_season()) s on s.id = d.id) then raise exception 'a deal repeats a season pick'; end if;
  if exists (select 1 from private.daily_deals(day) d where d.price >= d.base or d.price < 1 or d.percent not in (20, 25, 30, 40)) then raise exception 'a discount is not real'; end if;
  if (s -> 'deals' ->> 'endsAt')::double precision <= extract(epoch from now()) or (s -> 'deals' ->> 'endsAt')::double precision > extract(epoch from now()) + 86400 then raise exception 'deal countdown wrong'; end if;
  if (s -> 'limited' ->> 'daysLeft')::int <> 82 then raise exception 'season days left wrong: %', s -> 'limited'; end if;
  if (select array_agg(id order by id) from private.daily_deals(day)) is distinct from (select array_agg(id order by id) from private.daily_deals(day)) then raise exception 'deals not stable'; end if;
  if not exists (select 1 from generate_series(1, 8) i, private.daily_deals(day + i) d where d.id not in (select id from private.daily_deals(day))) then raise exception 'deals never change'; end if;

  d := s -> 'deals' -> 'items' -> 0;
  perform pg_temp.expect_error(format('select public.store_buy(''deal'', ''no.such.item'', %L)', gen_random_uuid()::text), 'unknown_item');
  perform pg_temp.expect_error(format('select public.store_buy(''deal'', %L, %L)', s -> 'limited' -> 'items' -> 0 ->> 'id', gen_random_uuid()::text), 'unknown_item');
  g0 := pg_temp.gold(p);
  r := public.store_buy('deal', d ->> 'id', 'deal-request-1');
  if g0 - pg_temp.gold(p) <> (d ->> 'price')::int then raise exception 'deal charged % instead of %', g0 - pg_temp.gold(p), d ->> 'price'; end if;
  if (d ->> 'price')::int >= (d ->> 'base')::int then raise exception 'no discount'; end if;
  if not private.owns_cosmetic(p, d ->> 'id') then raise exception 'deal item not granted'; end if;
  if r -> 'state' -> 'deals' @> jsonb_build_object('items', jsonb_build_array(d)) then raise exception 'an owned item is offered again'; end if;
  if jsonb_array_length(r -> 'state' -> 'deals' -> 'items') <> 2 then raise exception 'owned deal still listed'; end if;
  perform pg_temp.expect_error(format('select public.store_buy(''deal'', %L, ''deal-request-2'')', d ->> 'id'), 'already_owned');
  perform public.store_buy('deal', d ->> 'id', 'deal-request-1');
  if g0 - pg_temp.gold(p) <> (d ->> 'price')::int then raise exception 'a repeated request charged again'; end if;

  g0 := pg_temp.gold(p);
  d := s -> 'limited' -> 'items' -> 0;
  perform public.store_buy('limited', d ->> 'id', 'limited-request-1');
  if g0 - pg_temp.gold(p) <> (d ->> 'price')::int or not private.owns_cosmetic(p, d ->> 'id') then raise exception 'limited item not sold at its price'; end if;
  perform pg_temp.expect_error('select public.store_buy(''limited'', ''no.such.item'', ''limited-request-2'')', 'unknown_item');

  perform pg_temp.as_user(q);
  g0 := pg_temp.gold(q);
  s := private.store_state_for(q);
  r := s -> 'itemSets' -> 0;
  if r is null then raise exception 'no item set'; end if;
  perform public.store_buy('itemset', r ->> 'id', 'set-request-1');
  if g0 - pg_temp.gold(q) <> (r ->> 'price')::int then raise exception 'set charged % not %', g0 - pg_temp.gold(q), r ->> 'price'; end if;
  if (r ->> 'price')::int >= (r ->> 'singles')::int then raise exception 'set not cheaper'; end if;
  if exists (select 1 from jsonb_array_elements_text(r -> 'items') i where not private.owns_cosmetic(q, i)) then raise exception 'set items not granted'; end if;
  perform pg_temp.expect_error(format('select public.store_buy(''itemset'', %L, ''set-request-2'')', r ->> 'id'), 'already_owned');
  perform pg_temp.expect_error('select public.store_buy(''itemset'', ''saveSlot'', ''set-request-3'')', 'unknown_item');

  delete from public.cosmetic_grants where user_id = q;
  insert into public.cosmetic_grants (user_id, cosmetic_id, source) select q, s2.id, 'store' from (select id from private.item_set('backdrop', day / 7) order by id limit 1) s2;
  s := private.store_state_for(q);
  r := (select e from jsonb_array_elements(s -> 'itemSets') e where e ->> 'id' = 'backdrop');
  if jsonb_array_length(r -> 'items') <> 3 then raise exception 'owned item still in the set: %', r; end if;
  if (r ->> 'price')::int <> private.discounted((select sum(price)::int from private.item_set('backdrop', day / 7) where not private.owns_cosmetic(q, id)), 25) then raise exception 'set price ignores owned items'; end if;
  g0 := pg_temp.gold(q);
  perform public.store_buy('itemset', 'backdrop', 'set-request-4');
  if g0 - pg_temp.gold(q) <> (r ->> 'price')::int then raise exception 'set with owned items charged wrong'; end if;

  g0 := pg_temp.gold(q);
  s := private.store_state_for(q);
  if (s -> 'starter' ->> 'bought')::boolean then raise exception 'starter bought already'; end if;
  if (s -> 'starter' ->> 'price')::int >= (s -> 'starter' ->> 'singles')::int then raise exception 'starter not cheaper'; end if;
  perform public.store_buy('starter', 'starter', 'starter-request-1');
  if g0 - pg_temp.gold(q) <> (s -> 'starter' ->> 'price')::int then raise exception 'starter charged wrong'; end if;
  if coalesce((select count from public.gold_box_stock where user_id = q and kind = 'cabinet'), 0) <> 3 or coalesce((select count from public.gold_box_stock where user_id = q and kind = 'grand'), 0) <> 1 then raise exception 'starter boxes missing'; end if;
  perform pg_temp.expect_error('select public.store_buy(''starter'', ''starter'', ''starter-request-2'')', 'already_bought');
  perform public.store_buy('starter', 'starter', 'starter-request-1');
  if g0 - pg_temp.gold(q) <> (s -> 'starter' ->> 'price')::int then raise exception 'a repeated starter request charged again'; end if;
  if not (private.store_state_for(q) -> 'starter' ->> 'bought')::boolean then raise exception 'state does not show starter bought'; end if;
  perform pg_temp.as_user(p);
  perform public.store_buy('starter', 'starter', 'starter-request-3');

  update private.store_seasons set starts = private.utc_today() - 182 - 5 where season = 1;
  n := private.current_season();
  if n <> 2 then raise exception 'season did not roll: %', n; end if;
  perform pg_temp.expect_error(format('select public.store_buy(''limited'', %L, ''limited-request-9'')', (select id from private.season_picks(1) where id not in (select id from private.season_picks(2)) limit 1)), 'unknown_item');
  if (private.store_deals_state(p) -> 'limited' ->> 'season')::int <> 2 or (private.store_deals_state(p) -> 'limited' ->> 'daysLeft')::int <> 177 then raise exception 'new season days wrong: %', private.store_deals_state(p) -> 'limited'; end if;

  perform pg_temp.expect_error('select public.store_buy(''deal'', ''x'', ''bad'')', 'invalid_request');
end $$;
