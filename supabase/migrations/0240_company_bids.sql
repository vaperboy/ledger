insert into public.player_market_rules (key, value, minimum, maximum) values
  ('company.band_low', 0.5, 0.1, 1),
  ('company.band_high', 1.5, 1, 10),
  ('company.max_bids', 6, 1, 50),
  ('company.bid_days', 7, 1, 30),
  ('company.sales_week', 3, 1, 50),
  ('company.pair_days', 30, 0, 365),
  ('company.rebuy_weeks', 2, 0, 52),
  ('company.bot_hours', 12, 0, 720),
  ('company.rounds', 3, 1, 20)
on conflict (key) do nothing;

alter table public.company_profit_records add column if not exists assets numeric(20, 2) not null default 0 check (assets >= 0);
alter table public.company_profit_records add column if not exists debts numeric(20, 2) not null default 0 check (debts >= 0);
alter table public.company_profit_records add column if not exists earnings numeric(20, 2) check (earnings >= 0);

alter table public.company_listings add column if not exists company_id bigint;
alter table public.company_listings add column if not exists earnings numeric(20, 2) not null default 0;
alter table public.company_listings add column if not exists assets numeric(20, 2) not null default 0;
alter table public.company_listings add column if not exists debts numeric(20, 2) not null default 0;
alter table public.company_listings add column if not exists package jsonb check (package is null or (jsonb_typeof(package) = 'object' and char_length(package::text) <= 200000));

update public.company_listings set status = 'withdrawn', updated_at = now() where status = 'open';

alter table public.company_offers drop constraint if exists company_offers_status_check;
alter table public.company_offers add constraint company_offers_status_check check (status in ('pending', 'accepted', 'declined', 'expired', 'withdrawn', 'outbid'));
alter table public.company_offers add column if not exists hold numeric(18, 2) not null default 0 check (hold >= 0);
alter table public.company_offers add column if not exists bought_week int;
alter table public.company_offers add column if not exists keep_team boolean not null default false;
alter table public.company_offers add column if not exists counter numeric(18, 2) check (counter > 0);
alter table public.company_offers add column if not exists counter_keep boolean not null default false;
alter table public.company_offers add column if not exists counters int not null default 0 check (counters >= 0);
alter table public.company_listings add column if not exists opened_at timestamptz not null default now();

create table private.company_devices (
  user_id uuid not null references public.profiles (id) on delete cascade,
  device_id text not null,
  primary key (user_id, device_id)
);
alter table private.company_devices enable row level security;

create or replace function private.company_records_apply(uid uuid, records jsonb, wk int, cur text) returns void language plpgsql security definer set search_path = '' as $$
declare e jsonb; ids bigint[] := '{}'; cid bigint;
begin
  if jsonb_array_length(records) > 200 then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  for e in select * from jsonb_array_elements(records) loop
    cid := (e ->> 'id')::numeric::bigint;
    ids := ids || cid;
    insert into public.company_profit_records (owner_id, company_id, first_week, yearly_profit_nok, assets, debts, earnings)
      values (uid, cid, wk, round(greatest(0, least(coalesce((e ->> 'value')::numeric, 0), 1000000000000)), 2),
              round(greatest(0, least(coalesce((e ->> 'assets')::numeric, 0), 1000000000000)), 2),
              round(greatest(0, least(coalesce((e ->> 'debts')::numeric, 0), 1000000000000)), 2),
              case when e ? 'earnings' then round(greatest(0, least((e ->> 'earnings')::numeric, 1000000000000)), 2) end)
      on conflict (owner_id, company_id) do update set yearly_profit_nok = excluded.yearly_profit_nok, assets = excluded.assets, debts = excluded.debts, earnings = excluded.earnings, updated_at = now();
  end loop;
  delete from public.company_profit_records where owner_id = uid and not (company_id = any (ids));
end $$;

create function private.company_in_band(price numeric, value numeric) returns boolean language sql stable security definer set search_path = '' as $$
  select price >= value * private.pm_num('company.band_low') - 0.005 and price <= value * private.pm_num('company.band_high') + 0.005;
$$;

create function private.company_earnings(r public.company_profit_records) returns numeric language sql stable security definer set search_path = '' as $$
  select least(coalesce(r.earnings, round(r.yearly_profit_nok * private.pm_num('company.profit_multiple'), 2)), round(r.yearly_profit_nok * private.pm_num('company.profit_multiple'), 2));
$$;

create function private.company_value(r public.company_profit_records) returns numeric language sql stable security definer set search_path = '' as $$
  select round(greatest(0, r.assets + private.company_earnings(r) - r.debts), 2);
$$;

create function private.company_seen(uid uuid) returns void language sql security definer set search_path = '' as $$
  insert into private.company_devices (user_id, device_id) select l.user_id, l.device_id from public.device_leases l where l.user_id = uid on conflict do nothing;
$$;

create function private.same_device(a uuid, b uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.company_devices x join private.company_devices y on y.device_id = x.device_id where x.user_id = a and y.user_id = b);
$$;

create function private.company_pair_busy(a uuid, b uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.company_offers o join public.company_listings l on l.id = o.listing_id
                  where o.status = 'accepted' and l.share >= 1 and o.answered_at > now() - make_interval(days => private.pm_num('company.pair_days')::int)
                    and ((l.owner_id = a and o.buyer_id = b) or (l.owner_id = b and o.buyer_id = a)));
