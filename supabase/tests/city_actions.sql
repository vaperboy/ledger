\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, age interval default '40 days') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - age, now());
  perform pg_temp.fund(u, 1000000000000);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.free(p_area int, p_skip int default 0, p_kind text default null) returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = p_area and (p_kind is null or p.kind = p_kind)
     and p.role not in ('home', 'public') and not p.starter and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.block, p.lot offset p_skip limit 1;
$$;

create function pg_temp.spare(p_area int) returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = p_area and p.role not in ('home', 'public') and not p.starter
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.block desc, p.lot desc limit 1;
$$;

create function pg_temp.lease(place text, k uuid default gen_random_uuid()) returns jsonb language sql as $$
  select public.city_lease(k, place);
$$;

create function pg_temp.pay_month(u uuid) returns jsonb language plpgsql as $$
declare was text := current_setting('request.jwt.claim.sub', true); r jsonb; m int; w int;
begin
  select month, week into m, w from private.rent_months where owner_id = u order by month desc limit 1;
  perform set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
  r := public.rent_month(coalesce(m + 1, 24321), coalesce(w + 5, 5));
  perform set_config('request.jwt.claim.sub', coalesce(was, ''), true);
  return r;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann City'); ben uuid := pg_temp.mk('Ben City'); kid uuid := pg_temp.mk('Kid City', '0 days');
  r jsonb; r2 jsonb; p1 text; p2 text; p3 text; p4 text; k1 uuid := gen_random_uuid(); k2 uuid := gen_random_uuid(); bal numeric; n bigint; i int; base bigint; rent bigint;
  open_places int; blocks int; item bigint; start timestamptz := now();
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';

  perform pg_temp.as_user(null);
  perform pg_temp.fails('select public.city_browse(''NO'', ''oslo'')', 'not_signed_in');
  perform pg_temp.fails('select public.city_mine()', 'not_signed_in');
  perform pg_temp.fails(format('select public.city_lease(%L, ''NO.oslo.1.0.0.0'')', k1), 'not_signed_in');

  perform pg_temp.as_user(ann);
  perform pg_temp.fails('select public.city_browse(''NO'', ''atlantis'')', 'invalid_city');
  perform pg_temp.fails('select public.city_browse(''NO'', ''bergen'')', 'city_closed');
  perform pg_temp.fails('select pg_temp.lease(''NO.bergen.1.2.0.0'')', 'city_closed');
  r := public.city_list('NO');
  if r -> 'cities' -> 0 ->> 'city' <> 'oslo' or (select count(*) from jsonb_array_elements(r -> 'cities') c where (c ->> 'open')::boolean) <> 1 then raise exception 'start city wrong %', r; end if;
  perform pg_temp.fails('select public.city_admin_tax(''NO'', ''oslo'', 1, 200)', 'not_admin');
  r := public.city_browse('NO', 'oslo');
  if jsonb_array_length(r -> 'areas') <> 6 or jsonb_array_length(r -> 'holders') <> 0 then raise exception 'browse wrong %', r; end if;
  perform pg_temp.fails('select pg_temp.lease(''NO.oslo.1.0.999.0'')', 'invalid_place');
  perform pg_temp.fails('select pg_temp.lease(''nonsense'')', 'invalid_place');

  p1 := pg_temp.free(2);
  select base_rent, base_price into rent, base from public.city_places where id = p1;
  bal := private.money_balance(ann);
  r := pg_temp.lease(p1, k1);
  if (r ->> 'charged')::bigint <> rent * 4 or (r ->> 'monthlyRent')::bigint <> rent or (r ->> 'duplicate')::boolean then raise exception 'lease wrong % %', r, rent; end if;
  if private.money_balance(ann) <> bal - rent * 4 then raise exception 'lease charged % instead of %', bal - private.money_balance(ann), rent * 4; end if;
  r2 := pg_temp.lease(p1, k1);
  if not (r2 ->> 'duplicate')::boolean or private.money_balance(ann) <> bal - rent * 4 or (select count(*) from public.city_holds) <> 1 then raise exception 'retry charged twice %', r2; end if;
  perform pg_temp.fails(format('select pg_temp.lease(%L, %L)', pg_temp.free(2), k1), 'invalid_request');
  perform pg_temp.fails(format('select public.city_ask(%L, 1000)', p1), 'not_owned');

  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select pg_temp.lease(%L)', p1), 'place_taken');
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', p1), 'place_taken');
  perform pg_temp.fails(format('select public.city_give_up(gen_random_uuid(), %L)', p1), 'not_held');
  perform pg_temp.fails(format('select public.city_use(%L, null)', p1), 'not_held');
  perform pg_temp.fails(format('select public.city_link(%L, ''building'', 1)', p1), 'not_held');

  insert into public.player_accounts (owner_id, currency, cash, net_worth, grace_week) values (kid, 'NOK', 1000000000000, 1000000000000, 3)
    on conflict (owner_id) do update set grace_week = 3;
  perform pg_temp.as_user(kid);
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', pg_temp.free(2)), 'in_grace');

  perform pg_temp.as_user(ann);
  p2 := pg_temp.free(0);
  select base_price into base from public.city_places where id = p2;
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L, %s)', p2, base - 1), 'price_changed');
  bal := private.money_balance(ann);
  r := public.city_buy(k2, p2, base);
  if (r ->> 'charged')::bigint <> base or private.money_balance(ann) <> bal - base then raise exception 'buy wrong %', r; end if;
  if not (public.city_buy(k2, p2, base) ->> 'duplicate')::boolean or private.money_balance(ann) <> bal - base then raise exception 'buy retry charged twice'; end if;

  perform pg_temp.fails(format('select public.city_ask(%L, %s)', p2, base * 2 + 1), 'outside_band');
  perform pg_temp.fails(format('select public.city_ask(%L, %s)', p2, base / 2 - 1), 'outside_band');
  perform public.city_ask(p2, base * 3 / 2);

  perform pg_temp.as_user(ben);
  if not exists (select 1 from jsonb_array_elements(public.city_browse('NO', 'oslo', 0) -> 'holders') h where h ->> 'placeID' = p2 and (h ->> 'askPrice')::bigint = base * 3 / 2 and not (h ->> 'mine')::boolean) then
    raise exception 'offer not shown';
  end if;
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L, %s)', p2, base), 'price_changed');
  update public.city_holds set ask_price = base * 9 where place_id = p2;
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', p2), 'outside_band');
  update public.city_holds set ask_price = base * 3 / 2 where place_id = p2;
  bal := private.money_balance(ann);
  n := private.money_balance(ben);
  r := public.city_buy(gen_random_uuid(), p2, base * 2);
  if (select owner_id from public.city_holds where place_id = p2) <> ben then raise exception 'sale did not move'; end if;
  if private.money_balance(ben) <> n - base * 3 / 2 then raise exception 'buyer paid wrong'; end if;
  if private.money_balance(ann) <> bal + base * 3 / 2 - ceil(private.pm_fee(base * 3 / 2)) then raise exception 'seller got wrong %', private.money_balance(ann) - bal; end if;
  if (select count(*) from public.settlements where recipient_id = ann and kind = 'city_sale' and meta ->> 'release' = p2) <> 1 then raise exception 'seller not told'; end if;

  bal := private.money_balance(ben);
  r := public.city_give_up(k1, p2);
  if (r ->> 'returned')::bigint <> base * 85 / 100 or private.money_balance(ben) <> bal + base * 85 / 100 then raise exception 'sell back wrong %', r; end if;
  if not (public.city_give_up(k1, p2) ->> 'duplicate')::boolean or private.money_balance(ben) <> bal + base * 85 / 100 then raise exception 'sell back twice'; end if;

  perform pg_temp.as_user(ann);
  select blocks_count.blocks into blocks from (select a.blocks from public.city_areas a where a.country_code = 'NO' and a.city_id = 'oslo' and a.area = 4) blocks_count;
  if blocks is null then perform private.city_open('NO', 'oslo', 4); end if;
  select a.blocks into blocks from public.city_areas a where a.country_code = 'NO' and a.city_id = 'oslo' and a.area = 4;
  open_places := blocks * 4;
  for i in 1 .. open_places / 2 loop
    insert into public.city_holds (place_id, owner_id, tenure, source, billed_until, empty_since) values (pg_temp.spare(4), ann, 'own', 'city', now() + interval '4 days', now());
  end loop;
  p3 := pg_temp.free(4);
  select base_price, base_rent into base, rent from public.city_places where id = p3;
  r := public.city_browse('NO', 'oslo', 4) -> 'areas' -> 0;
  if (r ->> 'priceMultiplier')::bigint < 10000 or (r ->> 'landTaxPpm')::bigint <> 10000 + 60000 * (open_places / 2) / greatest(open_places, 40) then raise exception 'hoarding read wrong %', r; end if;
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L, %s)', p3, base), 'price_changed');
  r := pg_temp.lease(p3);
  if (r ->> 'monthlyRent')::bigint < rent * 10 then raise exception 'hoarder rents at normal price %', r; end if;
  perform pg_temp.as_user(ben);
  r := pg_temp.lease(pg_temp.free(4));
  if (r ->> 'monthlyRent')::bigint > rent * 3 then raise exception 'newcomer pays for the hoarder %', r; end if;

  perform pg_temp.as_user(ann);
  for i in 1 .. open_places loop
    exit when (select a.grow_at from public.city_areas a where a.country_code = 'NO' and a.city_id = 'oslo' and a.area = 4) is not null;
    insert into public.city_holds (place_id, owner_id, tenure, source, billed_until, empty_since) values (pg_temp.spare(4), ann, 'own', 'city', now() + interval '4 days', now());
    perform private.city_grow('NO', 'oslo', 4);
  end loop;
  if (select a.grow_at from public.city_areas a where a.country_code = 'NO' and a.city_id = 'oslo' and a.area = 4) is null then raise exception 'no new street was planned'; end if;
  if ((select count(*) from public.city_holds h join public.city_places p on p.id = h.place_id where p.area = 4 and p.city_id = 'oslo') + private.city_state_places('NO', 'oslo', 4)) * 100 < 89 * open_places then raise exception 'grew too early'; end if;
  update public.city_areas set grow_at = now() where country_code = 'NO' and city_id = 'oslo' and area = 4;
  perform private.city_grow('NO', 'oslo', 4);
  if (select a.blocks from public.city_areas a where a.country_code = 'NO' and a.city_id = 'oslo' and a.area = 4) <= blocks then raise exception 'area did not grow'; end if;

  update public.city_holds set empty_since = now() - interval '29 days' where place_id = p1;
  perform public.city_browse('NO', 'oslo', 2);
  if not exists (select 1 from public.city_holds where place_id = p1) then raise exception 'lease ended too early'; end if;
  update public.city_holds set empty_since = now() - interval '31 days' where place_id = p1;
  bal := private.money_balance(ann);
  select deposit into n from public.city_holds where place_id = p1;
  perform public.city_browse('NO', 'oslo', 2);
  if exists (select 1 from public.city_holds where place_id = p1) or private.money_balance(ann) <> bal + n then raise exception 'empty lease did not return'; end if;

  perform pg_temp.as_user(ben);
  p4 := pg_temp.free(1);
  perform pg_temp.lease(p4);
  select monthly_rent into rent from public.city_holds where place_id = p4;
  update public.city_holds set billed_until = now() - interval '1 minute' where place_id = p4;
  perform pg_temp.pay_month(ben);
  bal := private.money_balance(ben);
  perform public.city_mine();
  if private.money_balance(ben) <> bal then raise exception 'the server clock must not bill rent'; end if;
  perform pg_temp.pay_month(ben);
  if private.money_balance(ben) > bal - rent then raise exception 'rent not billed'; end if;
  perform pg_temp.set_wallet(ben, 0);
  perform pg_temp.pay_month(ben);
  perform pg_temp.pay_month(ben);
  if not exists (select 1 from public.city_holds where place_id = p4) then raise exception 'two missed months must not end the lease'; end if;
  perform pg_temp.pay_month(ben);
  if exists (select 1 from public.city_holds where place_id = p4) then raise exception 'unpaid lease kept'; end if;

  perform pg_temp.fund(ben, 1000000000000);
  p4 := pg_temp.free(2);
  perform public.city_buy(gen_random_uuid(), p4);
  perform public.city_link(p4, 'building', 77);
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (ben, 'building', 77, 1, 1000);
  r := pg_temp.pmc('buildingForSale', 'NO', null, '[{"kind":"building","id":77}]', 1, 1000, null, null, 1000);
  perform pg_temp.fails(format('select public.city_give_up(gen_random_uuid(), %L)', p4), 'place_listed');
  perform pg_temp.fails(format('select public.city_ask(%L, (select base_price from public.city_places where id = %L))', p4, p4), 'place_listed');
  perform pg_temp.as_user(ann);
  perform pg_temp.pmb((r ->> 'id')::uuid, gen_random_uuid(), null);
  select item_id into item from public.player_holdings where owner_id = ann and kind = 'building';
  if (select owner_id from public.city_holds where place_id = p4) <> ann or (select item_id from public.city_holds where place_id = p4) <> item then raise exception 'building sale did not move the place'; end if;

  p4 := pg_temp.free(2);
  bal := private.money_balance(ann);
  r := private.dispatch('city_lease', jsonb_build_object('place', p4, 'price', 1, 'monthlyRent', 1), 'req-city-1');
  if (r ->> 'monthlyRent')::bigint < (select base_rent from public.city_places where id = p4) then raise exception 'client amount was believed %', r; end if;
  if not (private.dispatch('city_lease', jsonb_build_object('place', p4, 'price', 1, 'monthlyRent', 1), 'req-city-1') ->> 'duplicate')::boolean then raise exception 'wrapped retry charged'; end if;
  if private.money_balance(ann) <> bal - (r ->> 'charged')::bigint then raise exception 'wrapped lease charged wrong'; end if;
  if not ('city_lease' = any (private.money_ops()) and 'city_buy' = any (private.money_ops())) then raise exception 'city writes are not money writes'; end if;

  if jsonb_array_length(public.export_my_data() -> 'city') < 1 then raise exception 'export misses the city'; end if;
