\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
update public.player_market_rules set value = 0 where key = 'holdings.enforce';

create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, funds numeric default 1000000000000) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.set_wallet(u, funds);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.month(u uuid, m int, w int) returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return public.rent_month(m, w);
end $$;

create function pg_temp.spare(n int) returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 2 and p.role not in ('home', 'public')
     and p.kind = 'shopBuilding' and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.block, p.lot offset n limit 1;
$$;

create function pg_temp.hold(u uuid, place text, rent bigint) returns void language sql as $$
  insert into public.city_holds (place_id, owner_id, tenure, source, monthly_rent, deposit, billed_until, empty_since, company_key, since)
    values (place, u, 'lease', 'city', rent, rent * 3, now(), null, 'own.1', now() - interval '10 days');
$$;

do $$
declare ten uuid := pg_temp.mk('Month Tenant'); a text; b text; r jsonb; bal numeric; i int;
begin
  update public.player_market_rules set value = floor(extract(epoch from now() - interval '1 day')) where key = 'rent.months_from';
  perform pg_temp.as_user(ten);
  perform public.city_browse('NO', 'oslo');
  a := pg_temp.spare(0);
  perform pg_temp.hold(ten, a, 1000);
  bal := private.money_balance(ten);
  update public.city_holds set billed_until = now() - interval '60 days' where place_id = a;
  perform private.city_jobs();
  perform public.city_mine();
  if private.money_balance(ten) <> bal then raise exception 'the server clock charged rent: %', bal - private.money_balance(ten); end if;

  r := pg_temp.month(ten, 24321, 4);
  if not (r ->> 'accepted')::boolean or private.money_balance(ten) <> bal - 1000 then raise exception 'an old place pays one month, not the backlog %', r; end if;
  r := pg_temp.month(ten, 24321, 4);
  if (r ->> 'accepted')::boolean or r ->> 'reason' <> 'month_done' or private.money_balance(ten) <> bal - 1000 then raise exception 'a second claim for the month went through %', r; end if;
  r := pg_temp.month(ten, 24320, 3);
  if (r ->> 'accepted')::boolean or private.money_balance(ten) <> bal - 1000 then raise exception 'an earlier month went through %', r; end if;
  perform pg_temp.as_user(ten);
  perform pg_temp.fails('select public.rent_month(24322, 4)', 'implausible_rent_month');
  perform pg_temp.fails('select public.rent_month(24330, 8)', 'implausible_rent_month');
  perform pg_temp.month(ten, 24322, 9);
  if private.money_balance(ten) <> bal - 2000 then raise exception 'the next month was not taken once'; end if;

  perform pg_temp.set_wallet(ten, 0);
  perform pg_temp.month(ten, 24323, 13);
  perform pg_temp.month(ten, 24324, 18);
  if (select missed from public.city_holds where place_id = a) <> 2 then raise exception 'two missed months not counted'; end if;
  perform private.city_jobs();
  if (select missed from public.city_holds where place_id = a) <> 2 then raise exception 'being away counted a missed month'; end if;
  perform pg_temp.month(ten, 24325, 22);
  if exists (select 1 from public.city_holds where place_id = a) then raise exception 'three missed months did not lose the place'; end if;

  perform pg_temp.set_wallet(ten, 100000);
  b := pg_temp.spare(1);
  perform pg_temp.hold(ten, b, 1000);
  update public.city_holds set company_key = null, empty_since = now() - interval '24 days' where place_id = b;
  perform private.city_jobs();
  if not exists (select 1 from public.settlements where recipient_id = ten and kind = 'city_empty') then raise exception 'no warning before an empty place goes back'; end if;
  perform private.city_jobs();
  if (select count(*) from public.settlements where recipient_id = ten and kind = 'city_empty') <> 1 then raise exception 'warned twice'; end if;
  perform pg_temp.as_user(ten);
  r := public.city_mine();
  if (select h ->> 'returnsAt' from jsonb_array_elements(r -> 'holds') h where h ->> 'placeID' = b) is null then raise exception 'no return date %', r; end if;
  update public.city_holds set empty_since = now() - interval '31 days' where place_id = b;
  perform private.city_jobs();
  if exists (select 1 from public.city_holds where place_id = b) then raise exception 'an unused place stayed past thirty days'; end if;
end $$;

