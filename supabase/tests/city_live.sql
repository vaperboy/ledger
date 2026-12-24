\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000000);
  return u;
end $$;

create function pg_temp.seen(p_after bigint, p_ref text) returns boolean language sql as $$
  select exists (select 1 from jsonb_array_elements(public.live_since(p_after, array['city:NO.oslo']) -> 'events') e where e ->> 'topic' = 'city:NO.oslo' and e ->> 'ref' = p_ref);
$$;

do $$
declare ann uuid := pg_temp.mk('Ann Live'); ben uuid := pg_temp.mk('Ben Live'); place text; cur bigint; h jsonb; k text;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select p.id into place from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 4 and p.role not in ('home', 'public') and not p.starter
     and not exists (select 1 from public.city_holds x where x.place_id = p.id) order by p.block, p.lot limit 1;

  perform pg_temp.as_user(ben);
  cur := (public.live_since() ->> 'cursor')::bigint;

  perform pg_temp.as_user(ann);
  perform public.city_buy(gen_random_uuid(), place);
  perform pg_temp.as_user(ben);
  if not pg_temp.seen(cur, place) then raise exception 'a second player does not hear of a purchase'; end if;
  select x into h from jsonb_array_elements(public.city_browse('NO', 'oslo') -> 'holders') x where x ->> 'placeID' = place;
  if h is null or (h ->> 'mine')::boolean then raise exception 'the new owner is not on the map: %', h; end if;
  foreach k in array array['paid', 'cash', 'deposit', 'monthlyRent', 'arrears', 'profit', 'pay', 'customers', 'money'] loop
    if h ? k then raise exception 'private figure shown: %', k; end if;
  end loop;

  delete from public.live_feed;
  cur := 0;
  update public.city_holds set billed_until = billed_until + interval '1 day', arrears = 5 where place_id = place;
  if pg_temp.seen(cur, place) then raise exception 'private bookkeeping was broadcast'; end if;
  update public.city_holds set arrears = 0 where place_id = place;

  perform pg_temp.as_user(ann);
  perform public.city_ask(place, (select base_price from public.city_places where id = place));
  perform pg_temp.as_user(ben);
  if not pg_temp.seen(cur, place) then raise exception 'listing not heard'; end if;

  delete from public.live_feed;
  update public.city_holds set style_id = (select style_id from public.city_styles where country_code = 'NO' limit 1) where place_id = place;
  if not pg_temp.seen(cur, place) then raise exception 'colours not heard'; end if;

  delete from public.live_feed;
  delete from public.city_holds where place_id = place;
  if not pg_temp.seen(cur, place) then raise exception 'a freed place not heard'; end if;

  if exists (select 1 from jsonb_array_elements(public.live_since(0, array['city:NO.bergen']) -> 'events') e where e ->> 'topic' = 'city:NO.oslo') then
    raise exception 'another town heard it';
  end if;
end $$;
