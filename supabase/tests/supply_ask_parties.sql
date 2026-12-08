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

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', 'NO', now());
  return u;
end $$;

create temp table ap_cast (k text primary key, id uuid);
insert into ap_cast values ('seller', pg_temp.mk_player('Paula78')), ('buyer', pg_temp.mk_player('Kari Nord')), ('shared', pg_temp.mk_player('Ola Berg'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from ap_cast where k = $1 $$;

insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (pg_temp.id('shared'), 'own.1', 'Berg Wine Bar', 'Wine bar', 'Oslo', 'NO');

do $$
begin
  perform pg_temp.as_user(pg_temp.id('seller'));
  perform public.sync_supply_offers(jsonb_build_array(jsonb_build_object('companyKey', 'own.4', 'companyName', 'Rodriguez Vineyards', 'tradeID', 'bakery',
                                                                         'lineID', 'bread', 'capacity', 100, 'currency', 'NOK', 'city', 'Oslo')));
  if exists (select 1 from public.companies_public where owner_id = pg_temp.id('seller')) then raise exception 'the seller should have no shared companies'; end if;
end $$;

do $$
declare rid uuid; r public.desk_requests;
begin
  perform pg_temp.as_user(pg_temp.id('buyer'));
  rid := public.send_supply_offer(pg_temp.id('seller'), 'own.4', 'own.2', 'bread', 10, 'normal');
  select * into r from public.desk_requests where id = rid;
  if r.id is null or r.kind <> 'supply' or r.buyer_name <> 'Kari Nord' or r.seller_key <> 'own.4' then raise exception 'an ask from an unshared company reads %', r; end if;
  perform pg_temp.expect_error(format('select public.send_supply_offer(%L, %L, %L, %L, 10, %L)', pg_temp.id('seller'), 'own.9', 'own.2', 'bread', 'normal'), 'no_listing');
  perform pg_temp.expect_error(format('select public.send_desk_request(%L, %L, %L, %L, %L, 0, null, 6, 0.05, 8, 0, 0.9, 0, %L)', 'volume', pg_temp.id('seller'), 'own.4', 'own.2', '', ''), 'not_found');

  perform pg_temp.as_user(pg_temp.id('shared'));
  rid := public.send_supply_offer(pg_temp.id('seller'), 'own.4', 'own.1', 'bread', 10, 'lean');
  if (select buyer_name from public.desk_requests where id = rid) <> 'Berg Wine Bar' then raise exception 'a shared company lost its name on the ask'; end if;

  update public.profiles set deleted_at = now() where id = pg_temp.id('seller');
  perform pg_temp.as_user(pg_temp.id('buyer'));
  perform pg_temp.expect_error(format('select public.send_supply_offer(%L, %L, %L, %L, 10, %L)', pg_temp.id('seller'), 'own.4', 'own.3', 'bread', 'normal'), 'not_found');
end $$;
