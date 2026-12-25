create table private.funding_invites (
  from_id uuid not null references public.profiles (id) on delete cascade,
  to_id uuid not null references public.profiles (id) on delete cascade,
  ref text not null,
  at timestamptz not null default now(),
  primary key (from_id, to_id, ref)
);
create index funding_invites_to on private.funding_invites (to_id, at desc);
alter table private.funding_invites enable row level security;
revoke all on private.funding_invites from public, anon, authenticated;

create function private.funding_given(uid uuid) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce(sum(g.amount), 0)::bigint from private.city_pledges g join private.city_funding f on f.id = g.funding_id
   where g.funder_id = uid and g.refunded_at is null and f.status = 'funded' and not f.owned;
$$;

create function private.funding_tier(p_given bigint) returns text language sql stable security definer set search_path = '' as $$
  select case when p_given >= private.city_num('badgeGold') then 'gold' when p_given >= private.city_num('badgeSilver') then 'silver' when p_given >= private.city_num('badgeBronze') then 'bronze' end;
$$;

create or replace function private.funding_json(uid uuid, f private.city_funding, k private.funding_kinds) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', f.id, 'kind', f.kind, 'label', k.label, 'placeID', f.place_id, 'target', f.target, 'minPledge', k.min_pledge,
    'raised', private.funding_raised(f.id), 'status', f.status, 'expiresAt', extract(epoch from f.expires_at), 'readyAt', extract(epoch from f.ready_at),
    'owned', f.owned, 'owner', private.display_name(f.owner_id), 'mine', coalesce(f.owner_id = uid, false), 'audience', f.audience, 'ventureID', f.venture_id,
    'workDays', k.work_days, 'liftPercent', case when k.on_place and not k.owned then private.city_num('restoreFootfallPercent')::int end,
    'countryCode', f.country_code, 'cityID', f.city_id, 'address', (select p.address from public.city_places p where p.id = f.place_id),
    'cost', (select v.cost from private.city_ventures v where v.id = f.venture_id), 'builderFee', (select v.builder_fee from private.city_ventures v where v.id = f.venture_id),
    'landValue', (select v.land_value from private.city_ventures v where v.id = f.venture_id),
    'stateShare', (select coalesce(sum(amount), 0) from private.city_pledges where funding_id = f.id and refunded_at is null and funder_id is null),
    'funders', (select coalesce(jsonb_agg(jsonb_build_object('name', private.display_name(x.funder_id), 'amount', x.amount, 'mine', coalesce(x.funder_id = uid, false), 'state', x.funder_id is null,
            'computer', x.funder_id is not null and private.is_computer(x.funder_id), 'tier', case when x.funder_id is not null then private.funding_tier(private.funding_given(x.funder_id)) end)
          order by x.amount desc, x.first), '[]'::jsonb)
      from (select funder_id, sum(amount)::bigint as amount, min(id) as first from private.city_pledges where funding_id = f.id and refunded_at is null group by funder_id) x));
$$;

