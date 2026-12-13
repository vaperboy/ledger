create function pg_temp.provision(p_kind text, p_good text, p_assets jsonb, p_qty int, p_price numeric, p_bundle jsonb, p_base numeric) returns void language plpgsql as $$
declare uid uuid := auth.uid(); e jsonb; v numeric := coalesce(p_base, p_price); keys jsonb; first_key boolean := true; val numeric;
begin
  if p_kind = 'goods' then
    if p_good is not null and p_qty > 0 then
      insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value)
        values (uid, 'stockLot', nextval('private.holding_ids'), p_good, p_qty, round(p_price * p_qty, 2));
    end if;
    return;
  end if;
  keys := case when p_kind = 'wholeBusiness' then coalesce(p_bundle -> 'buildings', '[]'::jsonb) || coalesce(p_bundle -> 'equipment', '[]'::jsonb) || coalesce(p_bundle -> 'staffContracts', '[]'::jsonb)
               when p_kind = 'equipmentOrVehicle' then coalesce(p_assets, '[]'::jsonb) else coalesce(p_assets, '[]'::jsonb) end;
  if jsonb_typeof(keys) <> 'array' then return; end if;
  val := case when p_base is null and p_kind <> 'equipmentOrVehicle' then 0 when p_kind = 'buildingForRent' then v / 0.0055 else v end;
  for e in select * from jsonb_array_elements(keys) loop
    if jsonb_typeof(e) <> 'object' or jsonb_typeof(e -> 'id') <> 'number' or (e ->> 'kind') not in ('plot', 'building', 'equipment', 'vehicle', 'employmentContract') then continue; end if;
    insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (uid, e ->> 'kind', (e ->> 'id')::bigint, 1, case when first_key then round(val, 2) else 0 end)
      on conflict (owner_id, kind, item_id) do nothing;
    first_key := false;
  end loop;
end $$;

create function pg_temp.pmc(p_kind text, p_country text, p_good text, p_assets jsonb, p_quantity int, p_unit_price numeric, p_lease_term_months int default null,
  p_bundle jsonb default null, p_base_price numeric default null, p_request_id uuid default null) returns jsonb language plpgsql as $$
begin
  perform pg_temp.provision(p_kind, p_good, p_assets, coalesce(p_quantity, 1), p_unit_price, p_bundle, p_base_price);
  return public.player_market_create(p_kind, p_country, p_good, p_assets, p_quantity, p_unit_price, p_lease_term_months, p_bundle, p_base_price, p_request_id);
end $$;

create function pg_temp.fund(p_user uuid, p_amount numeric default 1000000000) returns void language plpgsql as $$
declare have numeric := private.money_balance(p_user);
begin
  if have < p_amount then perform private.money_post(private.money_wallet(p_user), p_amount - have, 'test_fund', gen_random_uuid()::text); end if;
end $$;

create function pg_temp.pmb(p_listing uuid, p_request_id uuid, p_quantity int default null, p_logistics boolean default false) returns jsonb language plpgsql as $$
begin
  if auth.uid() is not null then perform pg_temp.fund(auth.uid()); end if;
  return public.player_market_buy(p_listing, p_request_id, p_quantity, p_logistics);
end $$;

create function pg_temp.psl(p_listing uuid, p_request_id uuid) returns jsonb language plpgsql as $$
begin
  if auth.uid() is not null then perform pg_temp.fund(auth.uid()); end if;
  return public.player_market_start_lease(p_listing, p_request_id);
end $$;

create function pg_temp.set_wallet(u uuid, amount numeric) returns void language plpgsql as $$
declare have numeric := private.money_balance(u);
begin
  perform private.money_wallet(u);
  if amount > have then perform private.money_post(private.money_wallet(u), amount - have, 'start_grant', gen_random_uuid()::text);
  elsif amount < have then perform private.money_post(private.money_wallet(u), amount - have, 'test_set', gen_random_uuid()::text); end if;
end $$;