end $$;

create function pg_temp.company(u uuid, k text, p_trade text, p_city text default 'Oslo') returns void language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, 'Firm ' || k, p_trade, p_city, 'NO');
$$;

do $$
declare old uuid := pg_temp.mk('Old Timer', '200 days'); other uuid := pg_temp.mk('Other Old', '200 days'); late uuid; r jsonb; bal numeric; first text; cafe public.city_trades; p public.city_places;
begin
  select * into cafe from public.city_trades where trade = 'cafe';
  perform pg_temp.company(old, 'own.1', cafe.name);
  perform pg_temp.company(old, 'own.2', cafe.name, 'Bergen');
  perform pg_temp.company(other, 'own.7', cafe.name);
  perform private.city_snapshot_companies();
  perform pg_temp.company(old, 'own.9', cafe.name);
  perform private.city_is_open('NO', 'oslo');
  insert into public.city_opened (country_code, city_id) values ('NO', 'bergen') on conflict do nothing;

  perform pg_temp.as_user(old);
  bal := private.money_balance(old);
  r := public.city_register(jsonb_build_array(
    jsonb_build_object('company', 'own.1', 'kind', 'building', 'id', 2, 'area', 0, 'place', 'NO.oslo.1.0.0.0', 'tenure', 'own', 'floorM2', 1000000, 'landM2', 1000000, 'trade', 'hotel'),
    'own.2', 'own.1', 'own.7', 'own.9', 'own.404',
    jsonb_build_object('kind', 'plot', 'id', 5, 'area', 3, 'place', 'NO.oslo.1.3.0.0', 'tenure', 'own')));
  if jsonb_array_length(r -> 'placements') <> 2 or (r ->> 'skipped')::int <> 3 then raise exception 'register wrong %', r; end if;
  if private.money_balance(old) <> bal then raise exception 'register moved money'; end if;
  if (select count(*) from public.city_holds where owner_id = old) <> 2 then raise exception 'more than one place per known company'; end if;
  if exists (select 1 from public.city_holds where owner_id = old and (company_key not in ('own.1', 'own.2') or asset_kind is not null or tenure <> 'lease' or source <> 'saved')) then
    raise exception 'a claim of the client was believed';
  end if;
  if exists (select 1 from public.city_holds where owner_id = other) then raise exception 'another player was registered'; end if;
  for p in select q.* from public.city_places q join public.city_holds h on h.place_id = q.id where h.owner_id = old loop
    if coalesce(nullif(p.floor_m2, 0), p.land_m2) > cafe.m2 * 135 / 100 or not cafe.use = any (p.uses) then raise exception 'too large or unsuitable place % %', p.floor_m2, p.uses; end if;
  end loop;
  if (select p2.city_id from public.city_holds h join public.city_places p2 on p2.id = h.place_id where h.owner_id = old and h.company_key = 'own.2') <> 'bergen' then raise exception 'wrong city'; end if;

  r := public.city_register('["own.1", "own.2", "own.9"]');
  if not (r ->> 'duplicate')::boolean or (select count(*) from public.city_holds where owner_id = old) <> 2 then raise exception 'a second call gained something %', r; end if;

  select place_id into first from public.city_holds where owner_id = old and company_key = 'own.1';
  perform pg_temp.fails(format('select public.city_ask(%L, 1000)', first), 'not_owned');
  r := public.city_give_up(gen_random_uuid(), first);
  if (r ->> 'returned')::bigint <> 0 or private.money_balance(old) <> bal then raise exception 'a saved place was sold for money %', r; end if;
  if (public.city_register('["own.1"]') ->> 'duplicate')::boolean is not true or (select count(*) from public.city_holds where owner_id = old) <> 1 then raise exception 'registered again after giving up'; end if;

  late := pg_temp.mk('Late Joiner', '-1 days');
  perform pg_temp.as_user(late);
  perform pg_temp.fails('select public.city_register(''[]'')', 'city_register_closed');
