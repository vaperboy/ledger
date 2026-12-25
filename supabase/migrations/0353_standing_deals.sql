insert into public.city_rules (key, value) values
  ('dealMissedLimit', 3),
  ('dealDeliveryDays', 7),
  ('spacePriceMin', 500),
  ('spacePriceMax', 20000),
  ('spaceSlots', 3),
  ('spaceDays', 7)
on conflict (key) do nothing;

create table public.goods_deals (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.profiles (id) on delete cascade,
  seller_company text not null check (char_length(seller_company) between 1 and 64),
  buyer_id uuid not null references public.profiles (id) on delete cascade,
  buyer_company text not null check (char_length(buyer_company) between 1 and 64),
  good text not null,
  quantity int not null check (quantity > 0),
  unit_price numeric(14, 2) not null check (unit_price > 0),
  currency text not null,
  status text not null default 'offered' check (status in ('offered', 'live', 'ended')),
  end_reason text check (end_reason in ('declined', 'expired', 'buyer', 'seller', 'stopped')),
  missed int not null default 0,
  missed_total int not null default 0,
  ending boolean not null default false,
  delivered bigint not null default 0,
  deliveries int not null default 0,
  next_due timestamptz,
  created_at timestamptz not null default now(),
  answered_at timestamptz
);
create unique index goods_deal_live on public.goods_deals (buyer_id, buyer_company, good) where status = 'live';
create unique index goods_deal_offered on public.goods_deals (seller_id, buyer_id, buyer_company, good) where status = 'offered';
create index goods_deal_seller on public.goods_deals (seller_id, status);
create index goods_deal_buyer on public.goods_deals (buyer_id, status);
create index goods_deal_due on public.goods_deals (next_due) where status = 'live';

create table public.warehouse_spaces (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  place_id text not null references public.city_places (id) on delete cascade,
  price bigint not null check (price > 0),
  status text not null default 'open' check (status in ('open', 'closed')),
  created_at timestamptz not null default now()
);
create unique index warehouse_space_open on public.warehouse_spaces (place_id) where status = 'open';
create index warehouse_space_owner on public.warehouse_spaces (owner_id);
create index warehouse_space_place on public.warehouse_spaces (place_id);

create table public.warehouse_tenants (
  space_id uuid not null references public.warehouse_spaces (id) on delete cascade,
  tenant_id uuid not null references public.profiles (id) on delete cascade,
  next_due timestamptz not null,
  since timestamptz not null default now(),
  primary key (space_id, tenant_id)
);
create index warehouse_tenant_by on public.warehouse_tenants (tenant_id);

alter table public.goods_deals enable row level security;
alter table public.warehouse_spaces enable row level security;
alter table public.warehouse_tenants enable row level security;
revoke all on public.goods_deals, public.warehouse_spaces, public.warehouse_tenants from public, anon, authenticated;

create function private.goods_deal_end(p_deal uuid, p_reason text) returns void language sql security definer set search_path = '' as $$
  update public.goods_deals set status = 'ended', end_reason = p_reason, next_due = null where id = p_deal and status <> 'ended';
$$;