$$;

create function private.company_sales_full(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select (select count(*) from public.company_offers o join public.company_listings l on l.id = o.listing_id
           where l.owner_id = uid and l.share >= 1 and o.status = 'accepted' and o.answered_at > now() - interval '7 days') >= private.pm_num('company.sales_week');
$$;

create function private.company_check_parties(seller uuid, buyer uuid, whole boolean) returns void language plpgsql security definer set search_path = '' as $$
begin
  if seller = buyer or private.linked(seller, buyer) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if private.same_device(seller, buyer) then raise exception 'same_device' using errcode = 'P0001'; end if;
  if private.is_blocked_between(seller, buyer) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if whole and private.company_pair_busy(seller, buyer) then raise exception 'pair_limit' using errcode = 'P0001'; end if;
  if whole and private.company_sales_full(seller) then raise exception 'sales_limit' using errcode = 'P0001'; end if;
end $$;

create function private.company_release(p_offer uuid, p_status text) returns void language plpgsql security definer set search_path = '' as $$
declare o public.company_offers; name text;
begin
  select * into o from public.company_offers where id = p_offer for update;
  if not found or o.status <> 'pending' then return; end if;
  update public.company_offers set status = p_status, hold = 0, answered_at = now() where id = o.id;
  if o.hold <= 0 then return; end if;
  if private.is_computer(o.buyer_id) then
    update private.computer_players set cash = cash + o.hold where user_id = o.buyer_id;
  elsif exists (select 1 from public.profiles where id = o.buyer_id) then
    select company_name into name from public.company_listings where id = o.listing_id;
    perform private.settle(o.buyer_id, o.hold, private.wallet_currency(o.buyer_id), 'company_bid_release', o.id::text,
      'Your bid money for ' || coalesce(name, 'a business') || ' is back', jsonb_build_object('offerID', o.id, 'amount', o.hold));
  end if;
end $$;

create function private.company_offer_removed() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if old.status = 'pending' and old.hold > 0 then
    if private.is_computer(old.buyer_id) then
      update private.computer_players set cash = cash + old.hold where user_id = old.buyer_id;
    elsif exists (select 1 from public.profiles where id = old.buyer_id) and pg_trigger_depth() < 8 then
      begin
        perform private.settle(old.buyer_id, old.hold, private.wallet_currency(old.buyer_id), 'company_bid_release', old.id::text,
          'Your bid money is back', jsonb_build_object('offerID', old.id, 'amount', old.hold));
      exception when foreign_key_violation then null;
      end;
    end if;
  end if;
  return old;
end $$;
create trigger company_offer_removed before delete on public.company_offers for each row execute function private.company_offer_removed();

create or replace function private.company_expire() returns void language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  update public.company_listings set status = 'withdrawn', updated_at = now() where status = 'open' and expires_at < now();
  for r in select o.id from public.company_offers o join public.company_listings l on l.id = o.listing_id
            where o.status = 'pending' and (l.status <> 'open' or o.created_at < now() - make_interval(days => private.pm_num('company.bid_days')::int))
            order by o.id for update of o skip locked loop
    perform private.company_release(r.id, 'expired');
  end loop;
end $$;

create function private.company_check_package(uid uuid, p_package jsonb, r public.company_profit_records) returns void language plpgsql security definer set search_path = '' as $$
declare e jsonb; k text; goods record; loans numeric; bills numeric; owed numeric; debts numeric; soft numeric;
begin
  if p_package is null or jsonb_typeof(p_package) <> 'object' or char_length(p_package::text) > 200000 or jsonb_typeof(p_package -> 'company') is distinct from 'object'
     or jsonb_typeof(p_package -> 'records') is distinct from 'array' or jsonb_array_length(p_package -> 'records') > 600
     or jsonb_typeof(p_package -> 'loans') is distinct from 'array' or jsonb_typeof(p_package -> 'bills') is distinct from 'array'
     or jsonb_typeof(p_package -> 'recv') is distinct from 'array' or jsonb_typeof(p_package -> 'contracts') is distinct from 'array'
     or jsonb_typeof(p_package -> 'leases') is distinct from 'array' then
    raise exception 'company_invalid' using errcode = 'P0001';
  end if;
  for e in select * from jsonb_array_elements(p_package -> 'records') loop
    k := e ->> 'k';
    if k not in ('plot', 'building', 'equipment', 'vehicle', 'stockLot', 'employmentContract') then raise exception 'company_invalid' using errcode = 'P0001'; end if;
    if not coalesce((e ->> 'own')::boolean, false) then
      if k <> 'building' then raise exception 'company_invalid' using errcode = 'P0001'; end if;
      continue;
    end if;
    if k <> 'stockLot' and not exists (select 1 from public.player_holdings h where h.owner_id = uid and h.kind = k and h.item_id = (e ->> 'id')::numeric::bigint) then
      raise exception 'not_held' using errcode = 'P0001';
    end if;
    if exists (select 1 from public.player_market_listings m where m.seller_id = uid and m.status = 'live' and m.asset_keys && array[k || ':' || (e ->> 'id')]) then
      raise exception 'company_listed' using errcode = 'P0001';
    end if;
  end loop;
  for goods in select x ->> 'good' as good, sum(coalesce((x ->> 'qty')::numeric, 0)) as qty
                 from jsonb_array_elements(p_package -> 'records') x where x ->> 'k' = 'stockLot' group by 1 loop
    if goods.good is not null and goods.qty > (select coalesce(sum(h.quantity), 0) from public.player_holdings h where h.owner_id = uid and h.kind = 'stockLot' and h.good = goods.good) then
      raise exception 'not_held' using errcode = 'P0001';
    end if;
  end loop;
  if exists (select 1 from jsonb_array_elements(p_package -> 'contracts') c where c ->> 'state' = 'late') then raise exception 'frozen' using errcode = 'P0001'; end if;
  if exists (select 1 from jsonb_array_elements(p_package -> 'contracts') c where coalesce(c ->> 'state', '') not in ('active', 'settled')
             or coalesce((c ->> 'workInProgress')::numeric, 0) > 0 or coalesce((c ->> 'cashPrice')::numeric, -1) < 0 or coalesce((c ->> 'contractPrice')::numeric, 0) <= 0
             or coalesce((c ->> 'paid')::numeric, -1) < 0 or coalesce((c ->> 'lateFees')::numeric, -1) < 0) then
    raise exception 'company_invalid' using errcode = 'P0001';
  end if;
  select coalesce(sum(greatest(0, (x ->> 'cashPrice')::numeric - round(least((x ->> 'paid')::numeric, (x ->> 'contractPrice')::numeric) * (x ->> 'cashPrice')::numeric / (x ->> 'contractPrice')::numeric))
                      + (x ->> 'lateFees')::numeric), 0) into owed from jsonb_array_elements(p_package -> 'contracts') x where x ->> 'state' <> 'settled';
  select coalesce(sum((x ->> 'bal')::numeric), 0) into loans from jsonb_array_elements(p_package -> 'loans') x;
  select coalesce(sum((x ->> 'a')::numeric), 0) into bills from jsonb_array_elements(p_package -> 'bills') x;
  debts := coalesce((p_package ->> 'debts')::numeric, 0);
  if abs(debts - r.debts) > 1 or loans + bills + owed > r.debts + 1 then raise exception 'hidden_debt' using errcode = 'P0001'; end if;
  select coalesce((p_package -> 'company' ->> 'inv')::numeric, 0) + coalesce(sum((x ->> 'a')::numeric), 0) into soft from jsonb_array_elements(p_package -> 'recv') x;
  if soft > r.assets + 1 then raise exception 'value_not_backed' using errcode = 'P0001'; end if;
end $$;

drop function public.publish_company_listing(text, text, text, text, text, numeric, numeric, integer, jsonb, numeric, numeric);

create function public.publish_company_listing(p_company_key text, p_company_id bigint, p_name text, p_trade text, p_country text, p_currency text, p_ask numeric,
    p_days integer, p_snapshot jsonb, p_share numeric, p_ownership numeric, p_package jsonb default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); old public.company_listings; r public.company_profit_records; whole boolean; value numeric; earn numeric; made uuid;
        wk int; bought int;
begin
  perform private.require_free(uid, 'trade');
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or p_company_id is null or p_company_key !~ ('\.C' || p_company_id || '$')
     or p_name is null or char_length(btrim(p_name)) not between 1 and 60
     or p_trade is null or char_length(p_trade) not between 1 and 40 or coalesce(p_country, '') !~ '^([A-Z]{2})?$' or p_currency is null or p_currency !~ '^[A-Z]{3}$'
     or p_ask is null or p_ask <= 0 or p_ask > 1250000000 or p_days is null or p_days not between 1 and 30
     or p_snapshot is null or jsonb_typeof(p_snapshot) <> 'object' or char_length(p_snapshot::text) > 20000 or p_share is null or p_share <= 0 or p_share > 1
     or p_ownership is null or p_ownership < 0 or p_ownership > 1 then
    raise exception 'company_invalid' using errcode = 'P0001';
  end if;
  whole := p_share >= 1;
  if whole and p_ownership < 0.9999 then raise exception 'not_held' using errcode = 'P0001'; end if;
  if not whole and p_share > p_ownership - 0.01 + 0.00005 then raise exception 'not_held' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('company_listing:' || uid::text, 0));
  perform private.company_seen(uid);
  select * into old from public.company_listings where owner_id = uid and company_key = p_company_key for update;
  if old.id is not null then
    if old.status = 'sold' and old.share >= 1 then raise exception 'listing_closed' using errcode = 'P0001'; end if;
    if old.status = 'open' and exists (select 1 from public.company_offers o where o.listing_id = old.id and o.status = 'pending') then
      raise exception 'company_has_bids' using errcode = 'P0001';
    end if;
  elsif (select count(*) from public.company_listings where owner_id = uid and status = 'open') >= 12 then
    raise exception 'too_many_listings' using errcode = 'P0001';
  end if;
  if whole and private.company_sales_full(uid) then raise exception 'sales_limit' using errcode = 'P0001'; end if;
  select * into r from public.company_profit_records where owner_id = uid and company_id = p_company_id;
  if not found then raise exception 'no_value' using errcode = 'P0001'; end if;
  select coalesce(a.game_week, 0) into wk from public.player_accounts a where a.owner_id = uid;
  select max(o.bought_week) into bought from public.company_offers o join public.company_listings l on l.id = o.listing_id
   where o.buyer_id = uid and o.status = 'accepted' and l.share >= 1 and o.bought_week is not null;
  if bought is not null and coalesce(wk, 0) - bought < private.pm_num('company.rebuy_weeks') and r.first_week >= bought then raise exception 'just_bought' using errcode = 'P0001'; end if;
  earn := private.company_earnings(r);
  value := round(greatest(0, r.assets + earn - r.debts) * p_share, 2);
  if value <= 0 then raise exception 'no_value' using errcode = 'P0001'; end if;
  if value > 1000000000 or value > private.server_nw_in(uid, 'NOK') * private.pm_num('value.nw_multiple') then raise exception 'value_not_backed' using errcode = 'P0001'; end if;
  if old.id is not null and now() - old.value_reported_at < interval '1 day' and (value / p_share > old.value / old.share * 1.25 or value / p_share < old.value / old.share * 0.75) then
    raise exception 'company_jump' using errcode = 'P0001';
  end if;
  if not private.company_in_band(p_ask, value) then raise exception 'company_band' using errcode = 'P0001'; end if;
  if whole then perform private.company_check_package(uid, p_package, r); end if;
  insert into public.company_listings as cl (owner_id, company_key, company_id, company_name, trade, country, currency, value, ask, snapshot, expires_at, share, ownership,
      earnings, assets, debts, package)
    values (uid, p_company_key, p_company_id, btrim(p_name), p_trade, coalesce(p_country, ''), p_currency, value, round(p_ask, 2), p_snapshot,
            now() + make_interval(days => p_days), round(p_share, 4), round(p_ownership, 4), round(earn * p_share, 2), round(r.assets * p_share, 2), round(r.debts * p_share, 2),
            case when whole then p_package end)
  on conflict (owner_id, company_key) do update set company_id = excluded.company_id, company_name = excluded.company_name, trade = excluded.trade, country = excluded.country,
    currency = excluded.currency, value = excluded.value, value_reported_at = case when cl.value = excluded.value then cl.value_reported_at else now() end,
    ask = excluded.ask, snapshot = excluded.snapshot, status = 'open', expires_at = excluded.expires_at, share = excluded.share, ownership = excluded.ownership,
    earnings = excluded.earnings, assets = excluded.assets, debts = excluded.debts, package = excluded.package,
    opened_at = case when cl.status = 'open' then cl.opened_at else now() end, sold_at = null, sold_seen_at = null, updated_at = now()
  returning cl.id into made;
  return jsonb_build_object('id', made, 'status', 'open', 'value', value);
