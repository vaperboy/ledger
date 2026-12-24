create table public.museum_visits (
  owner_id uuid not null,
  home_key text not null,
  visitor_id uuid not null references public.profiles (id) on delete cascade,
  day date not null default (now() at time zone 'utc')::date,
  primary key (owner_id, home_key, visitor_id, day),
  foreign key (owner_id, home_key) references public.home_shows (owner_id, home_key) on delete cascade,
  check (owner_id <> visitor_id)
);
create index museum_visits_visitor on public.museum_visits (visitor_id);
alter table public.museum_visits enable row level security;

create function private.museum_json(uid uuid, s public.home_shows) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('owner', s.owner_id, 'name', private.display_name(s.owner_id), 'key', s.home_key, 'visit', s.visit, 'mine', s.owner_id = uid,
    'visits', (select count(*) from public.museum_visits v where v.owner_id = s.owner_id and v.home_key = s.home_key));
$$;

create function public.museum_browse(p_country text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(private.museum_json(uid, s.*::public.home_shows) order by s.updated_at desc)
    from (select h.* from public.home_shows h join public.profiles p on p.id = h.owner_id and p.deleted_at is null
           where h.visit ->> 'museum' = 'true' and (p_country is null or h.visit ->> 'countryCode' = p_country)
             and not private.is_blocked_between(uid, h.owner_id)
           order by h.updated_at desc limit 50) s), '[]'::jsonb);
end $$;

create function public.museum_visit(p_owner uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); s public.home_shows;
begin
  select * into s from public.home_shows where owner_id = p_owner and visit ->> 'museum' = 'true' order by updated_at desc limit 1;
  if not found or private.is_blocked_between(uid, p_owner) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if uid <> p_owner and not private.linked(uid, p_owner) and not private.same_device(uid, p_owner) then
    insert into public.museum_visits (owner_id, home_key, visitor_id) values (s.owner_id, s.home_key, uid) on conflict do nothing;
  end if;
  return private.museum_json(uid, s);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('museum_browse', 30, 1000, false, false), ('museum_visit', 60, 500, false, false)
on conflict (rpc) do nothing;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'museumVisits', private.acct_rows('select * from public.museum_visits where visitor_id = $1', uid), $a$ || marker);
end $$;

revoke all on function private.museum_json(uuid, public.home_shows) from public, anon, authenticated;
revoke execute on function public.museum_browse(text), public.museum_visit(uuid) from public, anon, authenticated;
grant execute on function public.museum_browse(text), public.museum_visit(uuid) to authenticated;
