create table public.museum_likes (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  visitor_id uuid not null references public.profiles (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (owner_id, visitor_id),
  check (owner_id <> visitor_id)
);
create index museum_likes_visitor on public.museum_likes (visitor_id);
alter table public.museum_likes enable row level security;
revoke all on public.museum_likes from anon, authenticated;

create or replace function private.museum_json(uid uuid, s public.home_shows) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('owner', s.owner_id, 'name', private.display_name(s.owner_id), 'key', s.home_key, 'visit', s.visit, 'mine', s.owner_id = uid,
    'visits', (select count(*) from public.museum_visits v where v.owner_id = s.owner_id and v.home_key = s.home_key),
    'loans', private.museum_loans_json(s.owner_id),
    'likes', (select count(*) from public.museum_likes k where k.owner_id = s.owner_id),
    'liked', exists (select 1 from public.museum_likes k where k.owner_id = s.owner_id and k.visitor_id = uid));
$$;

create function public.museum_like(p_owner uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_owner = uid or private.is_blocked_between(uid, p_owner) or private.linked(uid, p_owner) or private.same_device(uid, p_owner)
     or not exists (select 1 from public.home_shows where owner_id = p_owner and visit ->> 'museum' = 'true') then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  insert into public.museum_likes (owner_id, visitor_id) values (p_owner, uid) on conflict do nothing;
  return jsonb_build_object('likes', (select count(*) from public.museum_likes where owner_id = p_owner));
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values ('museum_like', 20, 200, false, false) on conflict (rpc) do nothing;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'museumLikes', private.acct_rows('select * from public.museum_likes where visitor_id = $1', uid), $a$ || marker);
end $$;

revoke execute on function public.museum_like(uuid) from public, anon, authenticated;
grant execute on function public.museum_like(uuid) to authenticated;
