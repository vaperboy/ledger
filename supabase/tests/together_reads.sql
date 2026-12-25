\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 100000000000);
  return u;
end $$;
create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;
create function pg_temp.spot(p_area int, p_kind text default 'emptyPlot') returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = p_area and p.kind = p_kind and p.role not in ('home', 'public') and not p.starter
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) and not exists (select 1 from private.city_popups x where x.place_id = p.id and not x.done)
     and not exists (select 1 from public.city_places q where q.country_code = p.country_code and q.city_id = p.city_id and q.area = p.area and q.block = p.block and q.kind = 'house' and p_kind = 'noiseless')
   order by p.block, p.lot limit 1;
$$;
create function pg_temp.own(u uuid, p_place text, p_company text default null, p_floors int default null) returns text language plpgsql as $$
begin
  insert into public.city_holds (place_id, owner_id, tenure, source, company_key, billed_until, built_kind, built_floors, built_ready_at)
    values (p_place, u, 'own', 'city', p_company, now() + interval '4 days', case when p_floors is not null then 'shop' end, p_floors, case when p_floors is not null then now() - interval '1 minute' end);
  return p_place;
end $$;
create function pg_temp.firm(u uuid, k text, p_trade text) returns text language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, initcap(k), p_trade, 'oslo', 'NO') returning k;
$$;
create function pg_temp.bal(u uuid) returns numeric language sql as $$ select private.money_balance(u); $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Reads'); ben uuid := pg_temp.mk('Ben Reads'); cat uuid := pg_temp.mk('Cat Reads');
  r jsonb; q jsonb; mall text; plot text; n bigint; w jsonb;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  perform pg_temp.firm(ben, 'benmart', 'grocery');
  insert into public.device_tokens (token, user_id, environment, categories)
    select replace(u::text, '-', '') || replace(u::text, '-', ''), u, 'production', array['property'] from unnest(array[ann, ben, cat]) u;
  mall := pg_temp.own(ann, pg_temp.spot(4), null, 8);
  select private.together_floor(p, h) / 2 into n from public.city_places p join public.city_holds h on h.place_id = p.id where p.id = mall;
  w := public.centre_quote(mall, 5);
  perform public.centre_open(mall, 'Read Mall', 5, (w ->> 'unitRent')::bigint, (w ->> 'anchorRent')::bigint);
  r := public.centre_list('NO', 'oslo');
  if jsonb_array_length(r) <> 1 or r -> 0 ->> 'name' <> 'Read Mall' or (r -> 0 ->> 'occupied')::int <> 0 or not (r -> 0 ->> 'mine')::boolean then raise exception 'list wrong %', r; end if;
  if jsonb_array_length(public.centre_mine()) <> 0 then raise exception 'owner is not a tenant'; end if;
  perform pg_temp.as_user(ben);
  perform public.centre_rent(gen_random_uuid(), mall, 0, 'benmart');
  r := public.centre_mine();
  if jsonb_array_length(r) <> 1 or r -> 0 ->> 'companyKey' <> 'benmart' or (r -> 0 ->> 'unit')::int <> 0 or not (r -> 0 ->> 'anchored')::boolean or (r -> 0 ->> 'occupied')::int <> 1 then raise exception 'tenancy wrong %', r; end if;
  if (public.centre_list('NO', 'oslo') -> 0 ->> 'mine')::boolean then raise exception 'not mine'; end if;
  if not exists (select 1 from public.push_outbox where user_id = ann and page = 'city') then raise exception 'owner not told of a tenant'; end if;
  perform public.centre_leave(mall, 0);
  if jsonb_array_length(public.centre_mine()) <> 0 then raise exception 'tenancy stays'; end if;

  perform pg_temp.as_user(ann);
  plot := pg_temp.own(ann, pg_temp.spot(4));
  q := public.venture_quote(plot, 'house', 1, true);
  if (q ->> 'builderFee')::bigint <> (q ->> 'cost')::bigint * 12 / 100 or (q ->> 'loan')::bigint <> (q ->> 'cost')::bigint + (q ->> 'builderFee')::bigint then raise exception 'quote wrong %', q; end if;
  if (select built_kind from public.city_holds where place_id = plot) is not null then raise exception 'quote built something'; end if;
  r := public.venture_offer(plot, 'house', 1, ben, cat);
  if not exists (select 1 from public.push_outbox where user_id = ben and page = 'city') or not exists (select 1 from public.push_outbox where user_id = cat and page = 'city') then raise exception 'partners not told'; end if;
  if r ->> 'cost' <> q ->> 'cost' or r ->> 'loan' <> q ->> 'loan' or r ->> 'landValue' <> q ->> 'landValue' then raise exception 'offer differs from quote % %', r, q; end if;
  if r ->> 'closesAt' is null or r ->> 'buildingAt' is not null then raise exception 'offer times wrong %', r; end if;
  perform pg_temp.fails(format('select public.venture_quote(%L, ''house'', 1, true)', plot), 'venture_open');
  perform pg_temp.fails(format('select public.venture_quote(%L, ''house'', 1, true)', mall), 'unsuitable_place');
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.venture_quote(%L, ''house'', 1, true)', plot), 'not_held');
  update private.city_ventures set status = 'building' where place_id = plot;
  r := public.venture_mine() -> 0;
  if r ->> 'buildingAt' is null or r ->> 'closesAt' is not null then raise exception 'building times wrong %', r; end if;
end $$;
