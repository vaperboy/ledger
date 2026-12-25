create table private.listing_worths (
  listing_id uuid primary key references public.player_market_listings (id) on delete cascade,
  value numeric(18, 2) not null check (value > 0)
);
alter table private.listing_worths enable row level security;

create function private.listing_worth_note() returns trigger language plpgsql security definer set search_path = '' as $$
declare v numeric;
begin
  if new.kind not in ('plot', 'buildingForSale', 'buildingForRent') then return new; end if;
  begin
    v := private.pm_holdings_reference(new.seller_id, new.kind, new.asset_keys);
  exception when others then
    return new;
  end;
  insert into private.listing_worths (listing_id, value) values (new.id, v) on conflict (listing_id) do nothing;
  return new;
end $$;
create trigger listing_worth_note after insert on public.player_market_listings for each row execute function private.listing_worth_note();

create table private.company_deals (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  trade text not null,
  country_code text not null,
  buyer uuid references public.profiles (id) on delete set null,
  seller uuid references public.profiles (id) on delete set null,
  mille int not null check (mille > 0)
);
create index company_deals_trade on private.company_deals (trade, at desc);
create index company_deals_buyer on private.company_deals (buyer);
create index company_deals_seller on private.company_deals (seller);
alter table private.company_deals enable row level security;

create function private.company_deal_note() returns trigger language plpgsql security definer set search_path = '' as $$
declare l public.company_listings;
begin
  if new.status <> 'accepted' or old.status = 'accepted' then return new; end if;
  select * into l from public.company_listings where id = new.listing_id;
  if not found or l.value <= 0 then return new; end if;
  insert into private.company_deals (trade, country_code, buyer, seller, mille)
    values (l.trade, l.country, new.buyer_id, l.owner_id, greatest(1, least(100000, round(new.price * 1000 / l.value)))::int);
  return new;
end $$;
create trigger company_deal_note after update of status on public.company_offers for each row execute function private.company_deal_note();

create function public.auction_market(p_def text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); sc numeric := private.currency_scale(private.wallet_currency(uid)); got jsonb;
begin
  select private.market_stats(array_agg(round(a.sold_for / private.currency_scale(a.currency) * sc, 2)), array_agg(a.winner_id), array_agg(a.seller_id), array_agg(a.ends_at), private.pm_num('average.days')::int)
    into got from public.auctions a where a.def_id = p_def and a.status = 'sold' and a.seller_id is not null;
  return got || jsonb_build_object('scope', 'all');
end $$;

create function public.company_price(p_trade text, p_country text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); got jsonb; scope text := 'country'; days int := private.pm_num('average.days')::int;
  low numeric := private.pm_num('company.band_low') * 1000; high numeric := private.pm_num('company.band_high') * 1000; asking numeric; sellers int; bidders int;
begin
  select private.market_stats(array_agg(d.mille::numeric), array_agg(d.buyer), array_agg(d.seller), array_agg(d.at), days, low, high) into got
    from private.company_deals d where d.trade = p_trade and d.country_code = coalesce(p_country, '') and d.seller is not null;
  if got ->> 'price' is null then
    scope := 'all';
    select private.market_stats(array_agg(d.mille::numeric), array_agg(d.buyer), array_agg(d.seller), array_agg(d.at), days, low, high) into got
      from private.company_deals d where d.trade = p_trade and d.seller is not null;
  end if;
  if got ->> 'price' is null then scope := 'none'; end if;
  select count(*)::int, percentile_cont(0.5) within group (order by x.m) into sellers, asking from (
    select distinct on (private.market_party(l.owner_id)) least(high, greatest(low, l.ask * 1000 / l.value)) as m
      from public.company_listings l
     where l.trade = p_trade and l.status = 'open' and l.expires_at > now() and l.value > 0 and not private.is_computer(l.owner_id)
     order by private.market_party(l.owner_id), l.opened_at desc) x;
  select count(distinct private.market_party(o.buyer_id))::int into bidders
    from public.company_offers o join public.company_listings l on l.id = o.listing_id
   where l.trade = p_trade and private.market_fair(l.owner_id, o.buyer_id) and o.created_at > now() - make_interval(days => private.pm_num('demand.days')::int);
  return got || jsonb_build_object('mille', private.demand_mille(bidders, sellers), 'scope', scope, 'asking', round(asking));
end $$;

