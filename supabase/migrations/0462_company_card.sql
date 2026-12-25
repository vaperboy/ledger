create function public.city_company_card(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; c public.companies_public;
begin
  select * into h from public.city_holds where place_id = p_place;
  if not found or h.company_key is null or h.owner_id = uid or private.is_computer(h.owner_id) or private.is_blocked_between(uid, h.owner_id) then return null; end if;
  select * into c from public.companies_public where owner_id = h.owner_id and company_key = h.company_key;
  if not found then return null; end if;
  return jsonb_build_object('ownerID', h.owner_id, 'company', h.company_key, 'owner', private.display_name(h.owner_id), 'name', c.name,
    'trade', private.city_trade_id(c.trade), 'city', c.city, 'address', (select p.address from public.city_places p where p.id = p_place),
    'staff', c.staff, 'openDays', floor(extract(epoch from now() - coalesce(h.company_since, h.since)) / 86400)::int)
    || coalesce((select s from private.agency_stars(h.owner_id, h.company_key) s where (s ->> 'ratings')::int > 0), '{}'::jsonb);
end $$;
revoke execute on function public.city_company_card(text) from public, anon;
grant execute on function public.city_company_card(text) to authenticated;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('city_company_card', 60, 2000, false, false)
on conflict (rpc) do nothing;
