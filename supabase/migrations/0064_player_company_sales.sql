-- Selling a whole company to another player. Safe to run again.
-- The seller lists a company with an asking price and a snapshot of it; the server bounds the price against the value the seller reports (the same bands
-- as the startup resale) and a reported value may only move in steps. Buyers offer, the seller answers. On accept the server records the deal once and books both
-- sides as settlements: the seller's game removes the company and takes the price, the buyer's game rebuilds the company from the snapshot and pays.
-- Nobody sets their own payout: the amounts are the stored offer price and the transfer tax.

create table if not exists public.company_listings (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null check (char_length(company_key) between 1 and 64),
  company_name text not null check (char_length(company_name) between 1 and 60),
  trade text not null check (char_length(trade) between 1 and 40),
  country text not null default '' check (country = '' or country ~ '^[A-Z]{2}$'),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  value numeric(18, 2) not null check (value > 0 and value <= 1000000000),
  value_reported_at timestamptz not null default now(),
  ask numeric(18, 2) not null check (ask > 0 and ask <= 1250000000),
  snapshot jsonb not null check (jsonb_typeof(snapshot) = 'object' and char_length(snapshot::text) <= 4000),
  status text not null default 'open' check (status in ('open', 'sold', 'withdrawn')),
  expires_at timestamptz not null,
  sold_at timestamptz,
  sold_seen_at timestamptz,
  updated_at timestamptz not null default now(),
  unique (owner_id, company_key)
);
create index if not exists company_listings_open on public.company_listings (ask) where status = 'open';

create table if not exists public.company_offers (
  id uuid primary key default gen_random_uuid(),
  listing_id uuid not null references public.company_listings (id) on delete cascade,
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  price numeric(18, 2) not null check (price > 0 and price <= 1250000000),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'expired')),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  delivered_at timestamptz,
  seen_at timestamptz,
  buyer_cash numeric(18, 2) not null default 0,
  cash_at timestamptz not null default now(),
  reversed_at timestamptz
);
create unique index if not exists company_offer_open on public.company_offers (listing_id, buyer_id) where status = 'pending';
create index if not exists company_offers_buyer on public.company_offers (buyer_id, status);
create index if not exists company_offers_listing on public.company_offers (listing_id, status);

alter table public.company_listings enable row level security;
alter table public.company_offers enable row level security;
revoke all on public.company_listings, public.company_offers from anon, authenticated;
grant select on public.company_listings, public.company_offers to authenticated;

drop policy if exists company_listings_owner on public.company_listings;
create policy company_listings_owner on public.company_listings for select to authenticated using (owner_id = auth.uid());
drop policy if exists company_offers_party on public.company_offers;
create policy company_offers_party on public.company_offers for select to authenticated
  using (buyer_id = auth.uid() or exists (select 1 from public.company_listings l where l.id = listing_id and l.owner_id = auth.uid()));

-- Listings past their days close, and offers nobody answered in two weeks lapse.
create or replace function private.company_expire() returns void language plpgsql security definer set search_path = '' as $$
begin
  update public.company_listings set status = 'withdrawn', updated_at = now() where status = 'open' and expires_at < now();
  update public.company_offers o set status = 'expired', answered_at = now()
   where o.status = 'pending' and (o.created_at < now() - interval '14 days'
     or exists (select 1 from public.company_listings l where l.id = o.listing_id and l.status <> 'open'));
end $$;

-- The seller lists or updates a whole company. The asking price must sit near the reported value, and a value reported within the day may only move by a quarter.
create or replace function public.publish_company_listing(p_company_key text, p_name text, p_trade text, p_country text, p_currency text, p_value numeric,
    p_ask numeric, p_days int, p_snapshot jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); old public.company_listings;