create function private.goods_deal_deliver(p_deal uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare d public.goods_deals; l public.player_market_listings; was text; qty int; done boolean := false;
begin
  select * into d from public.goods_deals where id = p_deal for update;
  if private.is_blocked_between(d.buyer_id, d.seller_id) or private.linked(d.buyer_id, d.seller_id) then return false; end if;
  select * into l from public.player_market_listings x
   where x.seller_id = d.seller_id and x.kind = 'goods' and x.good = d.good and x.currency = d.currency and x.status = 'live'
     and x.expires_at > now() and x.quantity > 0 and x.unit_price <= d.unit_price
   order by x.unit_price, x.id limit 1;
  if not found then return false; end if;
  qty := least(d.quantity, l.quantity);
  was := coalesce(current_setting('request.jwt.claim.sub', true), '');
  begin
    perform set_config('request.jwt.claim.sub', d.buyer_id::text, true);
    perform public.player_market_buy(l.id, md5(d.id::text || ':' || d.deliveries::text)::uuid, qty, false);
    done := true;
  exception when sqlstate 'P0001' then done := false;
  end;
  perform set_config('request.jwt.claim.sub', was, true);
  if done then
    update public.goods_deals set delivered = delivered + qty, deliveries = deliveries + 1, missed = 0 where id = d.id;
  end if;
  return done;
end $$;

create function public.goods_deal_offer(p_company text, p_to uuid, p_to_company text, p_listing uuid, p_quantity int) returns uuid
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_listings; theirs text; made uuid; fee bigint;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  perform private.city_service_company(uid, p_company);
  if p_to = uid then raise exception 'own_building' using errcode = 'P0001'; end if;
  theirs := private.city_service_company(p_to, p_to_company);
  if private.is_blocked_between(uid, p_to) or exists (select 1 from public.city_service_mutes m where m.owner_id = p_to and m.muted_id = uid and m.muted_company = p_company) then
    raise exception 'muted' using errcode = 'P0001';
  end if;
  if private.linked(uid, p_to) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  select * into l from public.player_market_listings where id = p_listing and seller_id = uid and status = 'live' and kind = 'goods' and expires_at > now();
  if not found or p_quantity is null or p_quantity < 1 or p_quantity > l.quantity then raise exception 'not_found' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.city_trade_uses u where u.trade = theirs and u.good = l.good) then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
  if exists (select 1 from public.goods_deals where seller_id = uid and buyer_id = p_to and buyer_company = p_to_company and good = l.good and status in ('offered', 'live')) then
    raise exception 'already_offered' using errcode = 'P0001';
  end if;
  if (select count(*) from public.goods_deals where seller_id = uid and seller_company = p_company and created_at > now() - interval '1 day')
     + (select count(*) from public.city_service_offers where from_id = uid and from_company = p_company and sort in ('service', 'order') and created_at > now() - interval '1 day')
     >= private.city_service_daily(uid, p_company) then
    raise exception 'offer_limit' using errcode = 'P0001';
  end if;
  fee := greatest(1, round(private.city_num('serviceOfferFee') / private.market_fx(private.wallet_currency(uid))));
  if not private.city_can_pay(uid, fee) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into public.goods_deals (seller_id, seller_company, buyer_id, buyer_company, good, quantity, unit_price, currency)
    values (uid, p_company, p_to, p_to_company, l.good, p_quantity, l.unit_price, l.currency) returning id into made;
  perform private.city_note(uid, -fee, 'city_service_fee', 'Offer sent', 'Cost of sending an offer to another business.', made::text, jsonb_build_object('tone', 'n', 'companyKey', p_company));
  perform private.city_service_tell(p_to, 'city_service_offer', 'Weekly supply offered', 'A business offers to supply your company every week.', made::text, 'bid');
  return made;
end $$;

create function public.goods_deal_answer(p_deal uuid, p_accept boolean) returns text language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); d public.goods_deals;
begin
  perform private.city_user_lock(uid);
  select * into d from public.goods_deals where id = p_deal and buyer_id = uid for update;
  if not found or d.status <> 'offered' or d.created_at <= now() - make_interval(days => private.city_num('serviceWaitDays')::int) then
    raise exception 'offer_gone' using errcode = 'P0001';
  end if;
  if not p_accept then
    perform private.goods_deal_end(d.id, 'declined');
    perform private.city_service_tell(d.seller_id, 'city_service_answer', 'Offer declined', 'Your weekly supply offer was declined.', d.id::text || ':no', 'bid');
    return 'declined';
  end if;
  perform private.require_free(uid, 'trade');
  perform private.goods_deal_end(g.id, 'buyer') from public.goods_deals g where g.buyer_id = uid and g.buyer_company = d.buyer_company and g.good = d.good and g.status = 'live';
  update public.goods_deals set status = 'live', answered_at = now(), next_due = now() + make_interval(days => private.city_num('dealDeliveryDays')::int) where id = d.id;
  if not private.goods_deal_deliver(d.id) then raise exception 'cannot_deliver' using errcode = 'P0001'; end if;
  perform private.city_service_tell(d.seller_id, 'city_service_answer', 'Weekly supply agreed', 'Your supply offer was accepted. Keep the goods listed.', d.id::text || ':yes', 'bid');
  return 'live';
end $$;

create function public.goods_deal_stop(p_deal uuid) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); d public.goods_deals; by_whom text;
begin
  select * into d from public.goods_deals where id = p_deal and (buyer_id = uid or seller_id = uid) and status <> 'ended' for update;
  if not found or d.ending then raise exception 'offer_gone' using errcode = 'P0001'; end if;
  by_whom := case when d.buyer_id = uid then 'buyer' else 'seller' end;
  if d.status = 'offered' then
    perform private.goods_deal_end(d.id, by_whom);
    return;
  end if;
  update public.goods_deals set ending = true, end_reason = by_whom where id = d.id;
  perform private.city_service_tell(case when d.buyer_id = uid then d.seller_id else d.buyer_id end, 'city_service_answer', 'Weekly supply ending',
    'The other side ends the weekly supply after the next delivery.', d.id::text || ':end', 'bid');
