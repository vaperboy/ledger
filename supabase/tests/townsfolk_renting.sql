\ir fixtures/market.sql
\ir fixtures/town.sql

create function pg_temp.home(owner uuid, rent numeric, base numeric, item bigint) returns uuid language sql as $$
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (owner, 'building', item, 1, round(base / 0.0055, 2));
  insert into public.player_market_listings (seller_id, kind, country_code, currency, assets, asset_keys, base_price, quantity_listed, quantity, unit_price, lease_term_months, expires_at, design, home)
    values (owner, 'buildingForRent', 'NO', 'NOK', jsonb_build_array(jsonb_build_object('kind', 'building', 'id', item)), array['building:' || item], base, 1, 1, rent, 12,
            now() + interval '20 days', (select design from public.home_designs order by design limit 1), '{"city":"Oslo","district":"","title":"Flat"}'::jsonb) returning id;
$$;

do $$
declare ann uuid := pg_temp.mk('Ann Lets'); fair uuid; dear uuid; before numeric; l public.player_market_leases; cash numeric;
begin
  perform pg_temp.world();
  fair := pg_temp.home(ann, 5000, 5000, 11);
  dear := pg_temp.home(ann, 9000, 5000, 12);
  if private.town_rent() <> 0 then raise exception 'rented at once'; end if;
  update public.player_market_listings set created_at = now() - interval '2 days' where id in (fair, dear);
  before := private.money_balance(ann);
  if private.town_rent() <> 1 or private.town_rent() <> 0 then raise exception 'one tenant from town for each landlord'; end if;
  select * into l from public.player_market_leases where listing_id = fair;
  if l.status <> 'active' or not private.is_computer(l.tenant_id) then raise exception 'no tenant'; end if;
  if exists (select 1 from public.player_market_leases where listing_id = dear) then raise exception 'paid over the odds'; end if;
  if private.money_balance(ann) - before <> 5000 then raise exception 'rent to landlord %', private.money_balance(ann) - before; end if;
  if private.town_cash(l.tenant_id) <> 15000 then raise exception 'rent not taken from the tenant: %', private.town_cash(l.tenant_id); end if;
  update private.computer_players set cash = 0 where user_id = l.tenant_id;
  update public.player_market_leases set started_at = now() - make_interval(days => private.pm_num('lease.period_days')::int + 1) where id = l.id;
  before := private.money_balance(ann);
  perform private.pm_settle_lease(l.id);
  if private.money_balance(ann) <> before then raise exception 'rent from nothing'; end if;
  if (select arrears from public.player_market_leases where id = l.id) <> 5000 then raise exception 'arrears not kept'; end if;
end $$;
