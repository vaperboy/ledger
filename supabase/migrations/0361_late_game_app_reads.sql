create function public.sponsor_room(p_owner uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); month timestamptz := now() - interval '30 days'; lim bigint; got bigint; given bigint;
begin
  if not exists (select 1 from public.profiles where id = p_owner and deleted_at is null) or private.is_blocked_between(uid, p_owner) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  lim := private.late_num(case when private.is_new_player(p_owner) then 'sp.newReceiveMonth' else 'sp.receiveMonth' end);
  select coalesce(sum(amount), 0) into got from public.sponsorships where recipient_id = p_owner and created_at > month;
  select coalesce(sum(amount), 0) into given from public.sponsorships where recipient_id = p_owner and sponsor_id = uid and created_at > month;
  return jsonb_build_object('limit', lim, 'received', least(got, lim), 'isNew', private.is_new_player(p_owner),
    'pairLeft', greatest(0, private.late_num('sp.pairMonth') - given), 'points', private.late_num('help.sponsor'),
    'sponsors', coalesce((select jsonb_agg(distinct private.display_name(sponsor_id)) from public.sponsorships where recipient_id = p_owner and created_at > month), '[]'::jsonb));
end $$;

create function public.my_museum_visits() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); since date := (now() at time zone 'utc')::date - 30;
begin
  return jsonb_build_object(
    'count', (select count(*) from public.museum_visits where owner_id = uid and day > since),
    'people', coalesce((select jsonb_agg(jsonb_build_object('name', private.display_name(v.visitor_id), 'day', v.day) order by v.day desc)
      from (select visitor_id, max(day) as day from public.museum_visits where owner_id = uid and day > since group by visitor_id order by max(day) desc limit 50) v), '[]'::jsonb));
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('sponsor_room', 30, 1000, false, false), ('my_museum_visits', 30, 1000, false, false)
on conflict (rpc) do nothing;

revoke execute on function public.sponsor_room(uuid), public.my_museum_visits() from public, anon, authenticated;
grant execute on function public.sponsor_room(uuid), public.my_museum_visits() to authenticated;