create function private.funding_shown(uid uuid, p_ref text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare f private.city_funding; k private.funding_kinds; t record; part text[] := string_to_array(coalesce(p_ref, ''), '.'); invited text;
begin
  if p_ref ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    select * into f from private.city_funding x where x.id = p_ref::uuid;
  elsif array_length(part, 1) = 3 then
    select x.* into f from private.city_funding x join private.funding_kinds y on y.kind = x.kind and not y.owned
     where x.kind = part[1] and x.country_code = part[2] and x.city_id = part[3] and x.status in ('open', 'funded') and not x.owned;
  end if;
  if f.id is not null then
    select * into k from private.funding_kinds y where y.kind = f.kind;
    if not (private.funding_may_join(uid, f) or exists (select 1 from private.city_pledges g where g.funding_id = f.id and g.funder_id = uid)) then return null; end if;
  end if;
  select private.display_name(i.from_id) into invited from private.funding_invites i
   where i.to_id = uid and i.ref = p_ref and not private.is_blocked_between(uid, i.from_id) order by i.at limit 1;
  if f.id is not null then return private.funding_json(uid, f, k) || jsonb_build_object('invitedBy', invited); end if;
  if array_length(part, 1) is distinct from 3 then return null; end if;
  select * into k from private.funding_kinds y where y.kind = part[1] and not y.owned;
  if k.kind is null then return null; end if;
  select * into t from private.funding_terms(part[2], part[3], k);
  if t.target is null or not exists (select 1 from public.city_cities c where c.country_code = part[2] and c.city_id = part[3]) then return null; end if;
  return jsonb_build_object('id', null, 'kind', k.kind, 'label', k.label, 'placeID', t.place_id, 'target', t.target, 'minPledge', k.min_pledge,
    'raised', 0, 'status', 'none', 'expiresAt', null, 'readyAt', null, 'owned', false, 'owner', null, 'mine', false, 'audience', 'open', 'ventureID', null,
    'countryCode', part[2], 'cityID', part[3], 'address', (select p.address from public.city_places p where p.id = t.place_id),
    'workDays', k.work_days, 'liftPercent', case when k.on_place then private.city_num('restoreFootfallPercent')::int end,
    'stateShare', t.target * private.city_num('fundingStatePercent')::int / 100, 'funders', '[]'::jsonb, 'invitedBy', invited);
end $$;

create function private.funding_ready(p_ref text) returns void language plpgsql security definer set search_path = '' as $$
declare part text[] := string_to_array(coalesce(p_ref, ''), '.');
begin
  if array_length(part, 1) = 3 and exists (select 1 from public.city_cities c where c.country_code = part[2] and c.city_id = part[3]) then
    perform private.together_specials(part[2], part[3]);
  end if;
  perform private.funding_expire();
end $$;

create function public.funding_project(p_ref text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); out jsonb;
begin
  perform private.funding_ready(p_ref);
  out := private.funding_shown(uid, p_ref);
  if out is null then raise exception 'not_found' using errcode = 'P0001'; end if;
  return out;
end $$;

create function public.funding_friends() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); r record; one jsonb; out jsonb := '[]'::jsonb;
begin
  perform private.funding_expire();
  for r in select ref from (
      select f.id::text as ref, f.created_at as at from private.city_funding f
       where f.status in ('open', 'funded') and (f.owner_id = uid
         or (f.owned and f.status = 'open' and private.are_friends(uid, f.owner_id))
         or exists (select 1 from private.city_pledges g where g.funding_id = f.id and g.funder_id = uid and g.refunded_at is null))
      union all
      select i.ref, i.at from private.funding_invites i where i.to_id = uid and i.at > now() - make_interval(days => 60)
    ) x group by ref order by max(at) desc limit 40 loop
    one := private.funding_shown(uid, r.ref);
    if one is not null and one ->> 'status' in ('none', 'open', 'funded') and not exists (select 1 from jsonb_array_elements(out) e
        where e ->> 'kind' = one ->> 'kind' and e ->> 'cityID' = one ->> 'cityID' and e ->> 'placeID' is not distinct from one ->> 'placeID') then
      out := out || one;
    end if;
  end loop;
  return out;
end $$;

create function public.funding_tell(p_ref text, p_friend uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); one jsonb; ref text;
begin
  perform private.funding_ready(p_ref);
  one := private.funding_shown(uid, p_ref);
  if one is null or one ->> 'status' not in ('none', 'open') then raise exception 'not_found' using errcode = 'P0001'; end if;
  if (one ->> 'owned')::boolean and not (one ->> 'mine')::boolean then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_friend is null or not private.are_friends(uid, p_friend) or private.is_blocked_between(uid, p_friend) then raise exception 'friends_only' using errcode = 'P0001'; end if;
  if (one ->> 'owned')::boolean then perform private.sale_people(uid, p_friend); end if;
  ref := case when (one ->> 'owned')::boolean then one ->> 'id' else (one ->> 'kind') || '.' || (one ->> 'countryCode') || '.' || (one ->> 'cityID') end;
  insert into private.funding_invites (from_id, to_id, ref) values (uid, p_friend, ref) on conflict do nothing;
  if not found then raise exception 'already_invited' using errcode = 'P0001'; end if;
  perform private.city_note(p_friend, 0, 'city_news', 'Invitation to fund a project',
    private.display_name(uid) || ' invites you to fund ' || coalesce(one ->> 'address', one ->> 'label') || ' in ' || initcap(one ->> 'cityID') || '.', one ->> 'placeID',
    jsonb_build_object('tone', 'n', 'fundingRef', ref));
  return jsonb_build_object('invited', p_friend, 'ref', ref);
end $$;

