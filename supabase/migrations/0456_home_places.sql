create function public.home_at_place(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); made jsonb;
begin
  select jsonb_build_object('ownerID', s.owner_id, 'name', private.display_name(s.owner_id), 'key', s.home_key, 'title', s.visit ->> 'title') into made
    from public.city_holds h
    join public.home_shows s on s.owner_id = h.owner_id and s.visit ->> 'placeID' = h.place_id
    where h.place_id = p_place and s.owner_id <> uid and private.home_may_visit(uid, s.owner_id)
    order by s.updated_at desc limit 1;
  return coalesce(made, 'null'::jsonb);
end $$;
revoke all on function public.home_at_place(text) from public, anon;
grant execute on function public.home_at_place(text) to authenticated;
