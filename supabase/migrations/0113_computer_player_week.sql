create function private.cp_listing_reference(l public.player_market_listings) returns numeric language plpgsql stable security definer set search_path = '' as $$
begin
  if l.kind = 'goods' then return private.pm_reference_server(l.country_code, 'good:' || l.good);
  elsif l.kind = 'equipmentOrVehicle' then return private.pm_reference_server(l.country_code, 'model:' || l.good, l.age_years) * jsonb_array_length(l.assets);
  else return private.pm_reference(l.country_code, private.pm_subject(l.kind, l.good), l.base_price);
  end if;
end $$;

create function private.cp_stock(p_cp uuid, g text) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce(sum(h.quantity), 0) from public.player_holdings h where h.owner_id = p_cp and h.kind = 'stockLot' and h.good = g;
$$;

create function private.cp_set_stock(p_cp uuid, g text, qty bigint) returns void language plpgsql security definer set search_path = '' as $$
declare cc text := (select country_code from private.computer_players where user_id = p_cp);
begin
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value)
    values (p_cp, 'stockLot', private.cp_good_id(g), g, greatest(0, least(qty, 1000000000)), round(greatest(0, qty) * private.pm_reference_server(cc, 'good:' || g) * 0.8, 2))
    on conflict (owner_id, kind, item_id) do update set quantity = excluded.quantity, value = excluded.value;
end $$;

create function private.cp_listed_goods(p_cp uuid, g text) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce(sum(l.quantity), 0) from public.player_market_listings l where l.seller_id = p_cp and l.status = 'live' and l.kind = 'goods' and l.good = g;
$$;

create function private.cp_try_list(p_kind text, cc text, g text, assets jsonb, qty int, price numeric, term int, bundle jsonb, base numeric) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  perform public.player_market_create(p_kind, cc, g, assets, qty, price, term, bundle, base, gen_random_uuid());
  return true;
exception when others then
  if sqlerrm in ('too_many_listings', 'outside_band', 'not_held', 'already_listed') then
    raise warning 'computer player listing skipped: %', sqlerrm;
    return false;
  end if;
  raise;
end $$;

create function private.cp_claim_and_sync_sales(c private.computer_players, t0 timestamptz) returns numeric language plpgsql security definer set search_path = '' as $$
declare gained numeric := 0; r record; l public.player_market_listings; k text;
begin
  with s as (update public.settlements set claimed_at = now() where recipient_id = c.user_id and claimed_at is null returning amount)
  select coalesce(sum(amount), 0) into gained from s;
  for r in select t.subject, sum(t.quantity) as qty from public.player_market_trades t
            where t.seller_id = c.user_id and t.kind = 'goods' and t.created_at > coalesce(c.last_run_at, '-infinity') and t.created_at <= t0 group by t.subject loop
    perform private.cp_set_stock(c.user_id, substr(r.subject, 6), private.cp_stock(c.user_id, substr(r.subject, 6)) - r.qty);
  end loop;
  for l in select * from public.player_market_listings where seller_id = c.user_id and status = 'sold' and kind in ('equipmentOrVehicle', 'buildingForSale') loop
    foreach k in array l.asset_keys loop
      delete from private.computer_player_assets where user_id = c.user_id and kind = split_part(k, ':', 1) and item_id = split_part(k, ':', 2)::bigint;
    end loop;
  end loop;
  return gained;
end $$;

create function private.cp_maintain_listings(c private.computer_players) returns void language plpgsql security definer set search_path = '' as $$
declare l public.player_market_listings; ref numeric; expected numeric; asset_value numeric;
begin
  for l in select * from public.player_market_listings where seller_id = c.user_id and status = 'live' order by id loop
    ref := private.cp_listing_reference(l);
    if not private.pm_in_band(l.unit_price, ref) then
      perform public.player_market_withdraw(l.id);
      continue;
    end if;
    if now() - l.created_at >= interval '14 days' then
      if l.kind = 'goods' then expected := private.cp_fair(ref, c.boldness);
      elsif l.kind = 'equipmentOrVehicle' then
        select a.value into asset_value from private.computer_player_assets a
         where a.user_id = c.user_id and a.kind || ':' || a.item_id = l.asset_keys[1];
        expected := case when asset_value is null then null else private.cp_nudged(asset_value, ref, c.boldness) end;
      elsif l.kind = 'buildingForRent' then expected := private.cp_nudged(l.base_price, ref, c.boldness);
      else expected := null;
      end if;
      if expected is not null and l.unit_price > expected * 1.06 then
        perform public.player_market_withdraw(l.id);
        continue;
      end if;
    end if;
    if l.expires_at - now() <= interval '7 days' then perform public.player_market_renew(l.id); end if;
  end loop;
