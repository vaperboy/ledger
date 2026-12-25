create function private.city_item_held(uid uuid, p_kind text, p_item bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.player_holdings where owner_id = uid and kind = p_kind and item_id = p_item);
$$;
revoke all on function private.city_item_held(uuid, text, bigint) from public, anon, authenticated;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.city_link(text, text, bigint)'::regprocedure);
  a := 'if private.city_listed(uid, h.asset_kind, h.item_id)';
  if position(a in def) = 0 then raise exception 'city_link changed'; end if;
  execute replace(def, a, 'if p_kind = ''building'' and p.floors = 0 and h.built_kind is null and not private.city_item_held(uid, p_kind, p_item_id) then
    raise exception ''not_held'' using errcode = ''P0001'';
  end if;
  ' || a);
end $$;

create or replace function private.warehouse_holds(uid uuid, p_place text) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.city_holds h join public.city_places p on p.id = h.place_id
    where h.owner_id = uid and h.place_id = p_place and p.area = 3
      and (p.kind = 'warehouse' or 'warehouse' = any (p.uses)
        or (h.asset_kind = 'building' and p.kind = 'emptyPlot' and (h.built_kind is not null or private.city_item_held(uid, h.asset_kind, h.item_id)))));
$$;
