create function private.pm_end_lease(l public.player_market_leases, reason text, ref_tag text) returns public.player_market_leases
language plpgsql security definer set search_path = '' as $$
declare r public.player_market_leases;
begin
  update public.player_market_leases set status = 'ended', end_reason = reason, ended_at = now() where id = l.id returning * into r;
  perform private.pm_note(r.landlord_id, 0, r.currency, 'pm_lease_ended', r.id::text || ':end:landlord:' || ref_tag, 'The lease has ended.',
    jsonb_build_object('leaseID', r.id, 'building', r.building, 'reason', reason, 'title', 'Lease ended', 'tone', 'n'));
  perform private.pm_note(r.tenant_id, 0, r.currency, 'pm_lease_ended', r.id::text || ':end:tenant:' || ref_tag, 'The lease has ended.',
    jsonb_build_object('leaseID', r.id, 'building', r.building, 'reason', reason, 'title', 'Lease ended', 'tone', 'n'));
  return r;
end $$;

create function private.pm_settle_period(l public.player_market_leases, period int, amount numeric) returns public.player_market_leases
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
    perform private.pm_note(r.tenant_id, 0, r.currency, 'pm_rent_paid', r.id::text || ':rentpaid:' || period::text,
      'Rent paid: ' || private.market_money(paid, r.currency) || '.',
      jsonb_build_object('leaseID', r.id, 'period', period, 'paid', paid, 'title', 'Rent paid', 'tone', 'n'));
  end if;
  update public.player_market_leases set arrears = left_over, periods_settled = period,
    missed_payments = case when left_over = 0 then 0 else missed_payments + 1 end where id = r.id returning * into r;
  if left_over > 0 then
    perform private.pm_note(r.landlord_id, 0, r.currency, 'pm_rent_missed', r.id::text || ':missed:' || period::text, 'Rent was not paid in full.',
      jsonb_build_object('leaseID', r.id, 'period', period, 'arrears', left_over, 'missedPayments', r.missed_payments, 'title', 'Rent missed', 'tone', 'bad'));
  end if;
  if r.ends_after_periods is not null and r.periods_settled >= r.ends_after_periods then
    r := private.pm_end_lease(r, 'noticeElapsed', 'notice');
  end if;
  return r;
end $$;