end $$;

create function private.cp_reserved_for_production(c private.computer_players, g text) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce(sum(i.quantity * ((d.weekly_demand * private.cp_cover_weeks(c.boldness) + r.output_quantity - 1) / r.output_quantity)), 0)
    from private.computer_player_recipe_inputs i
    join private.computer_player_recipes r on r.output = i.output
    join private.computer_player_demand d on d.good = r.output and d.country_code = c.country_code
   where i.input = g and c.slot = 0;
$$;

create function private.cp_buy_below_reference(c private.computer_players, g text, want bigint, spend_cap numeric) returns numeric language plpgsql security definer set search_path = '' as $$
declare ref numeric := private.pm_reference_server(c.country_code, 'good:' || g); ceiling numeric := ref * private.cp_restock_ceiling(c.boldness);
        l record; take bigint; left_to_buy bigint := want; spent numeric := 0; res jsonb;
begin
  for l in select id, unit_price, quantity from public.player_market_listings
            where status = 'live' and kind = 'goods' and good = g and country_code = c.country_code and seller_id <> c.user_id and expires_at > now() and unit_price <= ceiling
            order by unit_price, id loop
    exit when left_to_buy <= 0;
    take := least(left_to_buy, l.quantity, floor((spend_cap - spent) / l.unit_price)::bigint);
    continue when take <= 0;
    begin
      res := public.player_market_buy(l.id, gen_random_uuid(), take::int);
    exception when others then
      raise warning 'computer player buy skipped: %', sqlerrm;
      continue;
    end;
    spent := spent + (res ->> 'total')::numeric;
    left_to_buy := left_to_buy - (res ->> 'quantity')::int;
    perform private.cp_set_stock(c.user_id, g, private.cp_stock(c.user_id, g) + (res ->> 'quantity')::int);
  end loop;
  return spent;
end $$;

create function private.cp_restock(c private.computer_players, cash_in numeric) returns numeric language plpgsql security definer set search_path = '' as $$
declare cash numeric := cash_in; reserve numeric := cash_in * private.cp_reserve_share(c.boldness); d record; r private.computer_player_recipes; need bigint; batches bigint; pass int;
        feasible bigint; inp record; overhead numeric; ci numeric; spent numeric; missing bigint;
begin
  select cost_index into ci from private.computer_player_countries where country_code = c.country_code;
  for pass in 1..3 loop
    for d in select dm.good, dm.weekly_demand from private.computer_player_demand dm
              left join private.computer_player_recipe_inputs ri on ri.output = dm.good
             where dm.country_code = c.country_code group by dm.good, dm.weekly_demand order by count(ri.input), dm.good loop
      need := d.weekly_demand * private.cp_cover_weeks(c.boldness) - private.cp_stock(c.user_id, d.good);
      continue when need <= 0;
      select * into r from private.computer_player_recipes where output = d.good;
      if c.slot = 0 and found then
        batches := (need + r.output_quantity - 1) / r.output_quantity;
        overhead := round(r.overhead_base * ci, 2);
        if overhead > 0 then batches := least(batches, floor(greatest(0, cash - reserve) / overhead)::bigint); end if;
        feasible := batches;
        for inp in select input, quantity from private.computer_player_recipe_inputs where output = d.good loop
          feasible := least(feasible, floor(greatest(0, private.cp_stock(c.user_id, inp.input) - private.cp_listed_goods(c.user_id, inp.input)) / inp.quantity::numeric)::bigint);
        end loop;
        if feasible > 0 then
          for inp in select input, quantity from private.computer_player_recipe_inputs where output = d.good loop
            perform private.cp_set_stock(c.user_id, inp.input, private.cp_stock(c.user_id, inp.input) - inp.quantity * feasible);
          end loop;
          perform private.cp_set_stock(c.user_id, d.good, private.cp_stock(c.user_id, d.good) + r.output_quantity * feasible);
          cash := cash - overhead * feasible;
          need := need - r.output_quantity * feasible;
        end if;
        if need > 0 and exists (select 1 from private.computer_player_recipe_inputs where output = d.good) then
          for inp in select input, quantity from private.computer_player_recipe_inputs where output = d.good loop
            missing := inp.quantity * ((need + r.output_quantity - 1) / r.output_quantity) - greatest(0, private.cp_stock(c.user_id, inp.input) - private.cp_listed_goods(c.user_id, inp.input));
            if missing > 0 then
              spent := private.cp_buy_below_reference(c, inp.input, missing, greatest(0, cash - reserve));
              cash := cash - spent;
            end if;
          end loop;
        end if;
      else
        spent := private.cp_buy_below_reference(c, d.good, need, greatest(0, cash - reserve));
        cash := cash - spent;
      end if;
    end loop;
  end loop;
  return cash;