do $$
declare ann uuid := pg_temp.mk('Ann Landlord'); ben uuid := pg_temp.mk('Ben Renter'); p public.city_places; fair bigint; bal numeric; own numeric; r jsonb; lid uuid; lease uuid; w uuid; wp text;
begin
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  select * into p from public.city_places a where a.country_code = 'NO' and a.city_id = 'oslo' and a.floor_m2 > 0 and a.floors >= 2 and not exists (select 1 from public.city_holds h where h.place_id = a.id) order by a.id limit 1;
  insert into public.city_holds (place_id, owner_id, tenure, source, paid, billed_until) values (p.id, ann, 'own', 'player', 1, now());
  r := public.building_get(p.id);
  fair := (select (u ->> 'fair')::bigint from jsonb_array_elements(r -> 'units') u where (u ->> 'level')::int = 1 limit 1);
  perform public.building_offer(p.id, 1, 0, fair);
  perform pg_temp.as_user(ben);
  perform public.building_take(gen_random_uuid(), p.id, 1, 0, fair);
  own := private.money_balance(ann); bal := private.money_balance(ben);
  update private.building_floors set billed_until = now() - interval '60 days' where place_id = p.id;
  perform private.building_tick();
  if private.money_balance(ann) <> own then raise exception 'floor rent followed the server clock'; end if;
  update private.building_floors set since = now() - interval '2 days' where place_id = p.id;
  update public.player_market_rules set value = floor(extract(epoch from now() - interval '1 day')) where key = 'rent.months_from';
  perform pg_temp.month(ben, 24321, 4);
  if private.money_balance(ann) <> own + fair or private.money_balance(ben) <> bal - fair then raise exception 'the landlord is paid when the tenant pays'; end if;
  perform pg_temp.as_user(ann);
  r := public.building_end(p.id, 1, 0);
  if not exists (select 1 from private.building_floors where place_id = p.id and tenant_id = ben and notice_at is not null) then raise exception 'a paying tenant gets the usual notice'; end if;
  update private.building_floors set notice_at = null, since = now() - interval '40 days', paid_at = now() - interval '31 days' where place_id = p.id;
  r := public.building_get(p.id);
  if not (select (u ->> 'unpaid')::boolean from jsonb_array_elements(r -> 'units') u where (u ->> 'level')::int = 1 limit 1) then raise exception 'unpaid floor not shown'; end if;
  perform public.building_end(p.id, 1, 0);
  if exists (select 1 from private.building_floors where place_id = p.id and tenant_id = ben) then raise exception 'thirty unpaid days did not end the floor'; end if;

  perform pg_temp.as_user(ann);
  lid := (pg_temp.pmc('buildingForRent', 'NO', null, '[{"kind":"building","id":1}]', 1, 2000, 6, null, 2000) ->> 'id')::uuid;
  perform pg_temp.as_user(ben);
  lease := (public.player_market_start_lease(lid, gen_random_uuid()) ->> 'id')::uuid;
  own := private.money_balance(ann);
  update public.player_market_leases set started_at = now() - interval '60 days', paid_at = now() - interval '2 days' where id = lease;
  perform private.pm_settle_all_due();
  if private.money_balance(ann) <> own then raise exception 'lease rent followed the server clock'; end if;
  update public.player_market_rules set value = floor(extract(epoch from now() - interval '90 days')) where key = 'rent.months_from';
  delete from private.rent_months where owner_id = ben;
  perform pg_temp.month(ben, 24321, 4);
  if private.money_balance(ann) <> own then raise exception 'the signing month was taken twice'; end if;
  perform pg_temp.month(ben, 24322, 9);
  if private.money_balance(ann) <> own + 2000 then raise exception 'landlord not paid on the tenant month'; end if;
  perform pg_temp.as_user(ann);
  r := public.player_market_lease_notice(lease);
  if r ->> 'status' <> 'active' then raise exception 'notice to a paying tenant ended at once %', r; end if;
  update public.player_market_leases set started_at = now() - interval '60 days', paid_at = now() - interval '31 days' where id = lease;
  r := public.player_market_lease_notice(lease);
  if r ->> 'status' <> 'ended' or r ->> 'endReason' <> 'evicted' then raise exception 'thirty unpaid days did not end the lease %', r; end if;

  wp := (select id from public.city_places where country_code = 'NO' and city_id = 'oslo' and area = 3 and ('warehouse' = any (uses) or kind = 'warehouse') and not exists (select 1 from public.city_holds h where h.place_id = city_places.id) order by id limit 1);
  if wp is null then
    perform public.city_browse('NO', 'oslo', 3);
    wp := (select id from public.city_places where country_code = 'NO' and city_id = 'oslo' and area = 3 and ('warehouse' = any (uses) or kind = 'warehouse') and not exists (select 1 from public.city_holds h where h.place_id = city_places.id) order by id limit 1);
  end if;
  insert into public.city_holds (place_id, owner_id, tenure, source, billed_until) values (wp, ann, 'own', 'city', now());
  perform pg_temp.as_user(ann);
  w := public.warehouse_space_offer(wp, 500);
  perform pg_temp.as_user(ben);
  perform public.warehouse_space_take(w);
  bal := private.money_balance(ben);
  update public.warehouse_tenants set next_due = now() - interval '60 days';
  perform private.goods_deal_tick();
  if private.money_balance(ben) <> bal then raise exception 'warehouse rent followed the server clock'; end if;
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.warehouse_space_remove_idle(%L)', w), 'eviction_not_allowed');
  update public.warehouse_tenants set since = now() - interval '40 days', paid_at = now() - interval '31 days';
  if public.warehouse_space_remove_idle(w) <> 1 then raise exception 'unpaid warehouse tenant stayed'; end if;

  if has_function_privilege('anon', 'public.rent_month(int, int)', 'execute') or has_function_privilege('anon', 'public.rent_due()', 'execute') then raise exception 'anon can reach rent'; end if;
  if has_table_privilege('authenticated', 'private.rent_months', 'select') then raise exception 'rent months are open'; end if;
  if has_function_privilege('authenticated', 'private.rent_charge(uuid)', 'execute') then raise exception 'players can charge anyone'; end if;
end $$;
