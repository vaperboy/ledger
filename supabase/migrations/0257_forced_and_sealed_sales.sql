alter table public.player_market_listings add column debt numeric(18, 2) not null default 0 check (debt >= 0);

create function private.sale_force_place(p_seller uuid, p_kind text, p_item bigint, p_country text, p_debt numeric, p_request uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare k text := case p_kind when 'plot' then 'plot' when 'building' then 'buildingForSale' end; cur text; v numeric; price numeric; made uuid;
        ends timestamptz := now() + make_interval(hours => private.pm_num('sale.auction_hours')::int);
begin
  select currency into cur from public.player_market_countries where code = p_country;
  if k is null or cur is null then raise exception 'invalid_listing' using errcode = 'P0001'; end if;
  v := private.pm_holdings_reference(p_seller, k, array[p_kind || ':' || p_item]);
  price := round(v * private.pm_num('sale.forced_share'), 2);
  update public.player_market_listings set status = 'withdrawn', closed_at = now()
   where seller_id = p_seller and status = 'live' and not forced and asset_keys && array[p_kind || ':' || p_item];
  insert into public.player_market_listings (seller_id, request_id, kind, country_code, currency, assets, asset_keys, quantity_listed, quantity, unit_price, expires_at,
      method, reserve, ends_at, forced, debt)
    values (p_seller, p_request, k, p_country, cur, jsonb_build_array(jsonb_build_object('kind', p_kind, 'id', p_item)), array[p_kind || ':' || p_item], 1, 1, price,
      ends + interval '7 days', 'auction', price, ends, true, coalesce(p_debt, 0))
    returning id into made;
  return made;
end $$;

create function public.sale_repossess(p_kind text, p_item bigint, p_country text, p_request uuid, p_package jsonb default null, p_design text default null,
  p_city text default null, p_title text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); made uuid; v numeric; ends timestamptz; price numeric;
begin
  if p_kind is null or p_kind not in ('home', 'plot', 'building') or p_item is null or p_request is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('pm_create:' || uid::text, 0));
  if p_kind = 'home' then
    select id into made from public.home_listings where seller_id = uid and building_id = p_item and forced and (status in ('open', 'agreed') or request_id = p_request) limit 1;
  else
    select id into made from public.player_market_listings where seller_id = uid and forced and asset_keys && array[p_kind || ':' || p_item]
      and (status in ('live', 'agreed') or request_id = p_request) limit 1;
  end if;
  if made is not null then return jsonb_build_object('listingID', made, 'kind', p_kind, 'duplicate', true); end if;
  perform private.require_free(uid, 'trade');
  if not exists (select 1 from public.player_holdings where owner_id = uid and kind = case p_kind when 'plot' then 'plot' else 'building' end and item_id = p_item) then
    raise exception 'not_held' using errcode = 'P0001';
  end if;
  if p_kind = 'home' then
    v := private.home_value(uid, p_item, p_design, p_country);
    update public.home_listings set status = 'withdrawn' where seller_id = uid and building_id = p_item and status = 'open' and not forced;
    made := (public.home_list(p_request, p_item, p_design, p_country, p_city, p_title, round(v, 2), p_package) ->> 'id')::uuid;
    price := round(v * private.pm_num('sale.forced_share'), 2);
    ends := now() + make_interval(hours => private.pm_num('sale.auction_hours')::int);
    update public.home_listings set forced = true, method = 'auction', price = price_of.p, reserve = price_of.p, ends_at = ends, expires_at = ends + interval '7 days'
      from (select price as p) price_of where id = made;
  else
    made := private.sale_force_place(uid, p_kind, p_item, p_country, 0, p_request);
    if p_package is not null and p_package ->> 'k' = p_kind and jsonb_typeof(p_package -> 'd') = 'object' then
      update public.player_market_listings set package = p_package where id = made;
    end if;
  end if;
  return jsonb_build_object('listingID', made, 'kind', p_kind, 'duplicate', false);
end $$;
revoke all on function public.sale_repossess(text, bigint, text, uuid, jsonb, text, text, text) from public, anon;
grant execute on function public.sale_repossess(text, bigint, text, uuid, jsonb, text, text, text) to authenticated;