end $$;

do $$
declare boss uuid := pg_temp.mk('Boss'); tax bigint; place text; bal numeric; bots int; real_before int; r jsonb; i int; spot record; open_places int;
begin
  insert into public.admins (user_id) values (boss) on conflict do nothing;
  perform pg_temp.as_user(boss);
  r := public.city_browse('NO', 'oslo', 2);
  place := pg_temp.free(2);
  perform public.city_buy(gen_random_uuid(), place);
  perform pg_temp.fails(format('select public.city_style(%L, ''victorian'')', place), 'invalid_style');
  if public.city_style(place, 'brick') ->> 'style' <> 'brick' or public.city_place(place) ->> 'style' <> 'brick' then raise exception 'style not set'; end if;
  perform pg_temp.as_user(pg_temp.mk('Passer By'));
  perform pg_temp.fails(format('select public.city_style(%L, ''brick'')', place), 'not_held');
  if public.city_place(place) ->> 'owner' <> 'Boss' then raise exception 'owner name missing'; end if;
  perform pg_temp.as_user(boss);
  perform public.city_admin_tax('NO', 'oslo', 2, 300);
  if (public.city_browse('NO', 'oslo', 2) -> 'areas' -> 0 ->> 'taxPercent')::int <> 300 then raise exception 'tax not set'; end if;
  select private.city_land_tax(p.base_price, private.city_held(boss, 'NO', 'oslo', 2), private.city_open_places('NO', 'oslo', 2), 0) * 3 into tax from public.city_places p where p.id = place;
  update public.city_holds set billed_until = now() - interval '1 second', company_key = null, empty_since = now() where place_id = place;
  bal := private.money_balance(boss);
  perform private.rent_city_one(boss, place);
  if private.money_balance(boss) <> bal - tax then raise exception 'area tax charged % instead of %', bal - private.money_balance(boss), tax; end if;

  if jsonb_array_length(public.city_units(place)) <> (select floors from public.city_places where id = place and floor_m2 > 0) then raise exception 'units wrong'; end if;
  if (select sum((u ->> 'floorM2')::bigint) from jsonb_array_elements(public.city_units(place)) u) <> (select floor_m2 from public.city_places where id = place) then raise exception 'unit area wrong'; end if;

  if not exists (select 1 from private.computer_players) then
    insert into private.computer_players (user_id, cp_key, country_code, slot, boldness, cash)
      select pg_temp.mk('Computer ' || c), 'cp-' || c || '-1', c, 0, 0.5, 0 from (values ('NO'), ('SE'), ('PL')) v (c);
  end if;
  select count(*) into real_before from public.city_holds where source <> 'bot';
  perform private.city_fill_one('NO', 'oslo');
  select count(*) into bots from private.city_fake;
  if bots = 0 or (select count(*) from public.city_holds h where not exists (select 1 from private.city_fake f where f.place_id = h.place_id)) <> real_before then raise exception 'bots did not fill the gaps'; end if;
  if private.city_fill_one('NO', 'oslo') <> 0 then raise exception 'bots fill twice'; end if;
  if exists (select 1 from private.city_fake f join public.city_places p on p.id = f.place_id where p.starter) then raise exception 'bots took a starter place'; end if;
  if exists (select 1 from public.settlements s join private.computer_players c on c.user_id = s.recipient_id) then raise exception 'computer players got notes'; end if;
  select p.id into place from private.city_fake f join public.city_places p on p.id = f.place_id order by p.floor_m2 desc limit 1;
  r := public.city_place(place);
  if r ->> 'owner' is null or r ->> 'company' is null or r ->> 'trade' is null or (r ->> 'landValue')::bigint + (r ->> 'buildingValue')::bigint <> (select base_price from public.city_places where id = place)
     or (r ->> 'customerCapacity')::int <> (r ->> 'floorM2')::int / 3 then raise exception 'place read wrong %', r; end if;
  if r ?| array['cash', 'profit', 'revenue', 'monthlyRent', 'deposit', 'arrears', 'paid'] or r::text ~* 'bot|computer_play|fake' and r ->> 'owner' !~ '^Computer' then raise exception 'private figures or a mark leaked %', r; end if;
  if exists (select 1 from jsonb_array_elements(public.city_browse('NO', 'oslo') -> 'holders') h where h ? 'source') then raise exception 'browse leaks the source'; end if;
  r := public.city_records('NO', 'oslo');
  if jsonb_array_length(r -> 'longestRunning') < 3 or r -> 'fastestGrowth' ->> 'company' is null or r -> 'oldestBuilding' ->> 'address' is null or r -> 'busiestStreet' ->> 'street' is null then
    raise exception 'records wrong %', r;
  end if;
  if private.city_occupancy('NO', 'oslo') >= 85 or private.city_open_next('NO') is not null or exists (select 1 from public.city_next) then raise exception 'bots made the city busy'; end if;

  delete from public.city_holds where place_id in (select place_id from private.city_fake);
  for i in 0 .. 5 loop
    perform private.city_open('NO', 'oslo', i);
    select a.blocks, private.city_border('NO', 'oslo', i) into spot from public.city_areas a join public.city_cities c on c.country_code = a.country_code and c.city_id = a.city_id
     where a.country_code = 'NO' and a.city_id = 'oslo' and a.area = i;
    perform private.city_make('NO', 'oslo', i, spot.blocks, spot.city_border);
    update public.city_areas set blocks = greatest(blocks, spot.city_border), grow_at = null where country_code = 'NO' and city_id = 'oslo' and area = i;
  end loop;
  for spot in select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and not p.starter and not exists (select 1 from public.city_holds h where h.place_id = p.id)
                order by private.city_hash(p.id) loop
    exit when private.city_occupancy('NO', 'oslo') >= 85;
    insert into public.city_holds (place_id, owner_id, tenure, source, billed_until, empty_since) values (spot.id, boss, 'own', 'city', now() + interval '4 days', now());
  end loop;
  if private.city_open_next('NO') is not null then raise exception 'the next city opened without notice'; end if;
  update public.city_next set opens_at = now() where country_code = 'NO' and city_id = 'bergen';
  if private.city_open_next('NO') <> 'bergen' then raise exception 'the next city did not open'; end if;
  perform public.city_browse('NO', 'bergen', 0);
  if private.city_open_next('NO') is not null or exists (select 1 from public.city_next) then raise exception 'a third city opened early'; end if;
end $$;

set local role authenticated;
do $$
begin
  begin insert into public.city_holds (place_id, owner_id, tenure, source) values ('NO.oslo.1.0.0.0', gen_random_uuid(), 'own', 'city'); raise exception 'client wrote a hold';
  exception when insufficient_privilege then null; end;
  begin update public.city_places set base_price = 1; raise exception 'client set a price';
  exception when insufficient_privilege then null; end;
  begin update public.city_rules set value = 0; raise exception 'client changed a rule';
  exception when insufficient_privilege then null; end;
  begin perform private.city_multiplier(1, 1); raise exception 'client reached private';
  exception when insufficient_privilege then null; end;
end $$;
reset role;
