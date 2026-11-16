-- Player groups online: group JSON says how many of the caller's companies are members, the search puts the caller's own groups first and
-- is ordered before it is cut, the member list includes the leader, applications carry their age, and applying respects blocks and a cap.
-- Safe to run again.

create or replace function private.assoc_club_json(c public.association_clubs) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', c.id, 'name', c.name, 'tradeName', c.trade_name, 'region', c.region, 'monthlyFee', c.monthly_fee, 'discountCap', c.discount_cap,
    'standards', to_jsonb(c.standards), 'members', private.assoc_members(c.id), 'rate', private.assoc_rate(private.assoc_members(c.id), c.discount_cap),
    'ownerID', c.owner_id, 'ownerName', c.owner_name, 'needsApproval', c.needs_approval, 'minLevel', c.min_level, 'commitment', c.commitment,
    'mine', (select count(*)::int from public.association_members m where m.club_id = c.id and m.owner_id = auth.uid()));
$$;

create or replace function public.search_groups(p_query text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); q text := '%' || replace(replace(lower(trim(coalesce(p_query, ''))), '%', ''), '_', '') || '%';
begin
  return coalesce((select jsonb_agg(private.assoc_club_json(t.x) order by t.mine desc, t.n desc, t.nm)
                     from (select c as x, c.name as nm, private.assoc_members(c.id) as n,
                                  (c.owner_id = uid or exists (select 1 from public.association_members m where m.club_id = c.id and m.owner_id = uid)) as mine
                             from public.association_clubs c
                            where c.owner_id is not null and (lower(c.name) like q or lower(coalesce(c.trade_name, '')) like q or lower(coalesce(c.owner_name, '')) like q)
                            order by 4 desc, 3 desc, 2 limit 50) t), '[]'::jsonb);
end $$;

-- The leader first, then the members whose privacy allows being listed; one row per player.
create or replace function public.club_members(p_club text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); leader_id uuid;
begin
  select owner_id into leader_id from public.association_clubs where id = p_club;
  return coalesce((select jsonb_agg(jsonb_build_object('id', x.pid, 'profile', private.profile_json(uid, x.pid), 'leader', x.is_leader, 'line', x.line)
                                    order by x.is_leader desc, x.display_name)
    from ((select p.id as pid, true as is_leader, p.display_name, null::text as line
            from public.profiles p where p.id = leader_id and p.deleted_at is null and not private.is_blocked_between(uid, p.id))
          union all
          (select distinct on (m.owner_id) m.owner_id, false, p.display_name,
                 case when p.privacy = 'public' or private.are_friends(uid, m.owner_id) or m.owner_id = uid
                      then m.trade_name || case when m.city <> '' then ' in ' || m.city else '' end end
            from public.association_members m join public.profiles p on p.id = m.owner_id
           where m.club_id = p_club and m.owner_id is distinct from leader_id and p.deleted_at is null and (p.privacy <> 'private' or p.id = uid)
             and not private.is_blocked_between(uid, p.id)
           order by m.owner_id)) x), '[]'::jsonb);
end $$;

create or replace function public.group_applications(p_club text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if not exists (select 1 from public.association_clubs where id = p_club and owner_id = uid) then raise exception 'not_found' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', a.id, 'profile', private.profile_json(uid, a.applicant_id), 'companyKey', a.company_key,
                      'companyName', a.company_name, 'tradeName', a.trade_name, 'note', a.note, 'sentAt', extract(epoch from a.created_at)) order by a.created_at)
                     from public.association_applications a join public.profiles p on p.id = a.applicant_id
                    where a.club_id = p_club and a.status = 'pending' and p.deleted_at is null and not private.is_blocked_between(uid, a.applicant_id)), '[]'::jsonb);
end $$;

create or replace function public.apply_to_group(p_club text, p_company_key text, p_company_name text, p_trade text, p_region text, p_note text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.association_clubs; lvl int; a public.association_applications;
begin
  perform private.require_free(uid, 'trade');
  select * into c from public.association_clubs where id = p_club;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_company_key is null or char_length(p_company_key) not between 1 and 64 or char_length(coalesce(p_note, '')) > 200 or char_length(coalesce(p_company_name, '')) > 40
     or char_length(coalesce(p_trade, '')) not between 1 and 40 or p_region !~ '^[A-Z]{2}$' then raise exception 'invalid_application' using errcode = 'P0001'; end if;
  if c.owner_id is not null and c.owner_id <> uid and private.is_blocked_between(uid, c.owner_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  select level into lvl from public.profiles where id = uid;
  if c.min_level > coalesce(lvl, 0) then raise exception 'level_too_low' using errcode = 'P0001'; end if;
  if (c.trade_name is not null and private.assoc_slug(c.trade_name) <> private.assoc_slug(p_trade)) or (c.region is not null and c.region <> p_region) then raise exception 'not_eligible' using errcode = 'P0001'; end if;
  if not c.needs_approval or c.owner_id = uid then return jsonb_build_object('status', 'open'); end if;
  if not exists (select 1 from public.association_applications x where x.club_id = c.id and x.applicant_id = uid and x.company_key = p_company_key)
     and (select count(*) from public.association_applications x where x.applicant_id = uid and x.status = 'pending') >= 10 then
    raise exception 'too_many_applications' using errcode = 'P0001';
  end if;
  insert into public.association_applications (club_id, applicant_id, company_key, company_name, trade_name, note)
    values (c.id, uid, p_company_key, coalesce(p_company_name, ''), p_trade, coalesce(p_note, ''))
    on conflict (club_id, applicant_id, company_key) do update
      set status = 'pending', note = excluded.note, company_name = excluded.company_name, trade_name = excluded.trade_name, created_at = now(), decided_at = null
      where public.association_applications.status = 'declined'
    returning * into a;
  if a.id is null then select * into a from public.association_applications where club_id = c.id and applicant_id = uid and company_key = p_company_key; end if;
  return jsonb_build_object('status', a.status, 'id', a.id);
end $$;

revoke execute on function public.search_groups(text), public.club_members(text), public.group_applications(text), public.apply_to_group(text, text, text, text, text, text) from public, anon;
grant execute on function public.search_groups(text), public.club_members(text), public.group_applications(text), public.apply_to_group(text, text, text, text, text, text) to authenticated;