create function public.funding_plaque(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f private.city_funding; label text; total numeric;
begin
  select * into f from private.city_funding x where x.place_id = p_place and x.status = 'funded' order by x.funded_at desc limit 1;
  if f.id is null then return null; end if;
  select k.label into label from private.funding_kinds k where k.kind = f.kind;
  total := greatest(1, private.funding_raised(f.id));
  return jsonb_build_object('label', label, 'address', (select p.address from public.city_places p where p.id = f.place_id), 'kind', f.kind,
    'total', (select count(distinct coalesce(g.funder_id::text, 'state')) from private.city_pledges g where g.funding_id = f.id and g.refunded_at is null),
    'readyAt', extract(epoch from f.ready_at),
    'funders', (select coalesce(jsonb_agg(jsonb_build_object('name', private.display_name(x.funder_id), 'shareMille', floor(x.amount * 1000 / total)::int,
            'mine', coalesce(x.funder_id = uid, false), 'state', x.funder_id is null, 'computer', x.funder_id is not null and private.is_computer(x.funder_id))
          order by x.amount desc, x.first), '[]'::jsonb)
      from (select funder_id, sum(amount)::bigint as amount, min(id) as first from private.city_pledges g
             where g.funding_id = f.id and g.refunded_at is null and (g.funder_id is null or not private.is_blocked_between(uid, g.funder_id))
             group by funder_id order by sum(amount) desc, min(id) limit 100) x));
end $$;

create or replace function public.funding_badge(p_player uuid default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); who uuid := coalesce(p_player, uid); given bigint := 0; projects int := 0; helped jsonb := '[]'::jsonb;
begin
  if not private.is_blocked_between(uid, who) then
    given := private.funding_given(who);
    select count(distinct g.funding_id) into projects from private.city_pledges g join private.city_funding f on f.id = g.funding_id
     where g.funder_id = who and g.refunded_at is null and f.status = 'funded' and not f.owned;
    select coalesce(jsonb_agg(x.row order by x.at desc), '[]'::jsonb) into helped from (
      select f.funded_at as at, jsonb_build_object('kind', f.kind, 'label', k.label, 'cityID', f.city_id, 'address', p.address, 'placeID', f.place_id,
          'amount', sum(g.amount), 'readyAt', extract(epoch from f.ready_at)) as row
        from private.city_pledges g join private.city_funding f on f.id = g.funding_id join private.funding_kinds k on k.kind = f.kind
        left join public.city_places p on p.id = f.place_id
       where g.funder_id = who and g.refunded_at is null and f.status = 'funded' and not f.owned
       group by f.id, k.label, p.address order by f.funded_at desc limit 12) x;
  end if;
  return jsonb_build_object('playerID', who, 'name', private.display_name(who), 'given', given, 'projects', projects, 'tier', private.funding_tier(given),
    'bronze', private.city_num('badgeBronze'), 'silver', private.city_num('badgeSilver'), 'gold', private.city_num('badgeGold'), 'helped', helped);
end $$;

create function public.funding_owner(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); who uuid;
begin
  select owner_id into who from public.city_holds where place_id = p_place;
  if who is null or who = uid or private.is_computer(who) or private.is_blocked_between(uid, who) then return null; end if;
  return public.funding_badge(who);
end $$;

create function public.funding_friend_states(p_ref text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); one jsonb; key text; fid uuid;
begin
  perform private.funding_ready(p_ref);
  one := private.funding_shown(uid, p_ref);
  if one is null then raise exception 'not_found' using errcode = 'P0001'; end if;
  fid := (one ->> 'id')::uuid;
  key := case when (one ->> 'owned')::boolean then one ->> 'id' else (one ->> 'kind') || '.' || (one ->> 'countryCode') || '.' || (one ->> 'cityID') end;
  return coalesce((select jsonb_agg(jsonb_build_object('playerID', x.id, 'invited', x.invited, 'gave', x.gave)) from (
    select fr.id, exists (select 1 from private.funding_invites i where i.from_id = uid and i.to_id = fr.id and i.ref = key) as invited,
        (select coalesce(sum(g.amount), 0) from private.city_pledges g where g.funding_id = fid and g.funder_id = fr.id and g.refunded_at is null) as gave
      from (select case when requester_id = uid then addressee_id else requester_id end as id from public.friendships
             where status = 'accepted' and uid in (requester_id, addressee_id)) fr) x
    where x.invited or x.gave > 0), '[]'::jsonb);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('funding_project', 60, 3000, false, false), ('funding_friends', 30, 2000, false, false), ('funding_plaque', 60, 3000, false, false), ('funding_tell', 10, 100, true, true),
  ('funding_owner', 60, 3000, false, false), ('funding_friend_states', 30, 2000, false, false)
on conflict (rpc) do nothing;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'fundingInvites', private.acct_rows('select * from private.funding_invites where $1 in (from_id, to_id)', uid), $a$ || marker);
end $$;

revoke all on function private.funding_shown(uuid, text), private.funding_ready(text), private.funding_given(uuid), private.funding_tier(bigint) from public, anon, authenticated;
revoke execute on function public.funding_project(text), public.funding_friends(), public.funding_tell(text, uuid), public.funding_plaque(text), public.funding_owner(text), public.funding_friend_states(text) from public, anon, authenticated;
grant execute on function public.funding_project(text), public.funding_friends(), public.funding_tell(text, uuid), public.funding_plaque(text), public.funding_owner(text), public.funding_friend_states(text) to authenticated;
