\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000);
  return u;
end $$;

create function pg_temp.firm(u uuid, k text, t text) returns void language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, k || ' AS', t, 'Oslo', 'NO');
$$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.job(u uuid, k text) returns uuid language plpgsql as $$
declare p public.city_places; made uuid;
begin
  select q.* into p from public.city_places q where q.country_code = 'NO' and q.city_id = 'oslo' and q.floors > 0
    and not exists (select 1 from public.city_service_jobs j where j.place_id = q.id) order by q.id limit 1;
  insert into public.city_service_jobs (place_id, owner_id, kind, expires_at) values (p.id, u, k, now() + interval '3 days') returning id into made;
  return made;
end $$;

create function pg_temp.abroad(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, cc, now() - interval '40 days', now());
  perform pg_temp.fund(u, 1000000000);
  return u;
end $$;

do $$
declare
  yen uuid := pg_temp.abroad('Yen Owner', 'JP'); usd uuid := pg_temp.abroad('Dollar Cleaner', 'US'); won uuid := pg_temp.abroad('Won Plumber', 'KR');
  j uuid; o uuid; d uuid; l uuid; bal numeric; theirs numeric; fee bigint; place text; w public.warehouse_spaces;
begin
  if private.wallet_currency(yen) <> 'JPY' or private.wallet_currency(usd) <> 'USD' or private.wallet_currency(won) <> 'KRW' then raise exception 'wallets'; end if;
  perform pg_temp.as_user(yen);
  perform public.city_browse('NO', 'oslo');
  perform pg_temp.firm(yen, 'own.1', 'cafe');
  perform pg_temp.firm(won, 'own.1', 'plumber');
  perform pg_temp.firm(usd, 'own.1', 'cleaning');

  j := pg_temp.job(yen, 'burstPipe');
  bal := private.money_balance(yen);
  fee := public.city_service_advertise(j);
  if fee <> 105 or private.money_balance(yen) <> bal - 105 then raise exception 'advert fee abroad % %', fee, bal - private.money_balance(yen); end if;
  perform pg_temp.as_user(won);
  o := public.city_service_bid(j, 'own.1', 2400);
  perform pg_temp.as_user(yen);
  bal := private.money_balance(yen); theirs := private.money_balance(won);
  perform public.city_service_answer(o, true);
  if private.money_balance(yen) <> bal - 2400 or private.money_balance(won) <> theirs + 2400 then raise exception 'job price % %', bal - private.money_balance(yen), private.money_balance(won) - theirs; end if;

  j := pg_temp.job(null, 'burstPipe');
  perform pg_temp.as_user(won);
  theirs := private.money_balance(won);
  perform public.city_service_bid(j, 'own.1', 2000);
  if private.money_balance(won) <> theirs + 2000 then raise exception 'government job %', private.money_balance(won) - theirs; end if;

  perform pg_temp.as_user(usd);
  bal := private.money_balance(usd);
  o := public.city_service_approach('own.1', yen, 'own.1', 'dirtyOffice', 1800);
  if private.money_balance(usd) <> bal - private.city_num('serviceOfferFee') then raise exception 'offer fee %', bal - private.money_balance(usd); end if;
  perform pg_temp.as_user(yen);
  perform public.city_service_answer(o, true);
  d := public.city_service_standing(o);
  update public.city_service_deals set next_due = now() where id = d;
  bal := private.money_balance(yen); theirs := private.money_balance(usd);
  perform private.city_service_deal_tick();
  if private.money_balance(yen) <> bal - 1800 or private.money_balance(usd) <> theirs + 1800 then raise exception 'weekly service'; end if;

  select id into place from public.city_places where country_code = 'NO' and city_id = 'oslo' and area = 3 order by id limit 1;
  insert into public.warehouse_spaces (owner_id, place_id, price) values (won, place, 5000) returning * into w;
  bal := private.money_balance(yen); theirs := private.money_balance(won);
  if not private.warehouse_space_charge(w, yen) then raise exception 'space refused'; end if;
  if private.money_balance(yen) <> bal - 5000 or private.money_balance(won) <> theirs + 5000 then raise exception 'warehouse rent'; end if;

  perform pg_temp.firm(won, 'own.9', 'realEstate');
  insert into public.home_listings (seller_id, request_id, building_id, design, class, country_code, city, title, currency, value, price, package, expires_at)
    select yen, gen_random_uuid(), 1, h.design, h.class, 'NO', 'oslo', 'Flat', 'JPY', 1000000, 1000000, '{}'::jsonb, now() + interval '3 days' from public.home_designs h order by h.design limit 1
    returning id into l;
  insert into public.city_agent_mandates (listing_id, seller_id, agent_id, agent_company, country_code, fee_mille, status) values (l, yen, won, 'own.9', 'NO', 20, 'accepted');
  bal := private.money_balance(yen); theirs := private.money_balance(won);
  update public.home_listings set status = 'sold', sold_at = now() where id = l;
  set constraints all immediate;
  if private.money_balance(yen) <> bal - 20000 or private.money_balance(won) <> theirs + 20000 then raise exception 'agent fee % %', bal - private.money_balance(yen), private.money_balance(won) - theirs; end if;
end $$;
