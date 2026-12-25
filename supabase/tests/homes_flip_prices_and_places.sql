create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at, level) values (u, nm, true, 'NO', now() - interval '60 days', now(), 40);
  perform pg_temp.as_user(u);
  perform public.sync_player_account(jsonb_build_object('currency', 'NOK', 'cash', 200000, 'netWorth', 200000, 'gameWeek', 1, 'graceWeek', 0), '[]'::jsonb);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.fund(u uuid, amount numeric) returns void language sql as $$
  select private.money_post(private.money_wallet(u), amount - private.money_balance(u), 'test_fund', gen_random_uuid()::text);
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Flipper'); ben uuid := pg_temp.mk('Ben Builder'); cat uuid := pg_temp.mk('Cat Stranger');
  r jsonb; fa uuid; base jsonb; own jsonb; hired jsonb; w0 numeric; want numeric; place text; other text;
begin
  update public.profiles set level = 40;
  perform pg_temp.fund(ann, 1000000000);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country)
    values (ben, 'c1', 'Ben Roofs', 'construction', 'oslo', 'NO'), (ann, 'mine', 'Ann Pipes', 'plumber', 'oslo', 'NO'), (ben, 'c2', 'Ben Cafe', 'cafe', 'oslo', 'NO');

  perform pg_temp.as_user(ann);
  r := public.home_flips('NO');
  fa := (r -> 'offers' -> 0 ->> 'id')::uuid;
  update private.home_flip_faults set faults = '{damp,roof}' where flip_id = fa;
  perform public.home_flip_inspect(fa);
  perform public.home_flip_buy(fa);
  base := public.home_flip_plans(fa);
  own := public.home_flip_plans(fa, ann, 'mine');
  hired := public.home_flip_plans(fa, ben, 'c1');
  if (own -> 1 ->> 'labour')::numeric >= (hired -> 1 ->> 'labour')::numeric or (hired -> 1 ->> 'labour')::numeric >= (base -> 1 ->> 'labour')::numeric then
    raise exception 'labour: own % hired % local %', own -> 1, hired -> 1, base -> 1;
  end if;
  if (hired -> 1 ->> 'faultCost')::numeric >= (base -> 1 ->> 'faultCost')::numeric then raise exception 'a roofer fixes a roof cheaper'; end if;
  perform pg_temp.fails(format('select public.home_flip_plans(%L, %L, ''c2'')', fa, ben), 'not_found');
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.home_flip_plans(%L)', fa), 'not_found');

  perform pg_temp.as_user(ann);
  w0 := private.money_balance(ann);
  perform public.home_flip_start(fa, 2, ben, 'c1');
  want := (hired -> 1 ->> 'total')::numeric + (hired -> 1 ->> 'faultCost')::numeric;
  if w0 - private.money_balance(ann) <> want then raise exception 'charged %, shown %', w0 - private.money_balance(ann), want; end if;
  perform public.home_flip_stop(fa);
  w0 := private.money_balance(ann);
  perform public.home_flip_start(fa, 1, ann, 'mine');
  want := (own -> 0 ->> 'total')::numeric + (own -> 0 ->> 'faultCost')::numeric;
  if w0 - private.money_balance(ann) <> want then raise exception 'own charged %, shown %', w0 - private.money_balance(ann), want; end if;

  perform public.city_browse('NO', 'oslo');
  select id into place from public.city_places p where p.country_code = 'NO' and not p.starter and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by id limit 1;
  if place is null then raise exception 'no city places to test with'; end if;
  insert into public.friendships (requester_id, addressee_id, status) values (cat, ann, 'accepted');
  perform public.home_share('b501', jsonb_build_object('title', 'Hill View', 'placeID', place));
  perform pg_temp.as_user(cat);
  if public.home_at_place(place) <> 'null'::jsonb then raise exception 'a place nobody holds %', public.home_at_place(place); end if;
  insert into public.city_holds (place_id, owner_id, tenure, source) values (place, ann, 'own', 'city');
  r := public.home_at_place(place);
  if r ->> 'key' <> 'b501' or (r ->> 'ownerID')::uuid <> ann or r ->> 'name' <> 'Ann Flipper' then raise exception 'friend %', r; end if;
  perform pg_temp.as_user(ben);
  if public.home_at_place(place) <> 'null'::jsonb then raise exception 'a stranger got in'; end if;
  perform pg_temp.as_user(ann);
  if public.home_at_place(place) <> 'null'::jsonb then raise exception 'own home offered as a visit'; end if;
end $$;