create function public.player_market_start_lease(p_listing uuid, p_request_id uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := private.require_player();
  l public.player_market_listings;
  t public.player_market_trades;
  r public.player_market_leases;
  subj text;
  landlord_name text;
  tenant_name text;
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
  subj := private.pm_subject(l.kind, l.good);
  update public.player_market_listings set quantity = 0, status = 'sold', closed_at = now() where id = l.id;
  insert into public.player_market_trades (listing_id, seller_id, buyer_id, request_id, kind, country_code, subject, quantity, unit_price, total, fee)
    values (l.id, l.seller_id, uid, p_request_id, l.kind, l.country_code, subj, 1, l.unit_price, l.unit_price, 0) returning * into t;
  insert into public.player_market_leases (listing_id, building, building_key, landlord_id, tenant_id, country_code, currency, monthly_rent, term_months)
    values (l.id, l.assets -> 0, l.asset_keys[1], l.seller_id, uid, l.country_code, l.currency, l.unit_price, l.lease_term_months) returning * into r;
  landlord_name := private.display_name(l.seller_id);
  tenant_name := private.display_name(uid);
  perform private.pm_note(l.seller_id, l.unit_price, l.currency, 'pm_rent', r.id::text || ':rent:1', tenant_name || ' rents your building. First rent: ' || private.market_money(l.unit_price, l.currency) || '.',
    jsonb_build_object('leaseID', r.id, 'building', r.building, 'period', 1, 'tenantID', uid, 'title', 'New tenant', 'tone', 'good'));
  perform private.pm_note(uid, 0, l.currency, 'pm_lease_started', r.id::text || ':start', 'You rent a building from ' || landlord_name || '.',
    jsonb_build_object('leaseID', r.id, 'building', r.building, 'landlordID', l.seller_id, 'monthlyRent', r.monthly_rent, 'termMonths', r.term_months, 'firstRent', l.unit_price, 'title', 'Lease started', 'tone', 'good'));
  return private.pm_lease_json(r) || jsonb_build_object('duplicate', false);
end $$;

create function public.player_market_pay_rent(p_lease uuid, p_period int, p_amount numeric) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_leases;
begin
  select * into l from public.player_market_leases where id = p_lease and tenant_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_period is null or p_period < 1 or p_amount is null or p_amount < 0 or p_amount > 1000000000000 then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  if l.status <> 'active' or p_period <= l.periods_settled then return private.pm_lease_json(l) || jsonb_build_object('duplicate', true); end if;
  if p_period <> l.periods_settled + 1 then raise exception 'period_out_of_order' using errcode = 'P0001'; end if;
  return private.pm_lease_json(private.pm_settle_period(l, p_period, p_amount)) || jsonb_build_object('duplicate', false);
end $$;

create function public.player_market_record_missed_rent(p_lease uuid, p_period int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_leases; idle boolean;
begin
  select * into l from public.player_market_leases where id = p_lease and (tenant_id = uid or landlord_id = uid) for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_period is null or p_period < 1 then raise exception 'invalid_input' using errcode = 'P0001'; end if;
  if l.status <> 'active' or p_period <= l.periods_settled then return private.pm_lease_json(l) || jsonb_build_object('duplicate', true); end if;
  if p_period <> l.periods_settled + 1 then raise exception 'period_out_of_order' using errcode = 'P0001'; end if;
  if l.tenant_id <> uid then
    select coalesce(last_seen_at, created_at) < now() - make_interval(days => private.pm_num('lease.landlord_miss_idle_days')::int) into idle from public.profiles where id = l.tenant_id;
    if not coalesce(idle, true) then raise exception 'tenant_active' using errcode = 'P0001'; end if;
  end if;
  return private.pm_lease_json(private.pm_settle_period(l, p_period, 0)) || jsonb_build_object('duplicate', false);
end $$;

create function public.player_market_evict(p_lease uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_leases;
begin
  select * into l from public.player_market_leases where id = p_lease and landlord_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status = 'ended' then return private.pm_lease_json(l); end if;
  if l.missed_payments < private.pm_num('lease.evict_after_missed') then raise exception 'eviction_not_allowed' using errcode = 'P0001'; end if;
  return private.pm_lease_json(private.pm_end_lease(l, 'evicted', 'evict'));
end $$;

create function public.player_market_lease_notice(p_lease uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_leases; side text; other uuid;
begin
  select * into l from public.player_market_leases where id = p_lease and (landlord_id = uid or tenant_id = uid) for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status <> 'active' then raise exception 'lease_ended' using errcode = 'P0001'; end if;
  if l.notice_given_by is not null then raise exception 'notice_already_given' using errcode = 'P0001'; end if;
  side := case when l.landlord_id = uid then 'landlord' else 'tenant' end;
  other := case when side = 'landlord' then l.tenant_id else l.landlord_id end;
  update public.player_market_leases set notice_given_by = side,
    ends_after_periods = greatest(periods_settled + private.pm_num('lease.notice_months')::int, term_months) where id = l.id returning * into l;
  perform private.pm_note(other, 0, l.currency, 'pm_lease_notice', l.id::text || ':notice', 'Notice was given on a lease.',
    jsonb_build_object('leaseID', l.id, 'by', side, 'endsAfterPeriods', l.ends_after_periods, 'title', 'Lease notice', 'tone', 'n'));
  return private.pm_lease_json(l);
end $$;

revoke all on function private.pm_end_lease(public.player_market_leases, text, text), private.pm_settle_period(public.player_market_leases, int, numeric) from public, anon, authenticated;
revoke all on function public.player_market_start_lease(uuid, uuid), public.player_market_pay_rent(uuid, int, numeric), public.player_market_record_missed_rent(uuid, int),
  public.player_market_evict(uuid), public.player_market_lease_notice(uuid) from public, anon;
grant execute on function public.player_market_start_lease(uuid, uuid), public.player_market_pay_rent(uuid, int, numeric), public.player_market_record_missed_rent(uuid, int),
  public.player_market_evict(uuid), public.player_market_lease_notice(uuid) to authenticated;
