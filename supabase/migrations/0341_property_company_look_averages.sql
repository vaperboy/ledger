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

create function private.company_average(p_trade text) returns jsonb language sql stable security definer set search_path = '' as $$
  with each_pair as (
    select percentile_cont(0.5) within group (order by d.mille) as m
      from private.company_deals d
     where d.trade = p_trade and d.at > now() - make_interval(days => private.pm_num('average.days')::int)
       and d.seller is not null and private.market_fair(d.seller, d.buyer)
     group by private.market_party(d.buyer), private.market_party(d.seller)
  ), sold as (
    select count(*)::int as n, percentile_cont(0.5) within group (order by m) as m from each_pair
  ), open as (
    select distinct on (private.market_party(l.owner_id)) l.ask * 1000 / l.value as m, l.owner_id
      from public.company_listings l
     where l.trade = p_trade and l.status = 'open' and l.expires_at > now() and l.value > 0 and not private.is_computer(l.owner_id)
     order by private.market_party(l.owner_id), l.opened_at desc
  ), bidders as (
    select count(distinct private.market_party(o.buyer_id))::int as n
      from public.company_offers o join public.company_listings l on l.id = o.listing_id
     where l.trade = p_trade and not private.is_computer(o.buyer_id) and private.market_fair(l.owner_id, o.buyer_id)
       and o.created_at > now() - make_interval(days => private.pm_num('demand.days')::int)
  ), wanted as (
    select private.demand_mille((select n from bidders), (select count(*)::int from open)) as m
  )
  select jsonb_build_object(
    'price', case when sold.n >= private.pm_num('reference.min_pairs') then
               round(least(private.pm_num('company.band_high') * 1000, greatest(private.pm_num('company.band_low') * 1000, sold.m * wanted.m / 1000))) end,
    'estimate', wanted.m,
    'asking', (select round(least(private.pm_num('company.band_high') * 1000, greatest(private.pm_num('company.band_low') * 1000, percentile_cont(0.5) within group (order by open.m)))) from open),
    'deals', sold.n)
  from sold, wanted;
$$;

create function private.property_average(p_kind text, p_country text) returns jsonb language sql stable security definer set search_path = '' as $$
  with each_pair as (
    select percentile_cont(0.5) within group (order by t.unit_price * 1000 / w.value) as m
      from public.player_market_trades t join private.listing_worths w on w.listing_id = t.listing_id
     where t.kind = p_kind and t.country_code = p_country and t.created_at > now() - make_interval(days => private.pm_num('average.days')::int)
       and t.seller_id is not null and private.market_fair(t.seller_id, t.buyer_id)
     group by private.market_party(t.buyer_id), private.market_party(t.seller_id)
  ), sold as (
    select count(*)::int as n, percentile_cont(0.5) within group (order by m) as m from each_pair
  ), open as (
    select distinct on (private.market_party(l.seller_id)) l.unit_price * 1000 / w.value as m
      from public.player_market_listings l join private.listing_worths w on w.listing_id = l.id
     where l.kind = p_kind and l.country_code = p_country and l.status = 'live' and l.expires_at > now() and not private.is_computer(l.seller_id)
     order by private.market_party(l.seller_id), l.created_at desc
  ), bidders as (
    select count(distinct private.market_party(t.buyer_id))::int as n from public.player_market_trades t
     where t.kind = p_kind and t.country_code = p_country and t.created_at > now() - make_interval(days => private.pm_num('demand.days')::int)
       and private.market_fair(t.seller_id, t.buyer_id)
  ), wanted as (
    select private.demand_mille((select n from bidders), (select count(*)::int from open)) as m
  )
  select jsonb_build_object(
    'price', case when sold.n >= private.pm_num('reference.min_pairs') then
               round(least(private.pm_num('average.ceiling') * 1000, greatest(private.pm_num('average.floor') * 1000, sold.m * wanted.m / 1000))) end,
    'estimate', wanted.m,
    'asking', (select round(least(private.pm_num('average.ceiling') * 1000, greatest(private.pm_num('average.floor') * 1000, percentile_cont(0.5) within group (order by open.m)))) from open),
    'deals', sold.n)
  from sold, wanted;
$$;

create function public.market_average(p_kind text, p_subject text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_subject is null or p_kind is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_kind = 'company' then return private.company_average(p_subject); end if;
  if p_kind not in ('plot', 'buildingForSale', 'buildingForRent') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  return private.property_average(p_kind, p_subject);
end $$;

create function public.listing_average(p_listing uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l public.player_market_listings; v numeric; a jsonb;
begin
  select * into l from public.player_market_listings where id = p_listing and kind in ('plot', 'buildingForSale', 'buildingForRent');
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  select value into v from private.listing_worths where listing_id = l.id;
  if v is null then return null; end if;
  a := private.property_average(l.kind, l.country_code);
  return jsonb_build_object('price', round(v * (a ->> 'price')::numeric / 1000, 2), 'estimate', round(v * (a ->> 'estimate')::numeric / 1000, 2),
    'asking', round(v * (a ->> 'asking')::numeric / 1000, 2), 'deals', a -> 'deals');
end $$;

create function public.look_average(p_def text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); sc numeric := private.currency_scale(private.wallet_currency(uid)); out_row jsonb;
begin
  with each_pair as (
    select percentile_cont(0.5) within group (order by a.sold_for / private.currency_scale(a.currency)) as m
      from public.auctions a
     where a.def_id = p_def and a.status = 'sold' and a.ends_at > now() - make_interval(days => private.pm_num('average.days')::int)
       and a.seller_id is not null and private.market_fair(a.seller_id, a.winner_id)
     group by private.market_party(a.winner_id), private.market_party(a.seller_id)
  ), sold as (
    select count(*)::int as n, percentile_cont(0.5) within group (order by m) as m from each_pair
  ), live as (
    select distinct on (private.market_party(a.seller_id)) a.start_price / private.currency_scale(a.currency) as m
      from public.auctions a where a.def_id = p_def and a.status = 'live' and a.seller_id is not null
     order by private.market_party(a.seller_id), a.start_price
  )
  select jsonb_build_object('price', case when sold.n > 0 then round((sold.m * sc)::numeric) end,
    'asking', round((select percentile_cont(0.5) within group (order by m) from live)::numeric * sc),
    'deals', sold.n) into out_row from sold;
  return out_row;
end $$;

revoke all on function public.market_average(text, text), public.listing_average(uuid), public.look_average(text) from public, anon;
grant execute on function public.market_average(text, text), public.listing_average(uuid), public.look_average(text) to authenticated;

do $$
declare f text;
begin
  foreach f in array array['listing_worth_note()', 'company_deal_note()', 'company_average(text)', 'property_average(text, text)'] loop
    execute format('revoke all on function private.%s from public, anon, authenticated', f);
  end loop;
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('place_averages', 60, 3000, false, false), ('market_average', 60, 3000, false, false), ('listing_average', 60, 3000, false, false), ('look_average', 60, 3000, false, false)
on conflict (rpc) do nothing;