end $$;

create or replace function public.withdraw_company_listing(p_company_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.company_listings; o record;
begin
  select * into l from public.company_listings where owner_id = uid and company_key = p_company_key for update;
  if not found then return jsonb_build_object('status', 'none'); end if;
  if l.status <> 'open' then return jsonb_build_object('status', l.status); end if;
  update public.company_listings set status = 'withdrawn', updated_at = now() where id = l.id;
  for o in select id from public.company_offers where listing_id = l.id and status = 'pending' order by id loop
    perform private.company_release(o.id, 'declined');
  end loop;
  return jsonb_build_object('status', 'withdrawn');
end $$;

create function private.company_hold_bid(p_listing uuid, p_buyer uuid, p_price numeric, p_request uuid, p_keep boolean, p_counters int) returns public.company_offers
language plpgsql security definer set search_path = '' as $$
declare l public.company_listings; o public.company_offers; tax numeric; total numeric;
begin
  select * into l from public.company_listings where id = p_listing;
  tax := round(p_price * private.transfer_tax_rate(private.company_tax_country(l)), 2);
  total := p_price + tax;
  if not private.wallet_can_pay(p_buyer, total, 'NOK') then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into public.company_offers (listing_id, buyer_id, price, status, request_id, tax_paid, hold, keep_team, counters)
    values (l.id, p_buyer, p_price, 'pending', p_request, tax, total, p_keep, p_counters) returning * into o;
  perform private.settle(p_buyer, -total, private.wallet_currency(p_buyer), 'company_bid_hold', o.id::text, 'Money held for your bid on ' || l.company_name,
    jsonb_build_object('offerID', o.id, 'amount', total));
  return o;
end $$;

create function public.place_company_bid(p_listing uuid, p_price numeric, p_request uuid, p_keep boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.company_listings; o public.company_offers; prev public.company_offers; take boolean; used int; low public.company_offers; price numeric;
begin
  perform private.require_free(uid, 'trade');
  if p_listing is null or p_request is null or p_price is null or p_price <= 0 or p_price > 1250000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('wallet:' || uid::text, 0));
  select * into o from public.company_offers where buyer_id = uid and request_id = p_request;
  if found then return jsonb_build_object('offerID', o.id, 'status', o.status, 'price', o.price, 'held', o.hold, 'repeated', true); end if;
  if (select count(*) from public.company_offers where buyer_id = uid and request_id is not null and created_at > now() - interval '1 hour') >= private.pm_num('company.rate_hour') then
    raise exception 'rate_limited' using errcode = 'P0001';
  end if;
  perform private.company_expire();
  perform private.company_seen(uid);
  select * into l from public.company_listings where id = p_listing for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if l.status <> 'open' or l.expires_at <= now() then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  perform private.company_check_parties(l.owner_id, uid, l.share >= 1);
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'bid_age' using errcode = 'P0001'; end if;
  price := round(p_price, 2);
  if not private.company_in_band(price, l.value) then raise exception 'company_band' using errcode = 'P0001'; end if;
  select * into prev from public.company_offers where listing_id = l.id and buyer_id = uid and status = 'pending';
  take := prev.counter is not null and price = prev.counter and (coalesce(p_keep, false) or not prev.counter_keep);
  select coalesce(max(counters), 0) into used from public.company_offers where listing_id = l.id and buyer_id = uid and created_at >= l.opened_at;
  if not coalesce(take, false) and (select count(*) from public.company_offers where listing_id = l.id and buyer_id = uid and created_at >= l.opened_at) >= private.pm_num('company.rounds') then
    raise exception 'round_limit' using errcode = 'P0001';
  end if;
  if prev.id is not null then perform private.company_release(prev.id, 'withdrawn'); end if;
  if (select count(*) from public.company_offers where listing_id = l.id and status = 'pending') >= private.pm_num('company.max_bids') then
    select * into low from public.company_offers where listing_id = l.id and status = 'pending' order by price, created_at desc limit 1;
    if price <= low.price then raise exception 'bid_too_low' using errcode = 'P0001'; end if;
    perform private.company_release(low.id, 'outbid');
  end if;
  if (select count(*) from public.company_offers where buyer_id = uid and status = 'pending') >= 10 then raise exception 'bid_limit' using errcode = 'P0001'; end if;
  o := private.company_hold_bid(l.id, uid, price, p_request, coalesce(p_keep, false), used);
  if coalesce(take, false) then
    perform private.company_complete(o.id);
    return jsonb_build_object('offerID', o.id, 'status', 'accepted', 'price', price, 'held', 0, 'repeated', false);
  end if;
  return jsonb_build_object('offerID', o.id, 'status', 'pending', 'price', price, 'held', o.hold, 'repeated', false);
end $$;

create function public.withdraw_company_bid(p_offer uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers;
begin
  select * into o from public.company_offers where id = p_offer and buyer_id = uid;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  perform 1 from public.company_listings where id = o.listing_id for update;
  select * into o from public.company_offers where id = p_offer for update;
  if o.status <> 'pending' then return jsonb_build_object('status', o.status, 'repeated', true); end if;
  perform private.company_release(o.id, 'withdrawn');
  return jsonb_build_object('status', 'withdrawn', 'repeated', false);
end $$;

create function private.company_complete(p_offer uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid; o public.company_offers; l public.company_listings; fee numeric; tax numeric; total numeric; cc text; buyer_name text; seller_name text;
        whole boolean; bot boolean; e jsonb; other record;
begin
  select * into o from public.company_offers where id = p_offer;
  select * into l from public.company_listings where id = o.listing_id for update;
  uid := l.owner_id;
  select * into o from public.company_offers where id = p_offer for update;
  if o.status <> 'pending' then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  perform private.require_free(uid, 'trade');
  if l.status <> 'open' or l.expires_at <= now() then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  if o.created_at < now() - make_interval(days => private.pm_num('company.bid_days')::int) then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  perform private.company_seen(uid);
  whole := l.share >= 1;
  bot := private.is_computer(o.buyer_id);
  perform private.company_check_parties(uid, o.buyer_id, whole);
  if not private.company_in_band(o.price, l.value) then raise exception 'company_band' using errcode = 'P0001'; end if;
  if whole and exists (select 1 from jsonb_array_elements(l.package -> 'records') x where (x ->> 'own')::boolean and x ->> 'k' <> 'stockLot'
       and not exists (select 1 from public.player_holdings h where h.owner_id = uid and h.kind = x ->> 'k' and h.item_id = (x ->> 'id')::numeric::bigint)) then
    raise exception 'not_held' using errcode = 'P0001';
  end if;
  cc := private.company_tax_country(l);
  fee := private.pm_fee(o.price);
  tax := o.tax_paid;
  total := o.price + tax;
  buyer_name := coalesce(private.display_name(o.buyer_id), 'A buyer');
  seller_name := private.display_name(uid);
  update public.company_offers set status = 'accepted', hold = 0, fee = private.pm_fee(o.price), answered_at = now(), delivered_at = now(),
      bought_week = (select a.game_week from public.player_accounts a where a.owner_id = o.buyer_id) where id = o.id;
  for other in select id from public.company_offers where listing_id = l.id and status = 'pending' order by id loop
    perform private.company_release(other.id, 'outbid');
  end loop;
  update public.company_listings set status = 'sold', sold_at = now(), updated_at = now() where id = l.id;
  if not bot then
    perform private.settle(o.buyer_id, o.hold, private.wallet_currency(o.buyer_id), 'company_bid_release', o.id::text,
      'Your bid money for ' || l.company_name || ' is used now', jsonb_build_object('offerID', o.id, 'amount', o.hold));
    perform private.settle(o.buyer_id, -total, private.wallet_currency(o.buyer_id), case when whole then 'company_purchase' else 'company_stake_purchase' end, o.id::text,
      case when whole then 'Bought ' || l.company_name || ' from ' || seller_name else 'Bought ' || round(l.share * 100) || '% of ' || l.company_name || ' from ' || seller_name end,
      jsonb_build_object('offerID', o.id, 'price', o.price, 'transferTax', tax, 'seller', seller_name, 'name', l.company_name, 'share', l.share, 'snapshot', l.snapshot,
                         'package', l.package, 'keepTeam', o.keep_team));
  end if;
  perform private.settle(uid, o.price - fee, private.wallet_currency(uid), case when whole then 'company_sale' else 'company_stake_sale' end, o.id::text,
    case when whole then 'Sold ' || l.company_name || ' to ' || buyer_name else 'Sold ' || round(l.share * 100) || '% of ' || l.company_name || ' to ' || buyer_name end,
    jsonb_build_object('offerID', o.id, 'listingKey', l.company_key, 'price', o.price, 'fee', fee, 'received', o.price - fee, 'buyer', buyer_name, 'name', l.company_name,
                       'share', l.share, 'transferTax', tax, 'package', whole, 'keepTeam', o.keep_team));
  perform private.treasury_post(cc, tax, 'company_transfer_tax', l.id::text);
  if whole and l.package is not null then
    for e in select * from jsonb_array_elements(l.package -> 'records') x where (x ->> 'own')::boolean and x ->> 'k' <> 'stockLot' loop
      delete from public.player_holdings where owner_id = uid and kind = e ->> 'k' and item_id = (e ->> 'id')::numeric::bigint;
      insert into public.holding_retired (owner_id, kind, item_id) values (uid, e ->> 'k', (e ->> 'id')::numeric::bigint) on conflict do nothing;
    end loop;
    delete from public.company_profit_records where owner_id = uid and company_id = l.company_id;
    for other in select x.id, x.buyer_id, x.title from public.private_offers x
                  where x.seller_id = uid and x.kind = 'company' and x.target = 'own.' || l.company_id and x.status in ('open', 'countered', 'agreed')
                    and md5(x.id::text)::uuid is distinct from o.request_id for update loop
      perform private.offer_close(other.id, 'declined');
      perform private.offer_tell(other.buyer_id, other.id, 'declined', 'Offer not accepted', other.title || ' was sold to another player. Your money is back.', 'n');
    end loop;
  end if;
  return jsonb_build_object('offerID', o.id, 'status', 'accepted', 'price', o.price, 'fee', fee, 'transferTax', tax, 'repeated', false);
end $$;

create function private.company_buy_private(p_listing uuid, p_buyer uuid, p_price numeric, p_request uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare l public.company_listings; o public.company_offers; prev uuid;
begin
  select * into l from public.company_listings where id = p_listing for update;
  if not found or l.status <> 'open' or l.expires_at <= now() then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  perform private.require_free(p_buyer, 'trade');
  perform private.company_seen(p_buyer);
  for prev in select id from public.company_offers where listing_id = l.id and buyer_id = p_buyer and status = 'pending' loop
    perform private.company_release(prev, 'withdrawn');
  end loop;
  o := private.company_hold_bid(l.id, p_buyer, p_price, p_request, false, 0);
  return private.company_complete(o.id);
end $$;

create function public.answer_company_bid(p_offer uuid, p_accept boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings;
begin
  if p_offer is null or p_accept is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into o from public.company_offers where id = p_offer;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if l.owner_id <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into o from public.company_offers where id = p_offer for update;
  if o.status <> 'pending' then return jsonb_build_object('status', o.status, 'price', o.price, 'fee', o.fee, 'transferTax', o.tax_paid, 'repeated', true); end if;
  if not p_accept then
    perform private.company_release(o.id, 'declined');
    return jsonb_build_object('status', 'declined', 'repeated', false);
  end if;
  return private.company_complete(o.id);
end $$;

create function public.counter_company_bid(p_offer uuid, p_price numeric, p_keep boolean default false) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings; amount numeric; keep boolean := coalesce(p_keep, false); tax numeric; extra numeric; draw numeric;
begin
  if p_offer is null or p_price is null or p_price <= 0 or p_price > 1250000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.require_free(uid, 'trade');
  select * into o from public.company_offers where id = p_offer;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if l.owner_id <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into o from public.company_offers where id = p_offer for update;
  if o.status <> 'pending' then return jsonb_build_object('status', o.status, 'repeated', true); end if;
  if l.status <> 'open' or l.expires_at <= now() or o.created_at < now() - make_interval(days => private.pm_num('company.bid_days')::int) then
    raise exception 'listing_closed' using errcode = 'P0001';
  end if;
  amount := round(p_price, 2);
  if o.counter = amount and o.counter_keep = keep then return jsonb_build_object('status', 'pending', 'counter', amount, 'repeated', true); end if;
  if not private.company_in_band(amount, l.value) then raise exception 'company_band' using errcode = 'P0001'; end if;
  if amount < o.price or (amount = o.price and not (keep and not o.keep_team)) then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if o.counters >= private.pm_num('company.rounds') then raise exception 'round_limit' using errcode = 'P0001'; end if;
  update public.company_offers set counter = amount, counter_keep = keep, counters = counters + 1 where id = o.id;
  if private.is_computer(o.buyer_id) then
    draw := (('x' || substr(md5(l.id::text), 5, 4))::bit(16)::int) / 65535.0;
    tax := round(amount * private.transfer_tax_rate(private.company_tax_country(l)), 2);
    extra := amount + tax - o.hold;
    if amount <= greatest(o.price, l.value * (0.95 + 0.25 * draw)) and exists (select 1 from private.computer_players p where p.user_id = o.buyer_id and not p.paused and p.cash >= extra) then
      update private.computer_players set cash = cash - extra where user_id = o.buyer_id;
      update public.company_offers set price = counter, tax_paid = tax, hold = hold + extra, keep_team = counter_keep where id = o.id;
      perform private.company_complete(o.id);
      return jsonb_build_object('status', 'accepted', 'counter', amount, 'repeated', false);
    end if;
  end if;
  return jsonb_build_object('status', 'pending', 'counter', amount, 'repeated', false);
end $$;

create function private.company_bots_bid() returns void language plpgsql security definer set search_path = '' as $$
declare l public.company_listings; bot record; price numeric; tax numeric; draw numeric; made uuid;
begin
  for l in select c.* from public.company_listings c
            where c.status = 'open' and c.expires_at > now() and c.updated_at <= now() - make_interval(hours => private.pm_num('company.bot_hours')::int)
              and not private.is_computer(c.owner_id)
              and not exists (select 1 from public.company_offers o join private.computer_players p on p.user_id = o.buyer_id where o.listing_id = c.id)
              and (select count(*) from public.company_offers o where o.listing_id = c.id and o.status = 'pending') < private.pm_num('company.max_bids')
            order by c.updated_at limit 10 for update skip locked loop
    draw := (('x' || substr(md5(l.id::text), 1, 4))::bit(16)::int) / 65535.0;
    price := round(l.value * (0.85 + 0.35 * draw), 2);
    price := least(price, l.ask);
    continue when not private.company_in_band(price, l.value);
    tax := round(price * private.transfer_tax_rate(private.company_tax_country(l)), 2);
    select p.user_id into bot from private.computer_players p
      where not p.paused and p.cash >= price + tax and (l.share < 1 or not private.company_pair_busy(l.owner_id, p.user_id))
      order by (p.country_code = l.country) desc, md5(l.id::text || p.user_id::text) limit 1;
    continue when bot.user_id is null or (l.share >= 1 and private.company_sales_full(l.owner_id));
    update private.computer_players set cash = cash - price - tax where user_id = bot.user_id;
    insert into public.company_offers (listing_id, buyer_id, price, status, tax_paid, hold) values (l.id, bot.user_id, price, 'pending', tax, price + tax);
  end loop;
end $$;

create or replace function public.company_market() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.company_expire();
  perform private.company_bots_bid();
  return jsonb_build_object(
    'listings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', l.id, 'ownerID', l.owner_id, 'ownerName', p.display_name, 'profileCode', p.code, 'isFriend', private.are_friends(uid, l.owner_id),
        'currency', l.currency, 'value', l.value, 'ask', l.ask, 'share', l.share, 'name', l.company_name, 'trade', l.trade, 'country', l.country,
        'earnings', l.earnings, 'assets', l.assets, 'debts', l.debts,
        'transferTaxRate', private.transfer_tax_rate(private.company_tax_country(l)), 'feeRate', private.pm_num('fee.rate'),
        'bids', (select count(*) from public.company_offers o where o.listing_id = l.id and o.status = 'pending'),
        'myBid', (select jsonb_build_object('id', o.id, 'price', o.price, 'held', o.hold, 'keep', o.keep_team, 'counter', coalesce(o.counter, 0), 'counterKeep', o.counter_keep,
                  'roundsLeft', greatest(0, private.pm_num('company.rounds') - (select count(*) from public.company_offers k where k.listing_id = l.id and k.buyer_id = uid and k.created_at >= l.opened_at))) from public.company_offers o where o.listing_id = l.id and o.buyer_id = uid and o.status = 'pending'),
        'daysLeft', greatest(0, ceil(extract(epoch from l.expires_at - now()) / 86400.0)), 'snapshot', l.snapshot) order by l.ask, l.id)
      from public.company_listings l join public.profiles p on p.id = l.owner_id
     where l.status = 'open' and l.owner_id <> uid and p.deleted_at is null and not private.is_blocked_between(uid, l.owner_id)), '[]'::jsonb),
    'mine', coalesce((select jsonb_agg(jsonb_build_object('key', l.company_key, 'id', l.id, 'status', l.status, 'share', l.share, 'name', l.company_name, 'trade', l.trade,
        'value', l.value, 'ask', l.ask, 'earnings', l.earnings, 'assets', l.assets, 'debts', l.debts,
        'soldFor', coalesce((select o.price from public.company_offers o where o.listing_id = l.id and o.status = 'accepted' limit 1), 0),
        'transferTaxRate', private.transfer_tax_rate(private.company_tax_country(l)), 'feeRate', private.pm_num('fee.rate'),
        'bids', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'buyerID', o.buyer_id, 'name', coalesce(b.display_name, 'Player'), 'level', b.level, 'price', o.price,
                            'keep', o.keep_team, 'counter', coalesce(o.counter, 0), 'counterKeep', o.counter_keep, 'countersLeft', greatest(0, private.pm_num('company.rounds') - o.counters),
                            'daysLeft', greatest(0, ceil(extract(epoch from o.created_at + make_interval(days => private.pm_num('company.bid_days')::int) - now()) / 86400.0)))
                          order by o.price desc, o.created_at)
                          from public.company_offers o join public.profiles b on b.id = o.buyer_id where o.listing_id = l.id and o.status = 'pending'), '[]'::jsonb)))
      from public.company_listings l where l.owner_id = uid), '[]'::jsonb));