begin
  perform private.require_free(uid, 'trade');
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or p_name is null or char_length(btrim(p_name)) not between 1 and 60
     or p_trade is null or char_length(p_trade) not between 1 and 40 or coalesce(p_country, '') !~ '^([A-Z]{2})?$' or p_currency is null or p_currency !~ '^[A-Z]{3}$'
     or p_value is null or p_value <= 0 or p_value > 1000000000 or p_ask is null or p_ask <= 0 or p_ask > 1250000000 or p_days is null or p_days not between 1 and 30
     or p_snapshot is null or jsonb_typeof(p_snapshot) <> 'object' or char_length(p_snapshot::text) > 4000 then
    raise exception 'invalid_listing' using errcode = 'P0001';
  end if;
  if p_ask < p_value * private.rule_num('band.startup_low') - 0.005 or p_ask > p_value * private.rule_num('band.startup_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  select * into old from public.company_listings where owner_id = uid and company_key = p_company_key for update;
  if found then
    if old.status = 'sold' then return; end if;
    if old.status = 'open' and now() - old.value_reported_at < interval '1 day' and old.value <> round(p_value, 2)
       and (p_value > old.value * 1.25 or p_value < old.value * 0.75) then
      raise exception 'value_jump' using errcode = 'P0001';
    end if;
  elsif (select count(*) from public.company_listings where owner_id = uid and status = 'open') >= 12 then
    raise exception 'too_many_listings' using errcode = 'P0001';
  end if;
  insert into public.company_listings (owner_id, company_key, company_name, trade, country, currency, value, ask, snapshot, expires_at)
    values (uid, p_company_key, btrim(p_name), p_trade, coalesce(p_country, ''), p_currency, round(p_value, 2), round(p_ask, 2), p_snapshot, now() + make_interval(days => p_days))
  on conflict (owner_id, company_key) do update set company_name = excluded.company_name, trade = excluded.trade, country = excluded.country, currency = excluded.currency,
    value = excluded.value, value_reported_at = case when public.company_listings.value = excluded.value and public.company_listings.status = 'open'
                                                      then public.company_listings.value_reported_at else now() end,
    ask = excluded.ask, snapshot = excluded.snapshot, status = 'open', expires_at = excluded.expires_at, updated_at = now()
    where public.company_listings.status <> 'sold';
end $$;

-- The seller takes the company off the market; offers still waiting lapse with it.
create or replace function public.withdraw_company_listing(p_company_key text) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  update public.company_offers o set status = 'expired', answered_at = now()
    from public.company_listings l where o.listing_id = l.id and l.owner_id = uid and l.company_key = p_company_key and o.status = 'pending';
  update public.company_listings set status = 'withdrawn', updated_at = now() where owner_id = uid and company_key = p_company_key and status = 'open';
end $$;

-- Everything the company market shows this player: open companies of other players, offers that reached their own, answers to their offers, and
-- listings of theirs that were sold and whose game has not yet let the company go.
create or replace function public.company_market() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.company_expire();
  return jsonb_build_object(
    'myLinkKey', coalesce((select link_key from public.profiles where id = uid), ''),
    'listings', coalesce((select jsonb_agg(jsonb_build_object(
        'id', l.id, 'ownerID', l.owner_id, 'ownerName', p.display_name, 'profileCode', p.code, 'linkKey', coalesce(p.link_key, ''),
        'isFriend', private.are_friends(uid, l.owner_id), 'currency', l.currency, 'value', l.value, 'ask', l.ask,
        'daysLeft', greatest(0, ceil(extract(epoch from l.expires_at - now()) / 86400.0)), 'snapshot', l.snapshot) order by l.ask, l.id)
      from public.company_listings l join public.profiles p on p.id = l.owner_id
     where l.status = 'open' and l.owner_id <> uid and p.deleted_at is null and not private.is_blocked_between(uid, l.owner_id)), '[]'::jsonb),
    'incoming', coalesce((select jsonb_agg(jsonb_build_object(
        'id', o.id, 'companyKey', l.company_key, 'name', p.display_name, 'profileCode', p.code, 'price', o.price, 'currency', l.currency) order by o.created_at)
      from public.company_offers o join public.company_listings l on l.id = o.listing_id join public.profiles p on p.id = o.buyer_id
     where l.owner_id = uid and o.status = 'pending' and o.delivered_at is null), '[]'::jsonb),
    'answers', coalesce((select jsonb_agg(jsonb_build_object('id', o.id, 'name', l.company_name, 'price', o.price, 'currency', l.currency) order by o.answered_at)
      from public.company_offers o join public.company_listings l on l.id = o.listing_id
     where o.buyer_id = uid and o.status in ('declined', 'expired') and o.seen_at is null), '[]'::jsonb),
    'sold', coalesce((select jsonb_agg(l.company_key) from public.company_listings l where l.owner_id = uid and l.status = 'sold' and l.sold_seen_at is null), '[]'::jsonb),
    'mine', coalesce((select jsonb_agg(l.company_key) from public.company_listings l where l.owner_id = uid and l.status = 'open'), '[]'::jsonb),
    'offered', coalesce((select jsonb_agg(o.listing_id) from public.company_offers o where o.buyer_id = uid and o.status = 'pending'), '[]'::jsonb));
end $$;

-- A buyer offers a price for a listed company. The price must sit in the same band around the reported value, so an offer cannot be a way to move money for nothing.
drop function if exists public.make_company_offer(uuid, numeric);
create or replace function public.make_company_offer(p_listing uuid, p_price numeric, p_cash numeric) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.company_listings; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.supply_limit(uid, 'company_offer', 30);
  perform private.company_expire();
  select * into l from public.company_listings where id = p_listing and status = 'open' for update;
  if not found then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  if l.owner_id = uid then raise exception 'own_listing' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, l.owner_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, l.owner_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.cs_days((select created_at from public.profiles where id = uid)) < 4 then raise exception 'new_account' using errcode = 'P0001'; end if;
  if p_price is null or p_price <= 0 or p_price < l.value * private.rule_num('band.startup_low') - 0.005 or p_price > l.value * private.rule_num('band.startup_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  if p_cash is null or p_cash < 0 or p_cash > 1000000000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if exists (select 1 from public.company_offers where listing_id = l.id and buyer_id = uid and status = 'pending') then raise exception 'already_offered' using errcode = 'P0001'; end if;
  if (select count(*) from public.company_offers where listing_id = l.id and status = 'pending') >= 6 then raise exception 'offers_full' using errcode = 'P0001'; end if;
  if (select count(*) from public.company_offers where buyer_id = uid and status = 'pending') >= 10 then raise exception 'too_many_offers' using errcode = 'P0001'; end if;
  insert into public.company_offers (listing_id, buyer_id, price, buyer_cash) values (l.id, uid, round(p_price, 2), round(p_cash, 2)) returning id into made;
  return jsonb_build_object('id', made);
end $$;

-- The seller answers an offer on their own company. Accepting records the sale once and books both sides as settlements; answering again returns what was done.
create or replace function public.answer_company_offer(p_offer uuid, p_accept boolean) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings; tax numeric; bcc text; buyer_name text; seller_name text;
begin
  select * into o from public.company_offers where id = p_offer for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if l.owner_id <> uid then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.status <> 'pending' then return jsonb_build_object('status', o.status, 'repeated', true); end if;
  if not p_accept then
    update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
    return jsonb_build_object('status', 'declined', 'repeated', false);
  end if;
  perform private.require_free(uid, 'trade');
  if l.status <> 'open' then raise exception 'listing_closed' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, o.buyer_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  if private.linked(uid, o.buyer_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if o.price < l.value * private.rule_num('band.startup_low') - 0.005 or o.price > l.value * private.rule_num('band.startup_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001';
  end if;
  select country_code into bcc from public.profiles where id = o.buyer_id;
  tax := round(o.price * private.transfer_tax_rate(bcc), 2);
  -- The buyer's game reports its cash; an offer the buyer can no longer pay fails here instead of leaving them overdrawn.
  if o.buyer_cash < o.price + tax or o.cash_at < now() - interval '3 days' then
    update public.company_offers set status = 'declined', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
    return jsonb_build_object('status', 'buyer_short', 'repeated', false);
  end if;
  buyer_name := private.display_name(o.buyer_id);
  seller_name := private.display_name(uid);
  update public.company_offers set status = 'accepted', answered_at = now(), delivered_at = coalesce(delivered_at, now()) where id = o.id;
  update public.company_offers set status = 'declined', answered_at = now() where listing_id = l.id and status = 'pending';
  update public.company_listings set status = 'sold', sold_at = now(), updated_at = now() where id = l.id;
  perform private.settle(uid, o.price, l.currency, 'company_sale', o.id::text, 'Sold ' || l.company_name || ' to ' || buyer_name,
    jsonb_build_object('listingKey', l.company_key, 'price', o.price, 'buyer', buyer_name, 'name', l.company_name));
  perform private.settle(o.buyer_id, -(o.price + tax), l.currency, 'company_purchase', o.id::text, 'Bought ' || l.company_name || ' from ' || seller_name,
    jsonb_build_object('offerID', o.id, 'price', o.price, 'transferTax', tax, 'seller', seller_name, 'name', l.company_name, 'snapshot', l.snapshot));
  perform private.treasury_post(bcc, tax, 'company_transfer_tax', l.id::text);
  update public.company_offers set buyer_cash = greatest(0, buyer_cash - o.price - tax) where buyer_id = o.buyer_id and status = 'pending';
  return jsonb_build_object('status', 'accepted', 'price', o.price, 'repeated', false);
end $$;

-- The buyer's game says how much cash it holds now, so offers are judged against it when the seller answers.
create or replace function public.report_company_cash(p_cash numeric) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_cash is null or p_cash < 0 or p_cash > 1000000000000 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  update public.company_offers set buyer_cash = round(p_cash, 2), cash_at = now() where buyer_id = uid and status = 'pending';
end $$;

-- The buyer's game could not rebuild the company it was sold, so it did not book the purchase. The deal is undone once: the buyer is refunded, the
-- seller's price is taken back, and both are told in the settlement label. Only a deal accepted in the last day, and only by its buyer.
create or replace function public.reverse_company_purchase(p_offer uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); o public.company_offers; l public.company_listings; tax numeric; bcc text;
begin
  select * into o from public.company_offers where id = p_offer and buyer_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if o.reversed_at is not null then return jsonb_build_object('status', 'reversed', 'repeated', true); end if;
  select * into l from public.company_listings where id = o.listing_id for update;
  if o.status <> 'accepted' or o.answered_at < now() - interval '1 day' then raise exception 'invalid_action' using errcode = 'P0001'; end if;
  -- A buyer may have one deal undone in 30 days; more than that is for support to look at.
  if exists (select 1 from public.company_offers where buyer_id = uid and reversed_at > now() - interval '30 days') then raise exception 'reversal_limit' using errcode = 'P0001'; end if;
  select country_code into bcc from public.profiles where id = uid;
  tax := round(o.price * private.transfer_tax_rate(bcc), 2);
  update public.company_offers set reversed_at = now() where id = o.id;
  perform private.settle(uid, o.price + tax, l.currency, 'company_refund', o.id::text, 'Refund: ' || l.company_name || ' could not be handed over',
    jsonb_build_object('offerID', o.id, 'name', l.company_name));
  perform private.settle(l.owner_id, -o.price, l.currency, 'company_sale_reversed', o.id::text, 'Sale of ' || l.company_name || ' undone: the buyer could not take it over',
    jsonb_build_object('offerID', o.id, 'name', l.company_name, 'listingKey', l.company_key, 'snapshot', l.snapshot));
  perform private.treasury_post(bcc, -tax, 'company_transfer_tax_refund', l.id::text);
  return jsonb_build_object('status', 'reversed', 'repeated', false);
end $$;

-- Each device says which offers, answers and sold companies it has taken, so none is shown twice.
create or replace function public.ack_company_deals(p_incoming uuid[], p_answers uuid[], p_sold text[]) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if coalesce(cardinality(p_incoming), 0) > 100 or coalesce(cardinality(p_answers), 0) > 100 or coalesce(cardinality(p_sold), 0) > 100 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  update public.company_offers o set delivered_at = coalesce(o.delivered_at, now())
    from public.company_listings l where o.listing_id = l.id and l.owner_id = uid and o.id = any (coalesce(p_incoming, '{}'));
  update public.company_offers set seen_at = coalesce(seen_at, now()) where buyer_id = uid and status <> 'pending' and id = any (coalesce(p_answers, '{}'));
  update public.company_listings set sold_seen_at = coalesce(sold_seen_at, now()) where owner_id = uid and status = 'sold' and company_key = any (coalesce(p_sold, '{}'));
end $$;

revoke execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb), public.withdraw_company_listing(text),
  public.company_market(), public.make_company_offer(uuid, numeric, numeric), public.answer_company_offer(uuid, boolean), public.ack_company_deals(uuid[], uuid[], text[]),
  public.report_company_cash(numeric), public.reverse_company_purchase(uuid) from public, anon;
grant execute on function public.publish_company_listing(text, text, text, text, text, numeric, numeric, int, jsonb), public.withdraw_company_listing(text),
  public.company_market(), public.make_company_offer(uuid, numeric, numeric), public.answer_company_offer(uuid, boolean), public.ack_company_deals(uuid[], uuid[], text[]),
  public.report_company_cash(numeric), public.reverse_company_purchase(uuid) to authenticated;