end $$;

create function private.goods_deal_name(uid uuid, p_company text) returns text language sql stable security definer set search_path = '' as $$
  select name from public.companies_public where owner_id = uid and company_key = p_company;
$$;

create function private.goods_deal_json(d public.goods_deals) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', d.id, 'good', d.good, 'quantity', d.quantity, 'unitPrice', d.unit_price, 'currency', d.currency, 'status', d.status,
    'sellerName', private.goods_deal_name(d.seller_id, d.seller_company), 'buyerName', private.goods_deal_name(d.buyer_id, d.buyer_company),
    'sellerID', d.seller_id, 'sellerCompany', d.seller_company, 'buyerCompany', d.buyer_company, 'delivered', d.delivered, 'missed', d.missed,
    'nextDue', extract(epoch from d.next_due), 'answeredAt', extract(epoch from d.answered_at), 'deliveries', d.deliveries,
    'missedTotal', d.missed_total, 'ending', d.ending, 'buyerID', d.buyer_id,
    'sellerPlayer', private.display_name(d.seller_id), 'buyerPlayer', private.display_name(d.buyer_id),
    'sellerCity', (select city from public.companies_public where owner_id = d.seller_id and company_key = d.seller_company));
$$;

create function public.goods_deal_prospects(p_listing uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_listings;
begin
  select * into l from public.player_market_listings where id = p_listing and seller_id = uid and status = 'live' and kind = 'goods';
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('ownerID', c.owner_id, 'company', c.company_key, 'name', c.name, 'city', c.city, 'trade', c.trade) order by c.name, c.owner_id)
    from (select c.* from public.companies_public c
           where c.owner_id <> uid and c.country = l.country_code and not private.is_computer(c.owner_id)
             and exists (select 1 from public.city_trade_uses u where u.trade = private.city_trade_id(c.trade) and u.good = l.good)
             and not private.is_blocked_between(uid, c.owner_id) and not private.linked(uid, c.owner_id)
             and not exists (select 1 from public.city_service_mutes m where m.owner_id = c.owner_id and m.muted_id = uid)
           order by c.name, c.owner_id limit 30) c), '[]'::jsonb);
end $$;

create function private.warehouse_holds(uid uuid, p_place text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.city_holds h join public.city_places p on p.id = h.place_id
    where h.owner_id = uid and h.place_id = p_place and p.area = 3
      and (p.kind = 'warehouse' or 'warehouse' = any (p.uses) or (h.asset_kind = 'building' and p.kind = 'emptyPlot')));
$$;

create function private.warehouse_space_json(w public.warehouse_spaces, viewer uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', w.id, 'placeID', p.id, 'address', p.address, 'countryCode', p.country_code, 'cityID', p.city_id, 'price', w.price,
    'ownerName', private.display_name(w.owner_id), 'mine', w.owner_id = viewer,
    'taken', (select count(*) from public.warehouse_tenants t where t.space_id = w.id), 'slots', private.city_num('spaceSlots'),
    'rented', exists (select 1 from public.warehouse_tenants t where t.space_id = w.id and t.tenant_id = viewer),
    'tenants', case when w.owner_id = viewer then coalesce((select jsonb_agg(private.display_name(t.tenant_id) order by t.since)
      from public.warehouse_tenants t where t.space_id = w.id), '[]'::jsonb) else '[]'::jsonb end)
  from public.city_places p where p.id = w.place_id;
$$;

create function public.warehouse_space_offer(p_place text, p_price bigint) returns uuid language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  if not private.warehouse_holds(uid, p_place) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_price is null or p_price < private.city_num('spacePriceMin') or p_price > private.city_num('spacePriceMax') then
    raise exception 'price_outside_market' using errcode = 'P0001';
  end if;
  update public.warehouse_spaces set price = p_price where place_id = p_place and status = 'open' and owner_id = uid returning id into made;
  if made is null then
    update public.warehouse_spaces set status = 'closed' where place_id = p_place and status = 'open';
    insert into public.warehouse_spaces (owner_id, place_id, price) values (uid, p_place, p_price) returning id into made;
  end if;
  return made;
end $$;