end $$;

create or replace function private.push_on_company_sale() returns trigger language plpgsql security definer set search_path = '' as $$
declare owner uuid; name text;
begin
  if exists (select 1 from public.private_offers x where x.buyer_id = new.buyer_id and md5(x.id::text)::uuid = new.request_id) then return new; end if;
  select owner_id, company_name into owner, name from public.company_listings where id = new.listing_id;
  if tg_op = 'INSERT' and new.status = 'pending' then
    perform private.queue_push(owner, 'sale', 'New bid for ' || name, 'Open Ledger to answer.', 'company:' || new.id);
  elsif tg_op = 'UPDATE' and new.status = 'pending' and new.counters > old.counters and not private.is_computer(new.buyer_id) then
    perform private.queue_push(new.buyer_id, 'sale', 'A new price for ' || name, 'Open Ledger to answer.', 'company:' || new.id || ':c' || new.counters);
  elsif tg_op = 'UPDATE' and old.status = 'pending' and not private.is_computer(new.buyer_id) and new.status in ('accepted', 'declined', 'outbid', 'expired') then
    perform private.queue_push(new.buyer_id, 'sale', case when new.status = 'accepted' then 'You bought ' || name else 'Your bid for ' || name || ' ended' end,
      case when new.status = 'accepted' then 'Open Ledger to take it over.' else 'Your money is back.' end, 'company:' || new.id || ':' || new.status);
  end if;
  return new;
