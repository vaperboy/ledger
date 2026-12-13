insert into public.player_market_rules (key, value, minimum, maximum) values ('lease.period_days', 4, 1, 31) on conflict (key) do nothing;

create function private.pm_rent_cash(tenant uuid, cur text) returns numeric
language sql stable security definer set search_path = '' as $$
  select case when private.is_computer(tenant) then null else greatest(0, floor(private.fx_convert(private.money_balance(tenant), private.wallet_currency(tenant), cur) * 100) / 100) end;
$$;

create or replace function private.pm_settle_period(l public.player_market_leases, period int, amount numeric) returns public.player_market_leases
language plpgsql security definer set search_path = '' as $$
declare r public.player_market_leases := l; owed numeric; paid numeric; left_over numeric;
begin
  owed := round(r.arrears + r.monthly_rent, 2);
  paid := round(least(greatest(coalesce(amount, 0), 0), owed), 2);
  left_over := round(owed - paid, 2);
  if paid > 0 then
    perform private.pm_note(r.landlord_id, paid, r.currency, 'pm_rent', r.id::text || ':rent:' || period::text,
      'Rent received: ' || private.market_money(paid, r.currency) || '.',
      jsonb_build_object('leaseID', r.id, 'building', r.building, 'period', period, 'tenantID', r.tenant_id, 'title', 'Rent received', 'tone', 'good'));
    perform private.pm_note(r.tenant_id, -paid, r.currency, 'pm_rent_paid', r.id::text || ':rentpaid:' || period::text,
      'Rent paid: ' || private.market_money(paid, r.currency) || '.',
      jsonb_build_object('leaseID', r.id, 'period', period, 'paid', paid, 'title', 'Rent paid', 'tone', 'n'));
  end if;
  update public.player_market_leases set arrears = left_over, periods_settled = period,
    missed_payments = case when left_over = 0 then 0 else missed_payments + 1 end where id = r.id returning * into r;
  if left_over > 0 then
    perform private.pm_note(r.landlord_id, 0, r.currency, 'pm_rent_missed', r.id::text || ':missed:' || period::text, 'Rent was not paid in full.',
      jsonb_build_object('leaseID', r.id, 'period', period, 'arrears', left_over, 'missedPayments', r.missed_payments, 'title', 'Rent missed', 'tone', 'bad'));
    perform private.pm_note(r.tenant_id, 0, r.currency, 'pm_rent_short', r.id::text || ':short:' || period::text, 'Rent was not paid in full. You owe ' || private.market_money(left_over, r.currency) || '.',
      jsonb_build_object('leaseID', r.id, 'period', period, 'arrears', left_over, 'title', 'Rent owed', 'tone', 'bad'));
  end if;
  if r.ends_after_periods is not null and r.periods_settled >= r.ends_after_periods then
    r := private.pm_end_lease(r, 'noticeElapsed', 'notice');
  end if;
  return r;
end $$;

create function private.pm_settle_lease(p_lease uuid) returns public.player_market_leases
language plpgsql security definer set search_path = '' as $$
declare l public.player_market_leases; avail numeric; owed numeric; pay numeric; step interval; n int := 0;
begin
  select * into l from public.player_market_leases where id = p_lease for update;
  if not found or l.status <> 'active' then return l; end if;
  step := make_interval(days => private.pm_num('lease.period_days')::int);
  avail := private.pm_rent_cash(l.tenant_id, l.currency);
  while l.status = 'active' and n < 60 and now() >= l.started_at + l.periods_settled * step loop
    owed := round(l.arrears + l.monthly_rent, 2);
    pay := case when avail is null then owed else least(owed, avail) end;
    l := private.pm_settle_period(l, l.periods_settled + 1, pay);
    if avail is not null then avail := avail - pay; end if;
    n := n + 1;
  end loop;
  return l;
end $$;

