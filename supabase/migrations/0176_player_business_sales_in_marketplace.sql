update public.company_offers set status = 'expired', answered_at = now() where status = 'pending';
update public.company_listings set status = 'withdrawn', updated_at = now() where status = 'open';

drop trigger if exists company_offers_chat on public.company_offers;
drop function if exists private.company_offer_chat();
drop function if exists public.make_company_offer(uuid, numeric, numeric);
drop function if exists public.answer_company_offer(uuid, boolean);
drop function if exists public.ack_company_deals(uuid[], uuid[], text[]);
drop function if exists public.publish_company_listing(text, text, text, text, text, numeric, numeric, integer, jsonb, numeric);
drop function if exists public.withdraw_company_listing(text);

alter table public.company_listings drop constraint if exists company_listings_status_check;
alter table public.company_listings add constraint company_listings_status_check check (status in ('open', 'reserved', 'sold', 'withdrawn'));
alter table public.company_listings add column if not exists ownership numeric(5, 4) not null default 1 check (ownership >= 0 and ownership <= 1);
alter table public.company_listings add column if not exists held_at timestamptz not null default now();

alter table public.company_offers drop constraint if exists company_offers_status_check;
alter table public.company_offers add constraint company_offers_status_check check (status in ('pending', 'accepted', 'declined', 'expired', 'paid', 'refunded'));
alter table public.company_offers add column if not exists request_id uuid;
alter table public.company_offers add column if not exists fee numeric(18, 2) not null default 0 check (fee >= 0);
alter table public.company_offers add column if not exists tax_paid numeric(18, 2) not null default 0 check (tax_paid >= 0);
create unique index if not exists company_offers_request on public.company_offers (buyer_id, request_id) where request_id is not null;
create index if not exists company_offers_paid on public.company_offers (created_at) where status = 'paid';

insert into public.player_market_rules (key, value, minimum, maximum) values
  ('company.fresh_hours', 48, 1, 720),
  ('company.release_days', 5, 1, 30),
  ('company.rate_hour', 20, 1, 500)
on conflict (key) do nothing;

create function private.company_release_open(owner uuid, key text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.settlements s where s.recipient_id = owner and s.kind = 'company_release' and s.claimed_at is null and s.meta ->> 'listingKey' = key);
$$;

create function private.company_refund_hold(o public.company_offers, l public.company_listings, why text) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.credit_player(o.buyer_id, o.price, l.currency, 'company_hold_refund', o.id::text, null, jsonb_build_object('offerID', o.id, 'why', why));
  update public.company_offers set status = 'refunded', answered_at = now() where id = o.id;
  update public.company_listings set status = 'withdrawn', updated_at = now() where id = l.id and status = 'reserved';
  update public.settlements set claimed_at = now() where recipient_id = l.owner_id and kind = 'company_release' and ref = o.id::text and claimed_at is null;
  perform private.settle_applied(o.buyer_id, o.price, l.currency, 'company_hold_refund', o.id::text, 'Refund: ' || l.company_name || ' could not be handed over',
    jsonb_build_object('offerID', o.id, 'name', l.company_name, 'price', o.price, 'why', why));
end $$;

create or replace function private.company_expire() returns void language plpgsql security definer set search_path = '' as $$
declare o public.company_offers; l public.company_listings;
begin
  update public.company_listings set status = 'withdrawn', updated_at = now() where status = 'open' and expires_at < now();
  update public.company_offers set status = 'expired', answered_at = now() where status = 'pending';
  for o in select x.* from public.company_offers x where x.status = 'paid' and x.created_at < now() - make_interval(days => private.pm_num('company.release_days')::int)
     and exists (select 1 from public.company_listings k join public.settlements s on s.recipient_id = k.owner_id and s.kind = 'company_release' and s.ref = x.id::text
                  where k.id = x.listing_id and s.claimed_at is null and (s.reserved_until is null or s.reserved_until < now()))
     for update skip locked loop
    select * into l from public.company_listings where id = o.listing_id for update;
    perform private.company_refund_hold(o, l, 'seller_silent');
  end loop;
end $$;

create function public.publish_company_listing(p_company_key text, p_name text, p_trade text, p_country text, p_currency text, p_value numeric, p_ask numeric,
    p_days integer, p_snapshot jsonb, p_share numeric, p_ownership numeric) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); old public.company_listings; whole boolean;
