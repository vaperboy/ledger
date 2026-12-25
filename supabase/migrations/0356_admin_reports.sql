create function private.report_hideable(p_note text, p_target uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.home_notes n where n.author_id = p_target and left('Home guest book: ' || n.body, 500) = p_note);
$$;

create function public.admin_reports() returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_admin();
  return jsonb_build_object('reports', coalesce((
    select jsonb_agg(jsonb_build_object('id', x.id, 'reason', x.reason, 'note', x.note, 'name', private.display_name(x.target_id), 'players', x.players,
        'at', extract(epoch from x.first_at), 'hideable', private.report_hideable(x.note, x.target_id)) order by x.first_at desc)
      from (select (array_agg(r.id order by r.created_at))[1] as id, r.target_id, r.reason, r.note, count(distinct r.reporter_id)::int as players, min(r.created_at) as first_at
              from public.reports r where r.status = 'open' and r.target_id is not null
             group by r.target_id, r.reason, r.note order by min(r.created_at) desc limit 50) x), '[]'::jsonb));
end $$;

create function public.admin_report_act(p_id uuid, p_act text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare me uuid := private.require_admin(); r public.reports; done public.report_status := 'reviewed';
begin
  if p_act is null or p_act not in ('dismiss', 'hide', 'warn', 'suspend') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into r from public.reports where id = p_id and status = 'open' and target_id is not null for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_act = 'dismiss' then
    done := 'dismissed';
  elsif p_act = 'hide' then
    if not private.report_hideable(r.note, r.target_id) then raise exception 'nothing_to_hide' using errcode = 'P0001'; end if;
    delete from public.home_notes n where n.author_id = r.target_id and left('Home guest book: ' || n.body, 500) = r.note;
  elsif p_act = 'warn' then
    perform private.city_note(r.target_id, 0, 'city_news', 'A warning', 'Players reported something you wrote or did. Keep it fair and friendly, or your account is suspended.',
      (select country_code from public.profiles where id = r.target_id), jsonb_build_object('tone', 'warn'));
  else
    perform public.record_conviction(r.target_id, 'other'::public.conviction_kind, 'Suspended for 7 days after player reports', 0, null, 7, 7, 7, 7, r.id);
  end if;
  update public.reports set status = done where target_id = r.target_id and reason = r.reason and note = r.note and status = 'open';
  update public.reports set status = done where id = r.id;
  perform private.audit(me, 'report_' || p_act, private.display_name(r.target_id), null, jsonb_build_object('reason', r.reason, 'text', left(r.note, 120)), '');
  return jsonb_build_object('id', r.id);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('admin_reports', 60, 3000, false, false), ('admin_report_act', 30, 1000, true, true)
on conflict (rpc) do nothing;

revoke all on function private.report_hideable(text, uuid) from public, anon, authenticated;
revoke execute on function public.admin_reports(), public.admin_report_act(uuid, text) from public, anon, authenticated;
grant execute on function public.admin_reports(), public.admin_report_act(uuid, text) to authenticated;