create function private.sale_forced_home_end() returns trigger language plpgsql security definer set search_path = '' as $$
declare sold boolean := new.status = 'sold';
begin
  perform private.pm_note(new.seller_id, 0, private.wallet_currency(new.seller_id), 'repossession', 'repo:' || new.id,
    case when sold then 'Your home was sold at auction' else 'Nobody bid at the auction' end,
    jsonb_build_object('title', 'Auction ended', 'tone', 'bad', 'itemKind', 'home', 'itemID', new.building_id, 'outcome', case when sold then 'sold' else 'unsold' end,
      'net', case when sold then new.price - round(new.price * private.pm_num('home.fee'), 2) else 0 end));
  return new;
end $$;
create trigger sale_forced_home_end after update of status on public.home_listings for each row
  when (new.forced and old.status in ('open', 'agreed') and new.status in ('sold', 'withdrawn', 'expired')) execute function private.sale_forced_home_end();

create function private.sale_forced_place_done(new public.player_market_listings) returns void language plpgsql security definer set search_path = '' as $$
#variable_conflict use_variable
declare sold boolean := new.status = 'sold'; k text := split_part(new.asset_keys[1], ':', 1); item bigint := split_part(new.asset_keys[1], ':', 2)::bigint;
        net numeric; h public.city_holds; p public.city_places; back bigint;
begin
  net := case when sold then new.unit_price - private.pm_fee(new.unit_price) else 0 end;
  if new.debt = 0 then
    perform private.pm_note(new.seller_id, 0, new.currency, 'repossession', 'repo:' || new.id,
      case when sold then 'Your property was sold at auction' else 'Nobody bid at the auction' end,
      jsonb_build_object('title', 'Auction ended', 'tone', 'bad', 'itemKind', k, 'itemID', item, 'outcome', case when sold then 'sold' else 'unsold' end, 'net', net));
  elsif sold then
    perform private.settle(new.seller_id, -least(new.debt, net), private.wallet_currency(new.seller_id), 'city_tax', 'repo:' || new.id, 'Land tax taken from the sale',
      jsonb_build_object('title', 'Land tax paid', 'tone', 'n', 'gameMoney', -least(new.debt, net)));
  else
    select * into h from public.city_holds where owner_id = new.seller_id and asset_kind = k and item_id = item for update;
    if found then
      select * into p from public.city_places where id = h.place_id;
      back := greatest(0, p.base_price * private.city_num('sellBackPercent')::bigint / 100 - h.arrears);
      delete from public.city_holds where place_id = h.place_id;
      perform private.city_note(h.owner_id, back, 'city_return', 'The city took a place back', 'Nobody bid: ' || p.address || '.', h.place_id,
        jsonb_build_object('release', h.place_id, 'tone', 'bad'));
    end if;
  end if;
end $$;

create function private.sale_forced_place_end() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  perform private.sale_forced_place_done(new);
  return new;