begin
  perform private.require_free(uid, 'trade');
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or p_name is null or char_length(btrim(p_name)) not between 1 and 60
     or p_trade is null or char_length(p_trade) not between 1 and 40 or coalesce(p_country, '') !~ '^([A-Z]{2})?$' or p_currency is null or p_currency !~ '^[A-Z]{3}$'
     or p_value is null or p_value <= 0 or p_value > 1000000000 or p_ask is null or p_ask <= 0 or p_ask > 1250000000 or p_days is null or p_days not between 1 and 30
     or p_snapshot is null or jsonb_typeof(p_snapshot) <> 'object' or char_length(p_snapshot::text) > 4000 or p_share is null or p_share <= 0 or p_share > 1
     or p_ownership is null or p_ownership < 0 or p_ownership > 1 then
    raise exception 'invalid_listing' using errcode = 'P0001';
  end if;
  whole := p_share >= 1;
  if whole and p_ownership < 0.9999 then raise exception 'not_held' using errcode = 'P0001'; end if;
  if not whole and p_share > p_ownership - 0.01 + 0.00005 then raise exception 'not_held' using errcode = 'P0001'; end if;
  if not private.pm_in_band(p_ask, p_value) then raise exception 'outside_band' using errcode = 'P0001'; end if;
  if p_value > private.server_nw_in(uid, p_currency) * private.pm_num('value.nw_multiple') then raise exception 'value_not_backed' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('company_listing:' || uid::text, 0));
  if private.company_release_open(uid, p_company_key) then raise exception 'handover_pending' using errcode = 'P0001'; end if;
  select * into old from public.company_listings where owner_id = uid and company_key = p_company_key for update;
  if found then
    if old.status = 'reserved' then return jsonb_build_object('id', old.id, 'status', 'reserved'); end if;
    if old.status = 'sold' and old.share >= 1 then raise exception 'listing_closed' using errcode = 'P0001'; end if;
    if old.status = 'open' and now() - old.value_reported_at < interval '1 day' and old.value <> round(p_value, 2)
       and (p_value > old.value * 1.25 or p_value < old.value * 0.75) then
      raise exception 'value_jump' using errcode = 'P0001';
    end if;
  elsif (select count(*) from public.company_listings where owner_id = uid and status in ('open', 'reserved')) >= 12 then
    raise exception 'too_many_listings' using errcode = 'P0001';
  end if;
  insert into public.company_listings (owner_id, company_key, company_name, trade, country, currency, value, ask, snapshot, expires_at, share, ownership, held_at)
    values (uid, p_company_key, btrim(p_name), p_trade, coalesce(p_country, ''), p_currency, round(p_value, 2), round(p_ask, 2), p_snapshot,
            now() + make_interval(days => p_days), round(p_share, 4), round(p_ownership, 4), now())
  on conflict (owner_id, company_key) do update set company_name = excluded.company_name, trade = excluded.trade, country = excluded.country, currency = excluded.currency,
    value = excluded.value, value_reported_at = case when public.company_listings.value = excluded.value and public.company_listings.status = 'open'
                                                      then public.company_listings.value_reported_at else now() end,
    ask = excluded.ask, snapshot = excluded.snapshot, status = 'open', expires_at = excluded.expires_at, share = excluded.share, ownership = excluded.ownership,
    held_at = now(), sold_at = null, sold_seen_at = null, updated_at = now()
    where public.company_listings.status in ('open', 'withdrawn') or (public.company_listings.status = 'sold' and public.company_listings.share < 1);
  return jsonb_build_object('id', (select id from public.company_listings where owner_id = uid and company_key = p_company_key), 'status', 'open');
end $$;

create function public.withdraw_company_listing(p_company_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.company_listings;
begin
  select * into l from public.company_listings where owner_id = uid and company_key = p_company_key for update;
  if not found then return jsonb_build_object('status', 'none'); end if;
  if l.status = 'open' then
    update public.company_listings set status = 'withdrawn', updated_at = now() where id = l.id;
    return jsonb_build_object('status', 'withdrawn');
  end if;
  return jsonb_build_object('status', l.status);
end $$;

create or replace function public.company_market() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.company_expire();
  return jsonb_build_object(
    'listings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', l.id, 'ownerID', l.owner_id, 'ownerName', p.display_name, 'profileCode', p.code, 'isFriend', private.are_friends(uid, l.owner_id),
        'currency', l.currency, 'value', l.value, 'ask', l.ask, 'share', l.share, 'name', l.company_name, 'trade', l.trade, 'country', l.country,
        'daysLeft', greatest(0, ceil(extract(epoch from l.expires_at - now()) / 86400.0)), 'snapshot', l.snapshot) order by l.ask, l.id)
      from public.company_listings l join public.profiles p on p.id = l.owner_id
     where l.status = 'open' and l.owner_id <> uid and p.deleted_at is null and not private.is_blocked_between(uid, l.owner_id)
       and l.held_at > now() - make_interval(hours => private.pm_num('company.fresh_hours')::int)), '[]'::jsonb),
    'mine', coalesce((select jsonb_agg(jsonb_build_object('key', l.company_key, 'id', l.id, 'status', l.status)) from public.company_listings l
      where l.owner_id = uid and l.status in ('open', 'reserved')), '[]'::jsonb));
