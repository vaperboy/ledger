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
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('seller', pg_temp.mk_player('Paula78')), ('buyer', pg_temp.mk_player('Kari Nord')), ('other', pg_temp.mk_player('Ola Berg'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

insert into public.player_market_base_prices (country_code, subject, price)
select c, s, p from (values ('NO'), ('DE'), ('FR'), ('US')) cc (c)
cross join (values ('good:flour', 10), ('good:bread', 3), ('good:milk', 3), ('good:salt', 2), ('model:eq.oven', 1500)) b (s, p)
on conflict (country_code, subject) do update set price = excluded.price;
insert into public.player_market_base_prices (country_code, subject, price)
select 'FR', 'good:g' || g, 1 from generate_series(1, 60) g
on conflict (country_code, subject) do update set price = excluded.price;

do $$
declare n int; f record;
begin
  for f in select p.oid, p.proname, p.prosecdef, p.proconfig from pg_proc p join pg_namespace s on s.oid = p.pronamespace
            where (s.nspname = 'public' and p.proname like 'player\_market\_%') or (s.nspname = 'private' and (p.proname like 'pm\_%')) loop
    if not f.prosecdef and f.proname not in ('pm_asset_list_valid', 'pm_asset_keys', 'pm_subject', 'pm_listing_json', 'pm_lease_json') then raise exception '% is not security definer', f.proname; end if;
    if f.prosecdef and (f.proconfig is null or not 'search_path=""' = any (f.proconfig)) then raise exception '% has no fixed search path', f.proname; end if;
  end loop;
  select count(*) into n from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname like 'player\_market\_%';
  if n <> 11 then raise exception 'expected 11 public market functions, found %', n; end if;
  for f in select p.oid, p.proname from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'public' and p.proname like 'player\_market\_%' loop
    if has_function_privilege('anon', f.oid, 'execute') then raise exception '% open to anon', f.proname; end if;
    if has_function_privilege('public', f.oid, 'execute') then raise exception '% open to public', f.proname; end if;
    if not has_function_privilege('authenticated', f.oid, 'execute') then raise exception '% closed to authenticated', f.proname; end if;
  end loop;
  for f in select p.oid, p.proname from pg_proc p join pg_namespace s on s.oid = p.pronamespace where s.nspname = 'private' and p.proname like 'pm\_%' loop
    if has_function_privilege('authenticated', f.oid, 'execute') or has_function_privilege('anon', f.oid, 'execute') then raise exception 'private % is reachable', f.proname; end if;
  end loop;
end $$;

do $$
declare sid uuid := pg_temp.id('seller'); bid uuid := pg_temp.id('buyer'); oid uuid := pg_temp.id('other'); l jsonb; lid uuid; lease jsonb;
begin
  perform pg_temp.as_user(sid);
  l := public.player_market_create('buildingForRent', 'NO', null, '[{"kind":"building","id":1}]', 1, 2000, 6, null, 2000);
  lid := (l ->> 'id')::uuid;
  perform pg_temp.as_user(bid);
  lease := public.player_market_start_lease(lid, gen_random_uuid());
  perform public.player_market_create('goods', 'NO', 'flour', '[]', 10, 10, null, null, 10);
  perform pg_temp.as_user(sid);
  perform public.player_market_buy((select id from public.player_market_listings where seller_id = bid and status = 'live'), gen_random_uuid(), 1);

  perform pg_temp.as_user(oid);
  set local role authenticated;
  if exists (select 1 from public.player_market_leases) then raise exception 'a stranger can read leases'; end if;
  if exists (select 1 from public.player_market_trades) then raise exception 'a stranger can read trades'; end if;
  perform pg_temp.expect_error('insert into public.player_market_listings (seller_id, kind, country_code, currency, quantity_listed, quantity, unit_price, expires_at, good) values (auth.uid(), ''goods'', ''NO'', ''NOK'', 1, 1, 1, now(), ''x'')', 'permission denied');
  perform pg_temp.expect_error('update public.player_market_listings set unit_price = 1', 'permission denied');
  perform pg_temp.expect_error('delete from public.player_market_listings', 'permission denied');
  perform pg_temp.expect_error('update public.player_market_leases set arrears = 0', 'permission denied');
  perform pg_temp.expect_error('insert into public.player_market_trades (kind, country_code, subject, quantity, unit_price, total, fee) values (''goods'', ''NO'', ''good:flour'', 1, 1, 1, 0)', 'permission denied');
  perform pg_temp.expect_error('update public.player_market_rules set value = 0', 'permission denied');
  perform pg_temp.expect_error('insert into public.player_market_base_prices values (''NO'', ''good:x'', 1)', 'permission denied');
  reset role;

  perform pg_temp.as_user(sid);
  set local role authenticated;
  if (select count(*) from public.player_market_leases) <> 1 or (select count(*) from public.player_market_trades) <> 2 then raise exception 'parties should see their own lease and trade'; end if;
  reset role;

  perform set_config('request.jwt.claim.sub', '', true);
  perform pg_temp.expect_error(format('select public.player_market_renew(%L)', lid), 'not_signed_in');
  perform pg_temp.expect_error(format('select public.player_market_start_lease(%L, %L)', lid, gen_random_uuid()), 'not_signed_in');
  perform pg_temp.expect_error(format('select public.player_market_buy(%L, %L)', lid, gen_random_uuid()), 'not_signed_in');
  perform pg_temp.expect_error('select public.player_market_expire()', 'not_signed_in');

  perform pg_temp.as_user(oid);
  perform pg_temp.expect_error(format('select public.player_market_pay_rent(%L, 2, 1)', lease ->> 'id'), 'not_found');
  perform pg_temp.expect_error(format('select public.player_market_record_missed_rent(%L, 2)', lease ->> 'id'), 'not_found');
  perform pg_temp.expect_error(format('select public.player_market_withdraw(%L)', lid), 'not_found');
  update public.profiles set deleted_at = now() where id = oid;
  perform pg_temp.expect_error(format('select public.player_market_buy(%L, %L)', lid, gen_random_uuid()), 'not_signed_in');
end $$;