create function private.warehouse_space_charge(p_space public.warehouse_spaces, p_tenant uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare charged bigint; paid bigint; ref text := md5(p_space.id::text || ':' || p_tenant::text) || ':' || extract(epoch from now())::bigint::text;
begin
  charged := round(p_space.price / private.market_fx(private.wallet_currency(p_tenant)));
  if not private.city_can_pay(p_tenant, charged) then return false; end if;
  paid := round(p_space.price / private.market_fx(private.wallet_currency(p_space.owner_id)));
  perform private.city_note(p_tenant, -charged, 'city_space_paid', 'Warehouse space', 'A week of rented warehouse space.', ref, jsonb_build_object('tone', 'n'));
  perform private.city_note(p_space.owner_id, paid, 'city_space_rent', 'Warehouse space', 'A week of rent for space in your warehouse.', ref, jsonb_build_object('tone', 'good'));
  return true;
end $$;

create function public.warehouse_space_take(p_space uuid) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); w public.warehouse_spaces;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into w from public.warehouse_spaces where id = p_space and status = 'open' for update;
  if not found or w.owner_id = uid or private.is_blocked_between(uid, w.owner_id) or not private.warehouse_holds(w.owner_id, w.place_id) then
    raise exception 'offer_gone' using errcode = 'P0001';
  end if;
  if private.linked(uid, w.owner_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if exists (select 1 from public.warehouse_tenants where space_id = w.id and tenant_id = uid) then raise exception 'already_offered' using errcode = 'P0001'; end if;
  if (select count(*) from public.warehouse_tenants where space_id = w.id) >= private.city_num('spaceSlots') then raise exception 'company_full' using errcode = 'P0001'; end if;
  if not private.warehouse_space_charge(w, uid) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into public.warehouse_tenants (space_id, tenant_id, next_due) values (w.id, uid, now() + make_interval(days => private.city_num('spaceDays')::int));
  perform private.city_service_tell(w.owner_id, 'city_service_answer', 'Space rented', 'A player rents space in your warehouse.', w.id::text || ':' || uid::text, 'bid');
end $$;

create function public.warehouse_space_leave(p_space uuid) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  delete from public.warehouse_tenants where space_id = p_space and tenant_id = uid;
end $$;

create function private.warehouse_space_shut(p_space uuid) returns void language plpgsql security definer set search_path = '' as $$
declare t record;
begin
  update public.warehouse_spaces set status = 'closed' where id = p_space;
  for t in delete from public.warehouse_tenants where space_id = p_space returning tenant_id loop
    perform private.city_service_tell(t.tenant_id, 'city_service_answer', 'Warehouse space ended', 'The space you rented is no longer offered.', p_space::text || ':' || t.tenant_id::text || ':shut', 'bid');
  end loop;
end $$;

create function public.warehouse_space_close(p_space uuid) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if not exists (select 1 from public.warehouse_spaces where id = p_space and owner_id = uid and status = 'open') then raise exception 'offer_gone' using errcode = 'P0001'; end if;
  perform private.warehouse_space_shut(p_space);
end $$;

create function public.goods_deal_inbox() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); fresh timestamptz := now() - make_interval(days => private.city_num('serviceWaitDays')::int);
begin
  return jsonb_build_object(
    'toAnswer', coalesce((select jsonb_agg(private.goods_deal_json(d) order by d.created_at, d.id) from public.goods_deals d
                           where d.buyer_id = uid and d.status = 'offered' and d.created_at > fresh), '[]'::jsonb),
    'sent', coalesce((select jsonb_agg(private.goods_deal_json(d) order by d.created_at, d.id) from public.goods_deals d
                           where d.seller_id = uid and d.status = 'offered' and d.created_at > fresh), '[]'::jsonb),
    'buying', coalesce((select jsonb_agg(private.goods_deal_json(d) order by d.created_at, d.id) from public.goods_deals d
                           where d.buyer_id = uid and d.status = 'live'), '[]'::jsonb),
    'selling', coalesce((select jsonb_agg(private.goods_deal_json(d) order by d.created_at, d.id) from public.goods_deals d
                           where d.seller_id = uid and d.status = 'live'), '[]'::jsonb),
    'rentedCountries', coalesce((select jsonb_agg(distinct p.country_code) from public.warehouse_tenants t
                           join public.warehouse_spaces w on w.id = t.space_id join public.city_places p on p.id = w.place_id
                           where t.tenant_id = uid and w.status = 'open'), '[]'::jsonb));
end $$;