end $$;

create function public.buy_company_listing(p_listing uuid, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.company_listings; o public.company_offers; fee numeric; buyer_name text; seller_name text;
begin
  perform private.require_free(uid, 'trade');
  if p_listing is null or p_request is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('wallet:' || uid::text, 0));
  select * into o from public.company_offers where buyer_id = uid and request_id = p_request;
  if found then return jsonb_build_object('offerID', o.id, 'status', o.status, 'price', o.price, 'repeated', true); end if;
  if (select count(*) from public.company_offers where buyer_id = uid and request_id is not null and created_at > now() - interval '1 hour') >= private.pm_num('company.rate_hour') then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;
  perform private.company_expire();
  select * into l from public.company_listings where id = p_listing for update;
  if not found or private.is_blocked_between(uid, l.owner_id) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status <> 'open' or l.expires_at <= now() then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  if l.owner_id = uid or private.linked(uid, l.owner_id) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  if l.held_at < now() - make_interval(hours => private.pm_num('company.fresh_hours')::int) then raise exception 'stale_holding' using errcode = 'P0001'; end if;
  if private.company_release_open(l.owner_id, l.company_key) then raise exception 'handover_pending' using errcode = 'P0001'; end if;
  if not private.pm_in_band(l.ask, l.value) then raise exception 'outside_band' using errcode = 'P0001'; end if;
  if not private.wallet_can_pay(uid, l.ask, l.currency) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  fee := private.pm_fee(l.ask);
  buyer_name := private.display_name(uid);
  seller_name := private.display_name(l.owner_id);
  insert into public.company_offers (listing_id, buyer_id, price, status, request_id, fee) values (l.id, uid, l.ask, 'paid', p_request, fee) returning * into o;
  perform private.debit_player(uid, o.price, l.currency, 'company_hold', o.id::text, jsonb_build_object('offerID', o.id, 'listingID', l.id, 'seller', l.owner_id));
  update public.company_listings set status = 'reserved', updated_at = now() where id = l.id;
  perform private.settle_raw(l.owner_id, 0, l.currency, 'company_release', o.id::text,
    case when l.share < 1 then 'Hand over ' || round(l.share * 100) || '% of ' || l.company_name || ' to ' || buyer_name else 'Hand over ' || l.company_name || ' to ' || buyer_name end,
    jsonb_build_object('offerID', o.id, 'listingKey', l.company_key, 'price', o.price, 'fee', fee, 'received', o.price - fee, 'share', l.share, 'buyer', buyer_name, 'name', l.company_name));
  return jsonb_build_object('offerID', o.id, 'status', 'paid', 'price', o.price, 'repeated', false);
end $$;

