\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, age interval default '40 days') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - age, now());
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.claim(k uuid, m2 int, cc text default 'SG') returns jsonb language sql as $$
  select public.land_claim(k, cc, 'city', 'Centre', m2);
$$;

create function pg_temp.land(cc text default 'SG') returns jsonb language sql as $$
  select public.land_read(cc) -> 'countries' -> 0;
$$;

create function pg_temp.taken(cc text default 'SG') returns bigint language sql as $$
  select taken_m2 from public.land_countries where code = cc;
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Land'); ben uuid := pg_temp.mk('Ben Land'); cat uuid := pg_temp.mk('Cat Land'); late uuid := pg_temp.mk('Lea Late', '-200 days');
  k1 uuid := gen_random_uuid(); k2 uuid := gen_random_uuid(); k3 uuid := gen_random_uuid(); r jsonb; r2 jsonb; p1 uuid; p2 uuid; p3 uuid; n int; lid uuid; new_id bigint;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  update public.player_market_rules set value = 1 where key = 'land.claims_open';

  if (select count(*) from public.land_countries) <> (select count(*) from public.player_market_countries) then raise exception 'a country has no land'; end if;
  if private.land_total(243610) <> 48722000 or private.land_total(385207) <> 77041400 or private.land_total(9833517) <> 1966703400 or private.land_total(734) <> 2000000 then raise exception 'totals wrong'; end if;

  perform pg_temp.as_user(null);
  perform pg_temp.fails('select public.land_read()', 'not_signed_in');
  perform pg_temp.fails(format('select public.land_claim(%L, ''SG'', ''c'', ''d'', 600)', k1), 'not_signed_in');
  perform pg_temp.fails('select public.land_register(''[]'')', 'not_signed_in');
  perform pg_temp.fails('select public.land_mine()', 'not_signed_in');

  perform pg_temp.as_user(ann);
  if jsonb_array_length(public.land_read() -> 'countries') <> (select count(*) from public.land_countries) then raise exception 'read all wrong'; end if;
  r := pg_temp.land();
  if (r ->> 'totalM2')::bigint <> 2000000 or (r ->> 'takenM2')::bigint <> 0 or (r ->> 'leftM2')::bigint <> 2000000 or (r ->> 'priceFactor')::numeric <> 1 then raise exception 'empty read wrong %', r; end if;
  perform pg_temp.fails('select public.land_read(''XX'')', 'invalid_country');

  perform pg_temp.fails(format('select pg_temp.claim(%L, 199)', gen_random_uuid()), 'invalid_size');
  perform pg_temp.fails(format('select pg_temp.claim(%L, 100001)', gen_random_uuid()), 'invalid_size');
  perform pg_temp.fails(format('select pg_temp.claim(%L, 600, ''XX'')', gen_random_uuid()), 'invalid_country');
  perform pg_temp.fails('select public.land_claim(null, ''SG'', ''c'', ''d'', 600)', 'invalid_request');
  if pg_temp.taken() <> 0 then raise exception 'a refused claim took land'; end if;

  r := pg_temp.claim(k1, 100000);
  p1 := (r ->> 'plotID')::uuid;
  if r ->> 'status' <> 'held' or (r ->> 'priceFactor')::numeric <> 1 or (r ->> 'duplicate')::boolean or (r ->> 'leftM2')::bigint <> 1900000 or r ->> 'expiresAt' is null then raise exception 'claim wrong %', r; end if;
  r2 := pg_temp.claim(k1, 100000);
  if r2 ->> 'plotID' <> p1::text or not (r2 ->> 'duplicate')::boolean or pg_temp.taken() <> 100000 then raise exception 'retry claimed twice %', r2; end if;
  perform pg_temp.fails(format('select pg_temp.claim(%L, 700)', k1), 'invalid_request');

  r := public.land_confirm(p1, 11);
  if r ->> 'status' <> 'owned' or (r ->> 'itemID')::bigint <> 11 or (r ->> 'duplicate')::boolean then raise exception 'confirm wrong %', r; end if;
  if not (public.land_confirm(p1, 11) ->> 'duplicate')::boolean then raise exception 'confirm retry wrong'; end if;
  perform pg_temp.fails(format('select public.land_confirm(%L, 12)', p1), 'invalid_request');
  perform pg_temp.fails(format('select public.land_release(%L)', p1), 'land_owned');
  if pg_temp.claim(k1, 100000) ->> 'status' <> 'owned' or pg_temp.taken() <> 100000 then raise exception 'retry after confirm wrong'; end if;

  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.land_confirm(%L, 1)', p1), 'not_found');
  perform pg_temp.fails(format('select public.land_release(%L)', p1), 'not_found');

  update public.land_countries set taken_m2 = 1000000 where code = 'SG';
  r := pg_temp.claim(k2, 600);
  if (r ->> 'priceFactor')::numeric <> 2 then raise exception 'factor at half wrong %', r; end if;
  p2 := (r ->> 'plotID')::uuid;
  if public.land_release(p2) ->> 'status' <> 'released' or public.land_release(p2) ->> 'status' <> 'released' or pg_temp.taken() <> 1000000 then raise exception 'release wrong'; end if;
  if pg_temp.claim(k2, 600) ->> 'status' <> 'released' or pg_temp.taken() <> 1000000 then raise exception 'retry after release took land'; end if;
  perform pg_temp.fails(format('select public.land_confirm(%L, 1)', p2), 'land_hold_released');

  update public.land_countries set taken_m2 = 2000000 - 600 where code = 'SG';
  r := pg_temp.claim(k3, 600);
  p3 := (r ->> 'plotID')::uuid;
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select pg_temp.claim(%L, 600)', gen_random_uuid()), 'no_land_left');
  r := pg_temp.land();
  if (r ->> 'leftM2')::bigint <> 0 or (r ->> 'priceFactor')::numeric <> 3 then raise exception 'full read wrong %', r; end if;

  update public.land_plots set expires_at = now() - interval '1 minute' where id = p3;
  r := pg_temp.land();
  if (r ->> 'leftM2')::bigint <> 600 or (select status from public.land_plots where id = p3) <> 'expired' then raise exception 'hold did not expire %', r; end if;
  r := pg_temp.claim(gen_random_uuid(), 600);
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.land_confirm(%L, 21)', p3), 'land_hold_expired');
  update public.land_plots set status = 'released', expires_at = null where claimed_by = cat and status = 'held';
  if public.land_confirm(p3, 21) ->> 'status' <> 'owned' or pg_temp.taken() <> 2000000 then raise exception 'late confirm with room should work'; end if;

  update public.player_market_rules set value = 3 where key = 'land.claim_hour';
  perform pg_temp.as_user(cat);
  perform pg_temp.claim(gen_random_uuid(), 600, 'NO');
  perform pg_temp.claim(gen_random_uuid(), 600, 'NO');
  perform pg_temp.fails(format('select pg_temp.claim(%L, 600, ''NO'')', gen_random_uuid()), 'rate_limited');
  update public.player_market_rules set value = 10 where key = 'land.claim_hour';

  perform pg_temp.as_user(ann);
  if not (public.land_relink('plot', 11, 'building', 31) ->> 'linked')::boolean or not (public.land_relink('plot', 11, 'building', 31) ->> 'linked')::boolean then raise exception 'relink wrong'; end if;
  if (public.land_relink('plot', 999, 'building', 998) ->> 'linked')::boolean then raise exception 'relinked nothing'; end if;

  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (ann, 'building', 31, 1, 1000);
  r := pg_temp.pmc('buildingForSale', 'NO', null, '[{"kind":"building","id":31}]', 1, 1000, null, null, 1000);
  lid := (r ->> 'id')::uuid;
  perform pg_temp.fails('select public.land_give_back(''building'', 31)', 'land_listed');
  perform pg_temp.fails('select public.land_relink(''building'', 31, ''plot'', 32)', 'land_listed');
  n := pg_temp.taken();
  perform pg_temp.as_user(ben);
  perform private.money_post(private.money_wallet(ben), 1000000, 'test_fund', 'seed');
  perform pg_temp.pmb(lid, gen_random_uuid(), null);
  select item_id into new_id from public.player_holdings where owner_id = ben and kind = 'building';
  if (select owner_id from public.land_plots where id = p1) <> ben or (select item_id from public.land_plots where id = p1) <> new_id then raise exception 'sale did not move the land'; end if;
  if pg_temp.taken() <> n then raise exception 'a sale changed the taken land'; end if;
  perform pg_temp.as_user(ann);
  if pg_temp.claim(k1, 100000) ->> 'status' <> 'transferred' or pg_temp.taken() <> n then raise exception 'retry after sale claimed again'; end if;
  if jsonb_array_length(public.land_mine() -> 'plots') <> 0 then raise exception 'seller still has the plot'; end if;

  perform pg_temp.as_user(ben);
  if jsonb_array_length(public.export_my_data() -> 'land') < 2 then raise exception 'export misses land'; end if;
  r := public.land_give_back('building', new_id);
  if not (r ->> 'released')::boolean or (r ->> 'm2')::int <> 100000 or pg_temp.taken() <> n - 100000 then raise exception 'give back wrong %', r; end if;
  if (public.land_give_back('building', new_id) ->> 'released')::boolean then raise exception 'gave back twice'; end if;

  select taken_m2 into n from public.land_countries where code = 'SG';
  delete from auth.users where id = ben;
  if pg_temp.taken() <> n - 600 or exists (select 1 from public.land_plots where owner_id = ben) then raise exception 'deletion did not free the land'; end if;

  update public.land_countries set taken_m2 = 2000000 where code = 'SG';
  perform pg_temp.as_user(late);
  perform pg_temp.fails('select public.land_register(''[{"kind":"plot","id":1,"country":"SG","city":"c","district":"d","m2":600}]'')', 'land_register_closed');
  perform pg_temp.as_user(ann);
  perform pg_temp.fails('select public.land_register(''{}'')', 'invalid_request');
  perform pg_temp.fails('select public.land_register(''[{"kind":"plot","id":1,"country":"XX","city":"c","district":"d","m2":600}]'')', 'invalid_request');
  perform pg_temp.fails('select public.land_register(''[{"kind":"car","id":1,"country":"SG","city":"c","district":"d","m2":600}]'')', 'invalid_request');
  if (public.land_register('[]') ->> 'accepted')::int <> 0 or (public.land_mine() ->> 'registered')::boolean then raise exception 'an empty list used the one call'; end if;
  r := public.land_register('[{"kind":"plot","id":1,"country":"SG","city":"c","district":"d","m2":250},
    {"kind":"building","id":2,"country":"SG","city":"c","district":"d","m2":99999.5},
    {"kind":"plot","id":3,"country":"SG","city":"c","district":"d","m2":100001},
    {"kind":"plot","id":4,"country":"SG","city":"c","district":"d","m2":100000},
    {"kind":"plot","id":1,"country":"SG","city":"c","district":"d","m2":250}]');
  if (r ->> 'accepted')::int <> 2 or (r ->> 'acceptedM2')::bigint <> 100250 or (r ->> 'skipped')::int <> 3 then raise exception 'register wrong %', r; end if;
  r2 := public.land_register('[{"kind":"plot","id":9,"country":"SG","city":"c","district":"d","m2":600}]');
  if not (r2 ->> 'duplicate')::boolean or (r2 ->> 'acceptedM2')::bigint <> 100250 then raise exception 'register not idempotent %', r2; end if;
  r := pg_temp.land();
  if (r ->> 'takenM2')::bigint <> 2100250 or (r ->> 'leftM2')::bigint <> 0 or (r ->> 'priceFactor')::numeric <> 3 then raise exception 'saved plots beyond the total wrong %', r; end if;
  if not (public.land_mine() ->> 'registered')::boolean or jsonb_array_length(public.land_mine() -> 'plots') <> 2 then raise exception 'mine wrong'; end if;
