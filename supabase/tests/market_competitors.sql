-- Market competitors: a player reads the other players' companies in a trade and country, nearest city first, with price level,
-- size and an owner link only where privacy allows; fake players fill a thin market without writing; calls are capped.

create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg <> code and msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text, cc text, bot boolean default false, priv public.privacy_level default 'public') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, is_bot, privacy)
    values (u, nm, true, now() - interval '40 days', cc, now(), bot, priv);
  return u;
end $$;

create temp table mc_cast (k text primary key, id uuid);
insert into mc_cast values ('me', pg_temp.mk_player('Nora Viewer', 'NO')), ('near', pg_temp.mk_player('Oslo Baker', 'NO')),
                           ('far', pg_temp.mk_player('Bergen Baker', 'NO')), ('abroad', pg_temp.mk_player('Stockholm Baker', 'SE')),
                           ('hidden', pg_temp.mk_player('Quiet Baker', 'NO', false, 'private')), ('blocked', pg_temp.mk_player('Blocked Baker', 'NO')),
                           ('bot1', pg_temp.mk_player('Kari Lund', 'NO', true)), ('bot2', pg_temp.mk_player('Ola Berg', 'NO', true)),
                           ('bot3', pg_temp.mk_player('Per Dahl', 'NO', true));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from mc_cast where k = $1 $$;

create function pg_temp.share(k text, companies jsonb) returns void language plpgsql as $$
begin
  perform pg_temp.as_user(pg_temp.id(k));
  perform public.share_progress(p_companies => companies);
end $$;

create function pg_temp.co(id text, nm text, trade text, city text, cc text, price int, staff int) returns jsonb language sql as $$
  select jsonb_build_object('id', id, 'name', nm, 'trade', trade, 'city', city, 'countryCode', cc, 'health', 'steady', 'priceLevel', price, 'staff', staff);
$$;

select pg_temp.share('me', jsonb_build_array(pg_temp.co('own.1', 'My Bakery', 'Bakery', 'Oslo', 'NO', 0, 4)));
select pg_temp.share('near', jsonb_build_array(pg_temp.co('own.1', 'Oslo Bread', 'Bakery', 'Oslo', 'NO', -1, 12),
                                               pg_temp.co('own.2', 'Oslo Garage', 'Garage', 'Oslo', 'NO', 1, 3)));
select pg_temp.share('far', jsonb_build_array(pg_temp.co('own.1', 'Bergen Bread', 'Bakery', 'Bergen', 'NO', 1, 30)));
select pg_temp.share('abroad', jsonb_build_array(pg_temp.co('own.1', 'Stockholm Bread', 'Bakery', 'Stockholm', 'SE', 0, 5)));
select pg_temp.share('hidden', jsonb_build_array(pg_temp.co('own.1', 'Quiet Bread', 'Bakery', 'Oslo', 'NO', 0, 6)));
select pg_temp.share('blocked', jsonb_build_array(pg_temp.co('own.1', 'Blocked Bread', 'Bakery', 'Oslo', 'NO', 0, 6)));
insert into public.blocks (blocker_id, blocked_id) values (pg_temp.id('me'), pg_temp.id('blocked'));

-- Only signed-in players with a profile reach the call; the helper stays closed.
do $$
begin
  if has_function_privilege('anon', 'public.market_competitors(text, text, text)', 'execute') then raise exception 'anon may call market_competitors'; end if;
  if not has_function_privilege('authenticated', 'public.market_competitors(text, text, text)', 'execute') then raise exception 'a player may not call it'; end if;
  if has_function_privilege('authenticated', 'private.market_competitor_json(uuid, public.companies_public, public.profiles, boolean)', 'execute') then
    raise exception 'the helper is open to players';
  end if;
  set local role anon;
  perform pg_temp.expect_error($q$select public.market_competitors('Bakery', 'Oslo', 'NO')$q$, 'permission denied');
  reset role;
  perform set_config('request.jwt.claim.sub', '', true);
  set local role authenticated;
  perform pg_temp.expect_error($q$select public.market_competitors('Bakery', 'Oslo', 'NO')$q$, 'not_signed_in');
  reset role;
  perform pg_temp.as_user(gen_random_uuid());
  perform pg_temp.expect_error($q$select public.market_competitors('Bakery', 'Oslo', 'NO')$q$, 'not_signed_in');
end $$;

