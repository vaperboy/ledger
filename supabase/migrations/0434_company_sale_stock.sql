create function private.company_check_stock(p_package jsonb) returns void language plpgsql immutable security definer set search_path = '' as $$
begin
  if exists (select 1 from jsonb_array_elements(p_package -> 'records') x
              where x ->> 'k' = 'stockLot' and coalesce((x ->> 'own')::boolean, false)
                and (coalesce(x ->> 'good', '') <> coalesce(x -> 'd' ->> 'sg', '')
                  or coalesce((x ->> 'qty')::numeric, 0) < 0
                  or coalesce((x -> 'd' ->> 'sq')::numeric, 0) >= coalesce((x ->> 'qty')::numeric, 0) + 1
                  or (coalesce((x ->> 'qty')::numeric, 0) > 0 and coalesce(x ->> 'good', '') = ''))) then
    raise exception 'company_invalid' using errcode = 'P0001';
  end if;
end $$;

create function private.company_take_stock(p_seller uuid, p_package jsonb) returns void language plpgsql security definer set search_path = '' as $$
declare e record; g record; h public.player_holdings; take bigint;
begin
  create temp table if not exists company_stock_left (good text primary key, qty bigint not null) on commit drop;
  delete from pg_temp.company_stock_left where true;
  insert into pg_temp.company_stock_left
    select x ->> 'good', floor(sum((x ->> 'qty')::numeric))::bigint from jsonb_array_elements(p_package -> 'records') x
     where x ->> 'k' = 'stockLot' and coalesce((x ->> 'own')::boolean, false) and coalesce((x ->> 'qty')::numeric, 0) > 0 group by 1;
  for e in select (x ->> 'id')::numeric::bigint as id, x ->> 'good' as good, floor(coalesce((x ->> 'qty')::numeric, 0))::bigint as qty
             from jsonb_array_elements(p_package -> 'records') x
            where x ->> 'k' = 'stockLot' and coalesce((x ->> 'own')::boolean, false) order by 1 loop
    select * into h from public.player_holdings where owner_id = p_seller and kind = 'stockLot' and item_id = e.id and good = e.good for update;
    if found then
      take := least(e.qty, h.quantity);
      if take >= h.quantity then
        delete from public.player_holdings where owner_id = p_seller and kind = 'stockLot' and item_id = e.id;
      elsif take > 0 then
        update public.player_holdings set value = round(value * (quantity - take) / quantity, 2), quantity = quantity - take
         where owner_id = p_seller and kind = 'stockLot' and item_id = e.id;
      end if;
      update pg_temp.company_stock_left set qty = qty - take where good = e.good;
    end if;
  end loop;
  for g in select good, qty from pg_temp.company_stock_left where qty > 0 order by good loop
    perform private.holding_take_stock(p_seller, g.good, g.qty);
  end loop;
  insert into public.holding_retired (owner_id, kind, item_id)
    select p_seller, 'stockLot', (x ->> 'id')::numeric::bigint from jsonb_array_elements(p_package -> 'records') x
     where x ->> 'k' = 'stockLot' and coalesce((x ->> 'own')::boolean, false)
       and not exists (select 1 from public.player_holdings p where p.owner_id = p_seller and p.kind = 'stockLot' and p.item_id = (x ->> 'id')::numeric::bigint)
    on conflict do nothing;
end $$;
revoke all on function private.company_check_stock(jsonb), private.company_take_stock(uuid, jsonb) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.company_check_package(uuid, jsonb, public.company_profit_records)'::regprocedure);
  a := 'perform private.company_check_values(p_package);';
  if position(a in def) = 0 then raise exception 'company_check_package changed: stock'; end if;
  execute replace(def, a, a || '
  perform private.company_check_stock(p_package);');

  def := pg_get_functiondef('private.company_complete(uuid)'::regprocedure);
  a := 'delete from public.company_profit_records where owner_id = uid and company_id = l.company_id;';
  if position(a in def) = 0 then raise exception 'company_complete changed'; end if;
  execute replace(def, a, 'perform private.company_take_stock(uid, l.package);
    ' || a);
end $$;