create function private.property_stats(p_kind text, p_country text) returns jsonb language sql stable security definer set search_path = '' as $$
  select private.market_stats(array_agg(t.unit_price * 1000 / w.value), array_agg(t.buyer_id), array_agg(t.seller_id), array_agg(t.created_at), private.pm_num('average.days')::int,
      private.pm_num('average.floor') * 1000, private.pm_num('average.ceiling') * 1000)
    from public.player_market_trades t join private.listing_worths w on w.listing_id = t.listing_id
   where t.kind = p_kind and t.country_code = p_country and t.seller_id is not null;
$$;

create function private.property_price(p_kind text, p_country text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare got jsonb := private.property_stats(p_kind, p_country); asking numeric; sellers int; bidders int;
begin
  select count(*)::int, percentile_cont(0.5) within group (order by x.m) into sellers, asking from (
    select distinct on (private.market_party(l.seller_id)) least(private.pm_num('average.ceiling') * 1000, greatest(private.pm_num('average.floor') * 1000, l.unit_price * 1000 / w.value)) as m
      from public.player_market_listings l join private.listing_worths w on w.listing_id = l.id
     where l.kind = p_kind and l.country_code = p_country and l.status = 'live' and l.expires_at > now() and not private.is_computer(l.seller_id)
     order by private.market_party(l.seller_id), l.created_at desc) x;
  select count(distinct private.market_party(t.buyer_id))::int into bidders from public.player_market_trades t
   where t.kind = p_kind and t.country_code = p_country and t.created_at > now() - make_interval(days => private.pm_num('demand.days')::int)
     and private.market_fair(t.seller_id, t.buyer_id);
  return got || jsonb_build_object('mille', private.demand_mille(bidders, sellers), 'scope', case when got ->> 'price' is null then 'none' else 'country' end, 'asking', round(asking));
end $$;

create function public.property_market(p_kind text, p_country text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_kind is null or p_kind not in ('plot', 'buildingForSale', 'buildingForRent') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  return private.property_price(p_kind, p_country);
end $$;

create function private.scaled(j jsonb, p_value numeric) returns jsonb language sql immutable set search_path = '' as $$
  select j || (select jsonb_object_agg(k, round(p_value * (j ->> k)::numeric / 1000, 2)) from unnest(array['price', 'low', 'high', 'bandLow', 'bandHigh', 'asking']) k);
$$;

create function public.listing_market(p_listing uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_listings; h public.home_listings; v numeric; got jsonb;
begin
  select * into l from public.player_market_listings where id = p_listing and kind in ('plot', 'buildingForSale', 'buildingForRent');
  if found then
    select value into v from private.listing_worths where listing_id = l.id;
    if v is null then return null; end if;
    got := private.property_price(l.kind, l.country_code);
    return private.scaled(got, v) || jsonb_build_object('value', round(v * (got ->> 'mille')::numeric / 1000, 2), 'country', l.country_code);
  end if;
  select * into h from public.home_listings where id = p_listing;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select private.market_stats(array_agg(x.price), array_agg(x.buyer_id), array_agg(x.seller_id), array_agg(x.sold_at), private.pm_num('average.days')::int) into got
    from public.home_listings x where x.design = h.design and x.country_code = h.country_code and x.status = 'sold';
  return got || jsonb_build_object('value', private.home_value(h.seller_id, h.building_id, h.design, h.country_code),
    'scope', case when got ->> 'price' is null then 'none' else 'country' end, 'country', h.country_code);
exception when others then
  if sqlerrm = 'not_found' then raise; end if;
  return got;
end $$;

revoke all on function public.auction_market(text), public.company_price(text, text), public.property_market(text, text), public.listing_market(uuid) from public, anon;
grant execute on function public.auction_market(text), public.company_price(text, text), public.property_market(text, text), public.listing_market(uuid) to authenticated;

do $$
declare f text;
begin
  foreach f in array array['listing_worth_note()', 'company_deal_note()', 'property_stats(text, text)', 'property_price(text, text)', 'scaled(jsonb, numeric)'] loop
    execute format('revoke all on function private.%s from public, anon, authenticated', f);
  end loop;
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('place_market', 60, 3000, false, false), ('company_price', 60, 3000, false, false), ('property_market', 60, 3000, false, false),
  ('listing_market', 60, 3000, false, false), ('auction_market', 60, 3000, false, false)
on conflict (rpc) do nothing;
