\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, nm, true, now() - interval '40 days', 'NO', now());
  return u;
end $$;

do $$
declare ann uuid := pg_temp.mk('Ann Shop'); ben uuid := pg_temp.mk('Ben Shop'); a text; b text; vid uuid; r jsonb; g text; ref numeric; k uuid := gen_random_uuid();
begin
  update public.player_market_rules set value = 0 where key in ('holdings.enforce', 'grace.block_big');
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select id into a from public.city_places where country_code = 'NO' and city_id = 'oslo' order by id limit 1;
  select id into b from public.city_places where country_code = 'NO' and city_id = 'oslo' order by id offset 1 limit 1;
  insert into private.city_rivalries (a_place, b_place, a_owner, b_owner, trade, status, ends_at) values (a, b, ann, ben, 'cafe', 'running', now() + interval '6 hours') returning id into vid;
  r := public.rivalry_mine() -> 0;
  if jsonb_array_length(r -> 'myDays') < 4 or jsonb_array_length(r -> 'myDays') <> jsonb_array_length(r -> 'theirDays') or r ->> 'askedAt' is null then raise exception 'days %', r; end if;

  select substr(subject, 6) into g from public.player_market_base_prices where country_code = 'NO' and subject like 'good:%' order by subject limit 1;
  ref := private.pm_reference_server('NO', 'good:' || g, 0);
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (ann, 'stockLot', nextval('private.holding_ids'), g, 10, ref * 10);
  r := public.bargain_sell(k, 'annold', 'goods', 'NO', g, null, 10, round(ref * 0.6, 2));
  perform public.bargain_name((r ->> 'id')::uuid, 'Nordvik Wood');
  perform pg_temp.as_user(ben);
  r := public.bargain_list('NO');
  if jsonb_array_length(r -> 'items') <> 1 or r -> 'items' -> 0 ->> 'closedCompany' <> 'Nordvik Wood' or (r -> 'items' -> 0 ->> 'usual')::numeric <> round(ref, 2)
     or (r -> 'items' -> 0 ->> 'mine')::boolean then raise exception 'bargains %', r; end if;
  begin
    perform public.bargain_name((r -> 'items' -> 0 ->> 'id')::uuid, 'Mine Now');
    raise exception 'another player renamed it';
  exception when others then
    if sqlerrm <> 'not_found' then raise; end if;
  end;
end $$;