-- The list: the same trade in the same country, the viewer's own city first, without the viewer, other trades, other countries
-- or blocked players; a private owner's company is listed without the owner. Fake players are off here, so nothing is filled.
do $$
declare r jsonb; names text[]; x jsonb;
begin
  insert into public.world_flags (key, value) values ('fakes_removed', 'true'::jsonb) on conflict (key) do update set value = 'true'::jsonb;
  perform pg_temp.as_user(pg_temp.id('me'));
  set local role authenticated;
  r := public.market_competitors('bakery', 'oslo', 'no');
  reset role;
  select array_agg(e ->> 'name' order by o) into names from jsonb_array_elements(r) with ordinality as t(e, o);
  if names <> array['Oslo Bread', 'Quiet Bread', 'Bergen Bread'] then raise exception 'wrong list: %', names; end if;
  x := r -> 0;
  if x ->> 'priceLevel' <> '-1' or x ->> 'staff' <> '12' or x ->> 'sameCity' <> 'true' or x -> 'owner' ->> 'displayName' <> 'Oslo Baker'
     or x -> 'owner' ->> 'id' <> pg_temp.id('near')::text or coalesce(x -> 'owner' ->> 'code', '') = '' then
    raise exception 'the nearest competitor reads wrong: %', x;
  end if;
  if r -> 2 ->> 'sameCity' <> 'false' or r -> 2 ->> 'priceLevel' <> '1' or r -> 2 ->> 'staff' <> '30' then raise exception 'the far one reads wrong: %', r -> 2; end if;
  if jsonb_typeof(r -> 1 -> 'owner') <> 'null' then raise exception 'a private owner is shown: %', r -> 1; end if;
  for x in select * from jsonb_array_elements(r) loop
    if x ? 'ownerId' or x ? 'companyKey' or x ? 'isBot' or x ? 'bot' or x -> 'owner' ? 'privacy' or x -> 'owner' ? 'level' then
      raise exception 'more than the public fields: %', x;
    end if;
  end loop;
  perform pg_temp.expect_error($q$select public.market_competitors('', 'Oslo', 'NO')$q$, 'invalid_market');
  perform pg_temp.expect_error($q$select public.market_competitors('Bakery', 'Oslo', 'Norway')$q$, 'invalid_market');
  if jsonb_array_length(public.market_competitors('Brewery', 'Oslo', 'NO')) <> 0 then raise exception 'a market nobody is in has companies'; end if;
end $$;

-- While fake players are on, a thin market is filled by them: same answer every call, owners shown, nothing written, no marks.
do $$
declare a jsonb; b jsonb; n_before int; n_after int; x jsonb; fills int;
begin
  delete from public.world_flags where key = 'fakes_removed';
  n_before := (select count(*) from public.companies_public);
  perform pg_temp.as_user(pg_temp.id('me'));
  a := public.market_competitors('Bakery', 'Oslo', 'NO');
  b := public.market_competitors('Bakery', 'Oslo', 'NO');
  n_after := (select count(*) from public.companies_public);
  if n_before <> n_after then raise exception 'reading the market wrote companies'; end if;
  if a <> b then raise exception 'the fill changes between calls'; end if;
  select count(*) into fills from jsonb_array_elements(a) e where e -> 'owner' ->> 'id' in (select id::text from mc_cast where k like 'bot%');
  if fills < 1 or jsonb_array_length(a) > 6 then raise exception 'the fill is % in a list of %', fills, jsonb_array_length(a); end if;
  for x in select e from jsonb_array_elements(a) e where e -> 'owner' ->> 'id' in (select id::text from mc_cast where k like 'bot%') loop
    if x ->> 'city' <> 'Oslo' or x ->> 'trade' <> 'Bakery' or x ->> 'countryCode' <> 'NO' or (x ->> 'staff')::int < 2
       or (x ->> 'priceLevel')::int not between -1 and 1 or x ->> 'sameCity' <> 'true' then
      raise exception 'a fill company reads wrong: %', x;
    end if;
  end loop;
  -- Fill owners come from the market's own country.
  if exists (select 1 from jsonb_array_elements(public.market_competitors('Bakery', 'Bergen', 'SE')) e where e -> 'owner' ->> 'id' in (select id::text from mc_cast where k like 'bot%')) then
    raise exception 'fake players from Norway filled a Swedish market';
  end if;
end $$;

-- What the app sends is checked; a price level or staff out of range is refused and nothing changes.
do $$
begin
  perform pg_temp.as_user(pg_temp.id('near'));
  perform pg_temp.expect_error(format('select public.share_progress(p_companies => %L)', jsonb_build_array(pg_temp.co('own.1', 'Oslo Bread', 'Bakery', 'Oslo', 'NO', 2, 12))), 'invalid_progress');
  perform pg_temp.expect_error(format('select public.share_progress(p_companies => %L)',
    jsonb_build_array(pg_temp.co('own.1', 'Oslo Bread', 'Bakery', 'Oslo', 'NO', 0, 12) || '{"staff": -3}'::jsonb)), 'invalid_progress');
  if (select price_level from public.companies_public where owner_id = pg_temp.id('near') and company_key = 'own.1') <> -1 then raise exception 'a refused update changed the company'; end if;
  -- An older app that sends neither keeps working, with the defaults.
  perform public.share_progress(p_companies => '[{"id": "own.1", "name": "Oslo Bread", "trade": "Bakery", "city": "Oslo", "countryCode": "NO", "health": "growing"}]'::jsonb);
  if (select price_level::text || '/' || staff from public.companies_public where owner_id = pg_temp.id('near') and company_key = 'own.1') <> '0/0' then
    raise exception 'an older app''s company did not take the defaults';
  end if;
end $$;

-- Calls are capped per day.
do $$
declare i int;
begin
  perform pg_temp.as_user(pg_temp.id('far'));
  for i in 1..400 loop perform public.market_competitors('Bakery', 'Bergen', 'NO'); end loop;
  perform pg_temp.expect_error($q$select public.market_competitors('Bakery', 'Bergen', 'NO')$q$, 'rate_limited');
end $$;