end $$;
create trigger sale_forced_place_end after update of status on public.player_market_listings for each row
  when (new.forced and old.status in ('live', 'agreed') and new.status in ('withdrawn', 'expired')) execute function private.sale_forced_place_end();

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.city_bill_one(text)'::regprocedure);
  a := 'value := greatest(0, p.base_price * private.city_num(''sellBackPercent'')::bigint / 100 - h.arrears);';
  if position(a in def) = 0 then raise exception 'city_bill_one changed'; end if;
  execute replace(def, a, 'if h.asset_kind in (''plot'', ''building'') and h.item_id is not null
       and exists (select 1 from public.player_holdings x where x.owner_id = h.owner_id and x.kind = h.asset_kind and x.item_id = h.item_id)
       and exists (select 1 from public.player_market_countries c where c.code = p.country_code) then
      perform private.sale_force_place(h.owner_id, h.asset_kind, h.item_id, p.country_code, h.arrears, null);
      perform private.city_note(h.owner_id, 0, ''city_auction'', ''A place goes to auction'', ''Land tax was not paid: '' || p.address || ''.'', h.place_id, jsonb_build_object(''tone'', ''bad''));
      return;
    end if;
    ' || a);
end $$;

insert into public.city_rules (key, value) values ('sealedBids', 1), ('sealedHours', 24), ('sealedCapPercent', 300) on conflict (key) do nothing;

create table private.rare_places (place_id text primary key references public.city_places (id) on delete cascade);
create table private.sealed_lots (
  id uuid primary key default gen_random_uuid(),
  place_id text not null references public.city_places (id) on delete cascade,
  country_code text not null,
  closes_at timestamptz not null,
  done_at timestamptz
);
create unique index sealed_lots_open on private.sealed_lots (place_id) where done_at is null;
create index sealed_lots_due on private.sealed_lots (closes_at) where done_at is null;
create table private.sealed_bids (
  lot_id uuid not null references private.sealed_lots (id) on delete cascade,
  bidder_id uuid not null references public.profiles (id) on delete cascade,
  amount bigint not null check (amount > 0),
  request_id uuid not null,
  won boolean,
  created_at timestamptz not null default clock_timestamp(),
  primary key (lot_id, bidder_id)
);
create index sealed_bids_bidder on private.sealed_bids (bidder_id);
revoke all on private.rare_places, private.sealed_lots, private.sealed_bids from public, anon, authenticated;

create function private.sealed_place(uid uuid, p public.city_places) returns boolean language sql stable security definer set search_path = '' as $$
  select private.city_num('sealedBids') >= 1 and not p.starter
     and coalesce(to_jsonb(p) ->> 'role', '') not in ('home', 'public')
     and (p.kind = 'emptyPlot' or exists (select 1 from private.rare_places r where r.place_id = p.id))
     and not exists (select 1 from public.city_holds h where h.place_id = p.id)
     and exists (select 1 from public.city_holds h where h.owner_id = uid);
$$;

create function private.sealed_minimum(uid uuid, p public.city_places) returns bigint language sql stable security definer set search_path = '' as $$
  select p.base_price * private.city_multiplier(private.city_held(uid, p.country_code, p.city_id, p.area) + 1, private.city_open_places(p.country_code, p.city_id, p.area)) / 1000;
$$;

create function private.sealed_close(p_lot uuid) returns void language plpgsql security definer set search_path = '' as $$
declare l private.sealed_lots; p public.city_places; b private.sealed_bids; winner uuid;
begin
  select * into l from private.sealed_lots where id = p_lot for update;
  if not found or l.done_at is not null or l.closes_at > now() then return; end if;
  select * into p from public.city_places where id = l.place_id for update;
  if not exists (select 1 from public.city_holds where place_id = l.place_id) then
    select s.bidder_id into winner from private.sealed_bids s join public.profiles u on u.id = s.bidder_id and u.deleted_at is null
     where s.lot_id = l.id order by s.amount desc, s.created_at, s.bidder_id limit 1;
  end if;
  for b in select * from private.sealed_bids where lot_id = l.id order by bidder_id loop
    if b.bidder_id is distinct from winner then
      update private.sealed_bids set won = false where lot_id = l.id and bidder_id = b.bidder_id;
      perform private.settle(b.bidder_id, b.amount, private.wallet_currency(b.bidder_id), 'property_release', 'sealed:' || l.id, 'Your sealed bid is back',
        jsonb_build_object('amount', b.amount, 'place', l.place_id));
      perform private.sale_tell(b.bidder_id, l.id, 'sealed_lost', 'Sealed bid not taken', 'Your money for ' || p.address || ' is back.', 'n');
    else
      update private.sealed_bids set won = true where lot_id = l.id and bidder_id = b.bidder_id;
      insert into public.city_holds (place_id, owner_id, tenure, source, paid, billed_until, empty_since)
        values (l.place_id, b.bidder_id, 'own', 'city', b.amount, now() + private.city_period(), now());
      perform private.treasury_post(l.country_code, b.amount, 'sealed_sale', l.id::text);
      perform private.city_taken_more(p.country_code, p.city_id, p.area);
      perform private.sale_tell(b.bidder_id, l.id, 'sealed_won', 'Your sealed bid won', p.address || ' is yours.', 'good');
    end if;
  end loop;
  update private.sealed_lots set done_at = now() where id = l.id;
end $$;

create function private.sealed_tick() returns int language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  for r in select id from private.sealed_lots where done_at is null and closes_at <= now() order by closes_at limit 100 loop
    perform private.sealed_close(r.id);
    n := n + 1;
  end loop;
  return n;
end $$;

create function private.sealed_json(uid uuid, p public.city_places) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('placeID', p.id, 'address', p.address, 'country', p.country_code, 'city', p.city_id, 'landM2', p.land_m2,
    'minimum', private.sealed_minimum(uid, p), 'maximum', private.sealed_minimum(uid, p) * private.city_num('sealedCapPercent')::bigint / 100,
    'secondsLeft', (select greatest(0, ceil(extract(epoch from l.closes_at - now()))) from private.sealed_lots l where l.place_id = p.id and l.done_at is null),
    'myBid', (select b.amount from private.sealed_bids b join private.sealed_lots l on l.id = b.lot_id where l.place_id = p.id and l.done_at is null and b.bidder_id = uid));
$$;

create function public.sealed_read(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r record; out jsonb;
begin
  for r in select l.id from private.sealed_lots l where l.done_at is null and l.closes_at <= now() loop
    perform private.sealed_close(r.id);
  end loop;
  select coalesce(jsonb_agg(private.sealed_json(uid, c) order by exists (select 1 from private.sealed_lots l where l.place_id = c.id and l.done_at is null) desc, c.base_price, c.id), '[]'::jsonb)
    into out from public.city_places c
   where c.id in (select p.id from public.city_places p
     where p.country_code = p_country and private.sealed_place(uid, p)
     order by exists (select 1 from private.sealed_lots l where l.place_id = p.id and l.done_at is null) desc, p.base_price, p.id limit 30);
  return out;
end $$;

create function public.sealed_bid(p_place text, p_amount bigint, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; l private.sealed_lots; low bigint;
begin
  perform private.require_free(uid, 'trade');
  if p_amount is null or p_amount <= 0 or p_request is null then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  perform private.city_user_lock(uid);
  p := private.city_lock_place(p_place);
  if exists (select 1 from private.sealed_bids b join private.sealed_lots x on x.id = b.lot_id where x.place_id = p.id and b.bidder_id = uid and b.request_id = p_request) then
    return private.sealed_json(uid, p) || jsonb_build_object('duplicate', true);
  end if;
  perform private.supply_limit(uid, 'sealed_bid', 30);
  if private.pm_num('grace.block_big') >= 1 and private.in_grace(uid) then raise exception 'in_grace' using errcode = 'P0001'; end if;
  if not private.sealed_place(uid, p) then raise exception 'not_sealed' using errcode = 'P0001'; end if;
  select * into l from private.sealed_lots where place_id = p.id and done_at is null for update;
  if found and l.closes_at <= now() then raise exception 'closed' using errcode = 'P0001'; end if;
  if found and exists (select 1 from private.sealed_bids where lot_id = l.id and bidder_id = uid) then raise exception 'already_bid' using errcode = 'P0001'; end if;
  low := private.sealed_minimum(uid, p);
  if p_amount < low or p_amount > low * private.city_num('sealedCapPercent')::bigint / 100 then raise exception 'outside_band' using errcode = 'P0001', detail = low::text; end if;
  if not private.city_can_pay(uid, p_amount) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  if l.id is null then
    insert into private.sealed_lots (place_id, country_code, closes_at)
      values (p.id, p.country_code, now() + make_interval(hours => private.city_num('sealedHours')::int)) returning * into l;
  end if;
  insert into private.sealed_bids (lot_id, bidder_id, amount, request_id) values (l.id, uid, p_amount, p_request);
  perform private.settle(uid, -p_amount, private.wallet_currency(uid), 'property_hold', 'sealed:' || l.id, 'Money held for ' || p.address,
    jsonb_build_object('amount', p_amount, 'place', p.id));
  return private.sealed_json(uid, p) || jsonb_build_object('duplicate', false);
end $$;

revoke all on function public.sealed_read(text), public.sealed_bid(text, bigint, uuid) from public, anon;
grant execute on function public.sealed_read(text), public.sealed_bid(text, bigint, uuid) to authenticated;
revoke all on function private.sale_force_place(uuid, text, bigint, text, numeric, uuid), private.sale_forced_home_end(), private.sale_forced_place_done(public.player_market_listings), private.sale_forced_place_end(),
  private.sealed_place(uuid, public.city_places), private.sealed_minimum(uuid, public.city_places), private.sealed_close(uuid), private.sealed_tick(),
  private.sealed_json(uuid, public.city_places) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.city_buy(uuid, text, bigint)'::regprocedure);
  a := 'if p_at_most is not null and price + levy > p_at_most';
  if position(a in def) = 0 then raise exception 'city_buy changed'; end if;
  execute replace(def, a, 'if seller is null and private.sealed_place(uid, p) then raise exception ''sealed_bids'' using errcode = ''P0001''; end if;
  ' || a);
end $$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-sealed', '*/5 * * * *', 'select private.sealed_tick()');
  end if;
exception when others then
  raise notice 'pg_cron could not be scheduled: %', sqlerrm;
end $$;