create function public.confirm_company_release(p_offer uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings; seller_name text; buyer_name text; stake boolean;
begin
  select * into o from public.company_offers where id = p_offer for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if l.owner_id <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.status = 'accepted' then return jsonb_build_object('status', 'accepted', 'repeated', true); end if;
  if o.status <> 'paid' then return jsonb_build_object('status', o.status, 'repeated', true); end if;
  stake := l.share < 1;
  seller_name := private.display_name(uid);
  buyer_name := private.display_name(o.buyer_id);
  update public.company_offers set status = 'accepted', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
  update public.company_listings set status = 'sold', sold_at = now(), updated_at = now() where id = l.id;
  perform private.settle(uid, o.price - o.fee, l.currency, case when stake then 'company_stake_sale' else 'company_sale' end, o.id::text,
    case when stake then 'Sold ' || round(l.share * 100) || '% of ' || l.company_name || ' to ' || buyer_name else 'Sold ' || l.company_name || ' to ' || buyer_name end,
    jsonb_build_object('offerID', o.id, 'listingKey', l.company_key, 'price', o.price, 'fee', o.fee, 'buyer', buyer_name, 'name', l.company_name, 'share', l.share));
  perform private.settle_applied(o.buyer_id, -o.price, l.currency, case when stake then 'company_stake_purchase' else 'company_purchase' end, o.id::text,
    case when stake then 'Bought ' || round(l.share * 100) || '% of ' || l.company_name || ' from ' || seller_name else 'Bought ' || l.company_name || ' from ' || seller_name end,
    jsonb_build_object('offerID', o.id, 'price', o.price, 'transferTax', 0, 'seller', seller_name, 'name', l.company_name, 'share', l.share, 'snapshot', l.snapshot));
  return jsonb_build_object('status', 'accepted', 'price', o.price, 'repeated', false);
end $$;

create function public.fail_company_release(p_offer uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings;
begin
  select * into o from public.company_offers where id = p_offer for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if l.owner_id <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.status = 'refunded' then return jsonb_build_object('status', 'refunded', 'repeated', true); end if;
  if o.status <> 'paid' then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  perform private.company_refund_hold(o, l, 'seller_could_not_release');
  return jsonb_build_object('status', 'refunded', 'repeated', false);
end $$;

create or replace function public.reverse_company_purchase(p_offer uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings; bcc text; owed numeric; have numeric;
begin
  select * into o from public.company_offers where id = p_offer and buyer_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.reversed_at is not null then return jsonb_build_object('status', 'reversed', 'repeated', true); end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if o.status <> 'accepted' or o.answered_at < now() - interval '1 day' or l.share < 1 then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  if exists (select 1 from public.settlements where recipient_id = uid and ref = o.id::text and kind = 'company_purchase' and claimed_at is not null) then raise exception 'already_delivered' using errcode = 'P0001'; end if;
  if exists (select 1 from public.company_offers where buyer_id = uid and reversed_at > now() - interval '30 days') then raise exception 'reversal_limit' using errcode = 'P0001'; end if;
  select country_code into bcc from public.profiles where id = uid;
  update public.company_offers set reversed_at = now() where id = o.id;
  perform private.settle(uid, o.price + o.tax_paid, l.currency, 'company_refund', o.id::text, 'Refund: ' || l.company_name || ' could not be handed over',
    jsonb_build_object('offerID', o.id, 'name', l.company_name));
  owed := o.price - o.fee;
  have := private.wallet_in(l.owner_id, l.currency);
  owed := least(owed, have);
  if owed > 0 then
    perform private.settle(l.owner_id, -owed, l.currency, 'company_sale_reversed', o.id::text, 'Sale of ' || l.company_name || ' undone: the buyer could not take it over',
      jsonb_build_object('offerID', o.id, 'price', owed, 'name', l.company_name, 'listingKey', l.company_key, 'snapshot', l.snapshot));
  else
    perform private.settle_raw(l.owner_id, 0, l.currency, 'company_sale_reversed', o.id::text, 'Sale of ' || l.company_name || ' undone: the buyer could not take it over',
      jsonb_build_object('offerID', o.id, 'price', 0, 'name', l.company_name, 'listingKey', l.company_key, 'snapshot', l.snapshot));
  end if;
  if o.tax_paid > 0 then perform private.treasury_post(bcc, -o.tax_paid, 'company_transfer_tax_refund', l.id::text); end if;
  return jsonb_build_object('status', 'reversed', 'repeated', false);
end $$;

delete from private.gate_rules where rpc in ('make_company_offer', 'answer_company_offer', 'ack_company_deals');
insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('buy_company_listing', 20, 300, true, true), ('confirm_company_release', 30, 600, true, true), ('fail_company_release', 30, 600, true, true)
on conflict (rpc) do nothing;

revoke all on function private.company_release_open(uuid, text), private.company_refund_hold(public.company_offers, public.company_listings, text) from public, anon, authenticated;
revoke execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, integer, jsonb, numeric, numeric), public.withdraw_company_listing(text),
  public.company_market(), public.buy_company_listing(uuid, uuid), public.confirm_company_release(uuid), public.fail_company_release(uuid),
  public.reverse_company_purchase(uuid) from public, anon;
grant execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, integer, jsonb, numeric, numeric), public.withdraw_company_listing(text),
  public.company_market(), public.buy_company_listing(uuid, uuid), public.confirm_company_release(uuid), public.fail_company_release(uuid),
  public.reverse_company_purchase(uuid) to authenticated;

do $$
declare ops text := pg_get_functiondef('private.money_ops()'::regprocedure); marker text := $a$array['wallet_deposit',$a$;
        def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        dmarker text := $a$    else raise exception 'unknown_action' using errcode = 'P0001';
$a$;
        dadded text := $a$    when 'buy_company_listing' then r := public.buy_company_listing((a ->> 'listing')::uuid, md5(p_request)::uuid);
    when 'confirm_company_release' then r := public.confirm_company_release((a ->> 'offer')::uuid);
    when 'fail_company_release' then r := public.fail_company_release((a ->> 'offer')::uuid);
$a$;
begin
  if position(marker in ops) = 0 then raise exception 'money_ops has changed'; end if;
  if position(dmarker in def) = 0 then raise exception 'dispatch has changed'; end if;
  execute replace(ops, marker, $a$array['buy_company_listing', 'confirm_company_release', 'fail_company_release', 'wallet_deposit',$a$);
  execute replace(def, dmarker, dadded || dmarker);
end $$;