create function public.warehouse_space_board(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return jsonb_build_object(
    'spaces', coalesce((select jsonb_agg(private.warehouse_space_json(w, uid) order by w.price, w.id)
      from public.warehouse_spaces w join public.city_places p on p.id = w.place_id
     where w.status = 'open' and p.country_code = p_country and not private.is_blocked_between(uid, w.owner_id)), '[]'::jsonb),
    'places', coalesce((select jsonb_agg(jsonb_build_object('placeID', p.id, 'address', p.address) order by p.address)
      from public.city_holds h join public.city_places p on p.id = h.place_id
     where h.owner_id = uid and p.country_code = p_country and private.warehouse_holds(uid, p.id)), '[]'::jsonb),
    'priceMin', private.city_num('spacePriceMin'), 'priceMax', private.city_num('spacePriceMax'));
end $$;

create function private.goods_deal_tick() returns void language plpgsql security definer set search_path = '' as $$
declare d public.goods_deals; w public.warehouse_spaces; t record;
begin
  update public.goods_deals set status = 'ended', end_reason = 'expired'
    where status = 'offered' and created_at <= now() - make_interval(days => private.city_num('serviceWaitDays')::int);
  for d in select * from public.goods_deals where status = 'live' and next_due <= now() order by next_due, id for update skip locked loop
    update public.goods_deals set next_due = now() + make_interval(days => private.city_num('dealDeliveryDays')::int) where id = d.id;
    if d.ending then
      perform private.goods_deal_deliver(d.id);
      perform private.goods_deal_end(d.id, d.end_reason);
      continue;
    end if;
    continue when private.goods_deal_deliver(d.id);
    update public.goods_deals set missed = missed + 1, missed_total = missed_total + 1 where id = d.id;
    if d.missed + 1 >= private.city_num('dealMissedLimit') then
      perform private.goods_deal_end(d.id, 'stopped');
      perform private.city_service_tell(d.buyer_id, 'city_service_answer', 'Weekly supply ended', 'Deliveries failed several weeks in a row.', d.id::text || ':stop', 'bid');
      perform private.city_service_tell(d.seller_id, 'city_service_answer', 'Weekly supply ended', 'Deliveries failed several weeks in a row.', d.id::text || ':stop', 'bid');
    end if;
  end loop;
  for w in select * from public.warehouse_spaces where status = 'open' loop
    if not private.warehouse_holds(w.owner_id, w.place_id) then perform private.warehouse_space_shut(w.id); end if;
  end loop;
  for t in select x.space_id, x.tenant_id from public.warehouse_tenants x where x.next_due <= now() loop
    select * into w from public.warehouse_spaces where id = t.space_id;
    if private.warehouse_space_charge(w, t.tenant_id) then
      update public.warehouse_tenants set next_due = now() + make_interval(days => private.city_num('spaceDays')::int) where space_id = t.space_id and tenant_id = t.tenant_id;
    else
      delete from public.warehouse_tenants where space_id = t.space_id and tenant_id = t.tenant_id;
      perform private.city_service_tell(t.tenant_id, 'city_service_answer', 'Warehouse space ended', 'There was not enough money for the rent.', t.space_id::text || ':broke', 'bid');
    end if;
  end loop;
end $$;

revoke all on function private.goods_deal_end(uuid, text), private.goods_deal_deliver(uuid), private.goods_deal_name(uuid, text),
  private.goods_deal_json(public.goods_deals), private.warehouse_holds(uuid, text), private.warehouse_space_json(public.warehouse_spaces, uuid),
  private.warehouse_space_charge(public.warehouse_spaces, uuid), private.warehouse_space_shut(uuid), private.goods_deal_tick()
  from public, anon, authenticated;
revoke execute on function public.goods_deal_offer(text, uuid, text, uuid, int), public.goods_deal_answer(uuid, boolean), public.goods_deal_stop(uuid),
  public.goods_deal_prospects(uuid), public.goods_deal_inbox(), public.warehouse_space_offer(text, bigint), public.warehouse_space_take(uuid),
  public.warehouse_space_leave(uuid), public.warehouse_space_close(uuid), public.warehouse_space_board(text) from public, anon;
grant execute on function public.goods_deal_offer(text, uuid, text, uuid, int), public.goods_deal_answer(uuid, boolean), public.goods_deal_stop(uuid),
  public.goods_deal_prospects(uuid), public.goods_deal_inbox(), public.warehouse_space_offer(text, bigint), public.warehouse_space_take(uuid),
  public.warehouse_space_leave(uuid), public.warehouse_space_close(uuid), public.warehouse_space_board(text) to authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-goods-deals', '23 * * * *', 'select private.goods_deal_tick()');
  end if;
end $$;