end $$;

create function private.cp_run(p_cp uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare c private.computer_players; t0 timestamptz := clock_timestamp(); bal numeric; listed int := 0; d record; target bigint; stock bigint; free bigint; rival numeric; ref numeric;
        a private.computer_player_assets; wk text; jit numeric; made boolean; lease public.player_market_leases; rent numeric; ci numeric; emergency int := 0;
begin
  select * into c from private.computer_players where user_id = p_cp for update;
  if not found then raise exception 'unknown_computer_player'; end if;
  perform set_config('request.jwt.claim.sub', c.user_id::text, true);
  perform set_config('request.jwt.claim.role', 'authenticated', true);
  wk := to_char(date_trunc('week', now()), 'IYYY-IW');
  perform private.pm_expire_stale();
  bal := c.cash + private.cp_claim_and_sync_sales(c, t0);
  update private.computer_players set cash = bal, last_run_at = t0 where user_id = c.user_id returning * into c;
  update public.player_accounts set updated_at = clock_timestamp() where owner_id = c.user_id;

  for lease in select * from public.player_market_leases where landlord_id = c.user_id and status = 'active' and now() >= started_at + make_interval(months => periods_settled) order by id loop
    begin
      perform public.player_market_record_missed_rent(lease.id, lease.periods_settled + 1);
    exception when others then
      if sqlerrm <> 'tenant_active' then raise; end if;
    end;
  end loop;
  for lease in select * from public.player_market_leases where landlord_id = c.user_id and status = 'active' and missed_payments >= private.pm_num('lease.evict_after_missed') order by id loop
    perform public.player_market_evict(lease.id);
  end loop;
  perform private.cp_maintain_listings(c);

  bal := private.cp_restock(c, bal);

  select cost_index into ci from private.computer_player_countries where country_code = c.country_code;
  for d in select good, weekly_demand from private.computer_player_demand where country_code = c.country_code order by good loop
    if private.cp_stock(c.user_id, d.good) - private.cp_listed_goods(c.user_id, d.good) <= 0 and not exists (
         select 1 from public.player_market_listings l where l.status = 'live' and l.kind = 'goods' and l.good = d.good and l.country_code = c.country_code and l.expires_at > now()) then
      ref := private.pm_reference_server(c.country_code, 'good:' || d.good);
      perform private.cp_set_stock(c.user_id, d.good, private.cp_stock(c.user_id, d.good) + d.weekly_demand);
      bal := greatest(0, bal - d.weekly_demand * round(ref * 0.8, 2));
      emergency := emergency + 1;
    end if;
  end loop;
  update private.computer_players set cash = bal where user_id = c.user_id;
  perform private.cp_sync_holdings(c.user_id);

  for d in select good, weekly_demand from private.computer_player_demand where country_code = c.country_code order by good loop
    target := d.weekly_demand * private.cp_cover_weeks(c.boldness);
    ref := private.pm_reference_server(c.country_code, 'good:' || d.good);
    jit := private.cp_jitter(c.cp_key || ':' || wk || ':' || d.good);
    stock := private.cp_stock(c.user_id, d.good);
    free := greatest(0, stock - private.cp_listed_goods(c.user_id, d.good) - private.cp_reserved_for_production(c, d.good));
    if free = 0 and not exists (
         select 1 from public.player_market_listings l where l.status = 'live' and l.kind = 'goods' and l.good = d.good and l.country_code = c.country_code and l.expires_at > now()) then
      free := greatest(0, stock - private.cp_listed_goods(c.user_id, d.good));
    end if;
    if private.cp_listed_goods(c.user_id, d.good) = 0 and free > 0 then
      if private.cp_try_list('goods', c.country_code, d.good, '[]'::jsonb, least(free, target)::int, private.cp_fair(ref, c.boldness, jit), null, null, null) then listed := listed + 1; end if;
    end if;
  end loop;

  for a in select * from private.computer_player_assets where user_id = c.user_id and kind = 'building' order by item_id loop
    continue when exists (select 1 from public.player_market_leases ls where ls.landlord_id = c.user_id and ls.building_key = 'building:' || a.item_id and ls.status = 'active');
    continue when exists (select 1 from public.player_market_listings l where l.seller_id = c.user_id and l.status = 'live' and l.asset_keys = array['building:' || a.item_id]);
    rent := round(a.value * 0.0055, 2);
    if private.cp_try_list('buildingForRent', c.country_code, null, jsonb_build_array(jsonb_build_object('kind', 'building', 'id', a.item_id)), 1,
         private.cp_nudged(rent, rent, c.boldness, private.cp_jitter(c.cp_key || ':' || wk || ':b' || a.item_id)), case when c.boldness < 0.5 then 12 else 6 end, null, rent) then listed := listed + 1; end if;
  end loop;

  for a in select * from private.computer_player_assets where user_id = c.user_id and kind in ('equipment', 'vehicle') order by kind, item_id loop
    continue when exists (select 1 from public.player_market_listings l where l.seller_id = c.user_id and l.status = 'live' and l.asset_keys = array[a.kind || ':' || a.item_id]);
    ref := private.pm_reference_server(c.country_code, 'model:' || a.model, a.age_years);
    if private.cp_try_list('equipmentOrVehicle', c.country_code, a.model, jsonb_build_array(jsonb_build_object('kind', a.kind, 'id', a.item_id)), 1,
         private.cp_nudged(a.value, ref, c.boldness, private.cp_jitter(c.cp_key || ':' || wk || ':e' || a.item_id)), null, jsonb_build_object('ageYears', a.age_years), null) then listed := listed + 1; end if;
  end loop;

  for d in select good, weekly_demand from private.computer_player_demand where country_code = c.country_code order by good loop
    target := d.weekly_demand * private.cp_cover_weeks(c.boldness);
    ref := private.pm_reference_server(c.country_code, 'good:' || d.good);
    jit := private.cp_jitter(c.cp_key || ':' || wk || ':s' || d.good);
    free := greatest(0, private.cp_stock(c.user_id, d.good) - private.cp_listed_goods(c.user_id, d.good) - private.cp_reserved_for_production(c, d.good));
    if free > greatest(1, target / 2) then
      select min(l.unit_price) into rival from public.player_market_listings l
       where l.status = 'live' and l.kind = 'goods' and l.good = d.good and l.country_code = c.country_code and l.expires_at > now() and l.seller_id <> c.user_id;
      if private.cp_try_list('goods', c.country_code, d.good, '[]'::jsonb, free::int, private.cp_undercut(ref, rival, c.boldness, jit), null, null, null) then listed := listed + 1; end if;
    end if;
  end loop;

  update private.computer_players set runs = runs + 1 where user_id = c.user_id;
  perform private.cp_sync_holdings(c.user_id);
  perform set_config('request.jwt.claim.sub', '', true);
  return jsonb_build_object('cp', c.cp_key, 'listed', listed, 'emergencyRestocks', emergency);
end $$;

create function private.cp_run_all(p_force boolean default false) returns int language plpgsql security definer set search_path = '' as $$
declare c record; n int := 0; was_sub text := current_setting('request.jwt.claim.sub', true); was_role text := current_setting('request.jwt.claim.role', true);
begin
  for c in select user_id from private.computer_players
            where p_force or last_run_at is null or last_run_at < now() - interval '6 days 12 hours' order by cp_key loop
    begin
      perform private.cp_run(c.user_id);
      n := n + 1;
    exception when others then
      raise warning 'computer player % failed: %', c.user_id, sqlerrm;
    end;
  end loop;
  perform set_config('request.jwt.claim.sub', coalesce(was_sub, ''), true), set_config('request.jwt.claim.role', coalesce(was_role, ''), true);
  return n;
end $$;

create function private.cp_missing_offers() returns table (country_code text, good text) language sql stable security definer set search_path = '' as $$
  select d.country_code, d.good from private.computer_player_demand d
   where exists (select 1 from private.computer_players c where c.country_code = d.country_code)
     and not exists (select 1 from public.player_market_listings l where l.status = 'live' and l.kind = 'goods' and l.good = d.good and l.country_code = d.country_code and l.expires_at > now())
   order by d.country_code, d.good;
$$;

revoke all on function private.cp_listing_reference(public.player_market_listings), private.cp_stock(uuid, text), private.cp_set_stock(uuid, text, bigint), private.cp_listed_goods(uuid, text),
  private.cp_try_list(text, text, text, jsonb, int, numeric, int, jsonb, numeric), private.cp_claim_and_sync_sales(private.computer_players, timestamptz),
  private.cp_maintain_listings(private.computer_players), private.cp_reserved_for_production(private.computer_players, text), private.cp_buy_below_reference(private.computer_players, text, bigint, numeric),
  private.cp_restock(private.computer_players, numeric), private.cp_run(uuid), private.cp_run_all(boolean), private.cp_missing_offers() from public, anon, authenticated;