create function private.pm_collect_arrears(p_lease uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare l public.player_market_leases; avail numeric; pay numeric;
begin
  select * into l from public.player_market_leases where id = p_lease and status = 'ended' and arrears > 0 for update;
  if not found then return; end if;
  avail := private.pm_rent_cash(l.tenant_id, l.currency);
  pay := case when avail is null then l.arrears else least(l.arrears, avail) end;
  if pay <= 0 then return; end if;
  update public.player_market_leases set arrears = round(arrears - pay, 2) where id = l.id;
  perform private.pm_note(l.landlord_id, pay, l.currency, 'pm_rent', l.id::text || ':arrears:' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSUS'),
    'Rent received: ' || private.market_money(pay, l.currency) || '.',
    jsonb_build_object('leaseID', l.id, 'building', l.building, 'tenantID', l.tenant_id, 'title', 'Rent received', 'tone', 'good'));
  perform private.pm_note(l.tenant_id, -pay, l.currency, 'pm_rent_paid', l.id::text || ':arrearspaid:' || to_char(clock_timestamp(), 'YYYYMMDDHH24MISSUS'),
    'Rent paid: ' || private.market_money(pay, l.currency) || '.',
    jsonb_build_object('leaseID', l.id, 'paid', pay, 'title', 'Rent paid', 'tone', 'n'));
end $$;

create function private.pm_settle_user(uid uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0; step interval := make_interval(days => private.pm_num('lease.period_days')::int);
begin
  for r in select id from public.player_market_leases
            where status = 'active' and (tenant_id = uid or landlord_id = uid) and now() >= started_at + periods_settled * step order by id limit 50 loop
    perform private.pm_settle_lease(r.id);
    n := n + 1;
  end loop;
  for r in select id from public.player_market_leases where status = 'ended' and arrears > 0 and tenant_id = uid order by id limit 20 loop
    perform private.pm_collect_arrears(r.id);
  end loop;
  return n;
end $$;

create function private.pm_settle_all_due() returns int
language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0; step interval := make_interval(days => private.pm_num('lease.period_days')::int);
begin
  for r in select id from public.player_market_leases where status = 'active' and now() >= started_at + periods_settled * step order by started_at, id limit 500 loop
    perform private.pm_settle_lease(r.id);
    n := n + 1;
  end loop;
  for r in select id from public.player_market_leases where status = 'ended' and arrears > 0 order by id limit 200 loop
    perform private.pm_collect_arrears(r.id);
  end loop;
  return n;
end $$;

create or replace function public.player_market_pay_rent(p_lease uuid, p_period int, p_amount numeric) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_leases; before int;
begin
  select * into l from public.player_market_leases where id = p_lease and tenant_id = uid;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  before := l.periods_settled;
  l := private.pm_settle_lease(l.id);
  return private.pm_lease_json(l) || jsonb_build_object('duplicate', l.periods_settled = before);
end $$;

create or replace function public.player_market_record_missed_rent(p_lease uuid, p_period int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_leases; before int;
begin
  select * into l from public.player_market_leases where id = p_lease and (tenant_id = uid or landlord_id = uid);
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  before := l.periods_settled;
  l := private.pm_settle_lease(l.id);
  return private.pm_lease_json(l) || jsonb_build_object('duplicate', l.periods_settled = before);
end $$;

create or replace function public.player_market_start_lease(p_listing uuid, p_request_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := private.require_player();
  l public.player_market_listings;
  t public.player_market_trades;
  r public.player_market_leases;
  subj text;
  landlord_name text;
  tenant_name text;
  avail numeric;
begin
  perform private.require_free(uid, 'trade');
  if p_request_id is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into t from public.player_market_trades where buyer_id = uid and request_id = p_request_id;
  if found then
    select * into r from public.player_market_leases where listing_id = t.listing_id and tenant_id = uid;
    if found then return private.pm_lease_json(r) || jsonb_build_object('duplicate', true); end if;
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.pm_expire_stale();
  select * into l from public.player_market_listings where id = p_listing for update;
  if not found or private.is_blocked_between(uid, l.seller_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.kind <> 'buildingForRent' then raise exception 'not_for_rent' using errcode = 'P0001'; end if;
  if l.status <> 'live' or l.expires_at <= now() or l.quantity <= 0 then raise exception 'listing_expired' using errcode = 'P0001'; end if;
  if l.seller_id = uid or private.linked(uid, l.seller_id) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if exists (select 1 from public.player_market_leases where landlord_id = l.seller_id and building_key = l.asset_keys[1] and status = 'active') then raise exception 'already_leased' using errcode = 'P0001'; end if;
  if exists (select 1 from public.player_market_leases where tenant_id = uid and arrears > 0) then raise exception 'rent_owed' using errcode = 'P0001'; end if;
  subj := private.pm_subject(l.kind, l.good);
  update public.player_market_listings set quantity = 0, status = 'sold', closed_at = now() where id = l.id;
  insert into public.player_market_trades (listing_id, seller_id, buyer_id, request_id, kind, country_code, subject, quantity, unit_price, total, fee)
    values (l.id, l.seller_id, uid, p_request_id, l.kind, l.country_code, subj, 1, l.unit_price, l.unit_price, 0) returning * into t;
  insert into public.player_market_leases (listing_id, building, building_key, landlord_id, tenant_id, country_code, currency, monthly_rent, term_months)
    values (l.id, l.assets -> 0, l.asset_keys[1], l.seller_id, uid, l.country_code, l.currency, l.unit_price, l.lease_term_months) returning * into r;
  avail := private.pm_rent_cash(uid, l.currency);
  if avail is not null and avail < l.unit_price then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  landlord_name := private.display_name(l.seller_id);
  tenant_name := private.display_name(uid);
  perform private.pm_note(l.seller_id, l.unit_price, l.currency, 'pm_rent', r.id::text || ':rent:1', tenant_name || ' rents your building. First rent: ' || private.market_money(l.unit_price, l.currency) || '.',
    jsonb_build_object('leaseID', r.id, 'building', r.building, 'period', 1, 'tenantID', uid, 'title', 'New tenant', 'tone', 'good'));
  perform private.pm_note(uid, -l.unit_price, l.currency, 'pm_rent_paid', r.id::text || ':rentpaid:1', 'Rent paid: ' || private.market_money(l.unit_price, l.currency) || '.',
    jsonb_build_object('leaseID', r.id, 'period', 1, 'paid', l.unit_price, 'title', 'Rent paid', 'tone', 'n'));
  perform private.pm_note(uid, 0, l.currency, 'pm_lease_started', r.id::text || ':start', 'You rent a building from ' || landlord_name || '.',
    jsonb_build_object('leaseID', r.id, 'building', r.building, 'landlordID', l.seller_id, 'monthlyRent', r.monthly_rent, 'termMonths', r.term_months, 'firstRent', l.unit_price, 'title', 'Lease started', 'tone', 'good'));
  return private.pm_lease_json(r) || jsonb_build_object('duplicate', false);
end $$;

do $$
declare
  jobs text := pg_get_functiondef('private.run_due_jobs()'::regprocedure);
  jobs_marker text := $a$      elsif j.name = 'computer_players' then perform private.cp_run_all();$a$;
  mine text := pg_get_functiondef('public.player_market_mine()'::regprocedure);
  mine_marker text := $a$  perform private.pm_expire_stale();$a$;
  rs text := pg_get_functiondef('public.reserve_settlements(text)'::regprocedure);
  rs_marker text := $a$begin
  if p_device is null$a$;
begin
  if position(jobs_marker in jobs) = 0 then raise exception 'run_due_jobs has changed: the computer players branch was not found'; end if;
  if position(mine_marker in mine) = 0 then raise exception 'player_market_mine has changed: the expiry call was not found'; end if;
  if position(rs_marker in rs) = 0 then raise exception 'reserve_settlements has changed: its first line was not found'; end if;
  execute replace(jobs, jobs_marker, jobs_marker || E'\n      elsif j.name = ''rent'' then perform private.pm_settle_all_due();');
  execute replace(mine, mine_marker, mine_marker || E'\n  perform private.pm_settle_user(uid);');
  execute replace(rs, rs_marker, E'begin\n  perform private.pm_settle_user(uid);\n  if p_device is null');
end $$;

insert into public.job_runs (name, every) values ('rent', interval '15 minutes') on conflict (name) do nothing;

revoke all on function private.pm_rent_cash(uuid, text), private.pm_settle_lease(uuid), private.pm_collect_arrears(uuid), private.pm_settle_user(uuid), private.pm_settle_all_due() from public, anon, authenticated;