end $$;
drop trigger push_on_company_sale on public.company_offers;
create trigger push_on_company_sale after insert or update on public.company_offers for each row execute function private.push_on_company_sale();

drop function public.buy_company_listing(uuid, uuid);
delete from private.gate_rules where rpc = 'buy_company_listing';
insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('place_company_bid', 20, 300, true, true), ('counter_company_bid', 20, 300, true, true), ('withdraw_company_bid', 20, 300, true, true), ('answer_company_bid', 20, 300, true, true)
on conflict (rpc) do nothing;

revoke all on function private.company_in_band(numeric, numeric), private.company_seen(uuid), private.same_device(uuid, uuid), private.company_pair_busy(uuid, uuid),
  private.company_sales_full(uuid), private.company_check_parties(uuid, uuid, boolean), private.company_release(uuid, text), private.company_offer_removed(),
  private.company_check_package(uuid, jsonb, public.company_profit_records), private.company_bots_bid(), private.company_complete(uuid),
  private.company_earnings(public.company_profit_records), private.company_value(public.company_profit_records), private.company_hold_bid(uuid, uuid, numeric, uuid, boolean, int),
  private.company_buy_private(uuid, uuid, numeric, uuid) from public, anon, authenticated;
revoke execute on function public.publish_company_listing(text, bigint, text, text, text, text, numeric, integer, jsonb, numeric, numeric, jsonb), public.place_company_bid(uuid, numeric, uuid, boolean), public.counter_company_bid(uuid, numeric, boolean),
  public.withdraw_company_bid(uuid), public.answer_company_bid(uuid, boolean) from public, anon;