end $$;

do $$
declare f text;
begin
  foreach f in array array['public.land_read(text)', 'public.land_claim(uuid,text,text,text,integer)', 'public.land_confirm(uuid,bigint)', 'public.land_release(uuid)',
    'public.land_relink(text,bigint,text,bigint)', 'public.land_give_back(text,bigint)', 'public.land_register(jsonb)', 'public.land_mine()'] loop
    if has_function_privilege('anon', f, 'execute') or not has_function_privilege('authenticated', f, 'execute') then raise exception 'grants wrong for %', f; end if;
  end loop;
  foreach f in array array['private.land_move(uuid,uuid,text,bigint,bigint)', 'private.land_expire(text)', 'private.holding_move_asset(uuid,uuid,text,bigint,uuid)'] loop
    if has_function_privilege('authenticated', f, 'execute') then raise exception 'private function open: %', f; end if;
  end loop;
  foreach f in array array['public.land_countries', 'public.land_plots', 'public.land_registrations'] loop
    if has_table_privilege('authenticated', f, 'insert') or has_table_privilege('authenticated', f, 'update') or has_table_privilege('authenticated', f, 'delete')
       or has_table_privilege('anon', f, 'select') then raise exception 'table grants wrong for %', f; end if;
    if not (select relrowsecurity from pg_class where oid = f::regclass) then raise exception 'no row security on %', f; end if;
  end loop;
end $$;

grant execute on function pg_temp.as_user(uuid) to authenticated;
do $$
declare mine uuid; others int;
begin
  select owner_id into mine from public.land_plots where source = 'saved' limit 1;
  perform pg_temp.as_user(mine);
  execute 'set local role authenticated';
  select count(*) into others from public.land_plots where owner_id <> mine;
  execute 'reset role';
  if others <> 0 then raise exception 'row security shows other players'' land'; end if;
end $$;
