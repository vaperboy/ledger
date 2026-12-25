create or replace function public.new_player_state() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); made timestamptz;
begin
  select p.created_at into made from public.profiles p where p.id = uid;
  return jsonb_build_object('isNew', private.is_new_player(uid),
    'realDaysLeft', greatest(0, ceil(extract(epoch from made + make_interval(days => private.late_num('new.days')::int) - now()) / 86400))::int);
end $$;

create or replace function public.city_events(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); fresh boolean := private.is_new_player(uid);
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'colour', e.colour, 'place', e.place, 'day', e.held_on, 'host', private.display_name(e.host_id),
      'mine', e.host_id = uid, 'stands', e.stands, 'fee', e.cost / e.stands,
      'youAreNew', fresh, 'yourFee', case when fresh or e.host_id = uid then 0 else greatest(0, least(e.cost / e.stands, e.cost - e.repaid)) end,
      'openToAll', e.held_on - (now() at time zone 'utc')::date <= private.late_num('ev.openDays'),
      'taken', coalesce((select jsonb_agg(jsonb_build_object('owner', s.owner_id, 'name', s.name, 'mine', s.owner_id = uid,
          'visitors', (select count(*) from public.event_visits v where v.event_id = s.event_id and v.owner_id = s.owner_id)) order by s.taken_at)
        from public.event_stands s where s.event_id = e.id), '[]'::jsonb))
      order by e.held_on, e.created_at)
    from public.hosted_events e where e.country_code = p_country and e.city_id = p_city and e.held_on >= (now() at time zone 'utc')::date - 7
      and not private.is_blocked_between(uid, e.host_id)), '[]'::jsonb);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('new_player_state', 30, 1000, false, false)
on conflict (rpc) do nothing;

revoke execute on function public.new_player_state(), public.city_events(text, text) from public, anon, authenticated;
grant execute on function public.new_player_state(), public.city_events(text, text) to authenticated;