grant execute on function public.publish_company_listing(text, bigint, text, text, text, text, numeric, integer, jsonb, numeric, numeric, jsonb), public.place_company_bid(uuid, numeric, uuid, boolean), public.counter_company_bid(uuid, numeric, boolean),
  public.withdraw_company_bid(uuid), public.answer_company_bid(uuid, boolean) to authenticated;

do $$
declare ops text := pg_get_functiondef('private.money_ops()'::regprocedure); marker text := $a$'buy_company_listing', $a$;
        def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        dmarker text := $a$    when 'buy_company_listing' then r := public.buy_company_listing((a ->> 'listing')::uuid, md5(p_request)::uuid);
$a$;
        dadded text := $a$    when 'place_company_bid' then r := public.place_company_bid((a ->> 'listing')::uuid, (a ->> 'price')::numeric, md5(p_request)::uuid, coalesce((a ->> 'keep')::boolean, false));
    when 'counter_company_bid' then r := public.counter_company_bid((a ->> 'offer')::uuid, (a ->> 'price')::numeric, coalesce((a ->> 'keep')::boolean, false));
    when 'withdraw_company_bid' then r := public.withdraw_company_bid((a ->> 'offer')::uuid);
    when 'answer_company_bid' then r := public.answer_company_bid((a ->> 'offer')::uuid, (a ->> 'accept')::boolean);
$a$;
begin
  if position(marker in ops) = 0 then raise exception 'money_ops has changed'; end if;
  if position(dmarker in def) = 0 then raise exception 'dispatch has changed'; end if;
  execute replace(ops, marker, $a$'place_company_bid', 'counter_company_bid', 'withdraw_company_bid', 'answer_company_bid', $a$);
  execute replace(def, dmarker, dadded);
end $$;
