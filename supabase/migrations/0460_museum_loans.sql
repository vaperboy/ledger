create table public.museum_loans (
  id uuid primary key default gen_random_uuid(),
  lender_id uuid not null references public.profiles (id) on delete cascade,
  borrower_id uuid not null references public.profiles (id) on delete cascade,
  thing_id text not null check (length(thing_id) between 1 and 80),
  title text not null check (length(title) between 1 and 80),
  kind text not null check (length(kind) between 1 and 20),
  art_item text not null check (length(art_item) between 1 and 80),
  until date not null,
  created_at timestamptz not null default now(),
  check (lender_id <> borrower_id)
);
create index museum_loans_lender on public.museum_loans (lender_id, until);
create index museum_loans_borrower on public.museum_loans (borrower_id, until);
alter table public.museum_loans enable row level security;
revoke all on public.museum_loans from anon, authenticated;

create function private.museum_room() returns int language sql immutable set search_path = '' as $$ select 6 $$;

create function private.museum_loan_count(p_borrower uuid) returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.museum_loans where borrower_id = p_borrower and until >= (now() at time zone 'utc')::date;
$$;

create function private.museum_loans_json(p_borrower uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', l.id, 'title', l.title, 'kind', l.kind, 'artItemID', l.art_item,
    'name', private.display_name(l.lender_id), 'until', l.until) order by l.created_at), '[]'::jsonb)
  from public.museum_loans l where l.borrower_id = p_borrower and l.until >= (now() at time zone 'utc')::date;
$$;

create or replace function private.museum_json(uid uuid, s public.home_shows) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('owner', s.owner_id, 'name', private.display_name(s.owner_id), 'key', s.home_key, 'visit', s.visit, 'mine', s.owner_id = uid,
    'visits', (select count(*) from public.museum_visits v where v.owner_id = s.owner_id and v.home_key = s.home_key),
    'loans', private.museum_loans_json(s.owner_id));
$$;

create function public.museum_lend_targets() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('owner', f.id, 'name', private.display_name(f.id),
      'room', greatest(0, private.museum_room() - private.museum_loan_count(f.id))) order by private.display_name(f.id))
    from public.profiles f
    where f.id <> uid and f.deleted_at is null and private.are_friends(uid, f.id) and not private.is_blocked_between(uid, f.id)
      and exists (select 1 from public.home_shows h where h.owner_id = f.id and h.visit ->> 'museum' = 'true')), '[]'::jsonb);
end $$;

create function public.museum_lend(p_borrower uuid, p_thing text, p_title text, p_kind text, p_art text, p_days int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); today date := (now() at time zone 'utc')::date; back date;
begin
  if p_days not in (7, 14, 28) then raise exception 'bad_days' using errcode = 'P0001'; end if;
  if p_borrower = uid or not private.are_friends(uid, p_borrower) or private.is_blocked_between(uid, p_borrower)
     or not exists (select 1 from public.home_shows h where h.owner_id = p_borrower and h.visit ->> 'museum' = 'true') then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('museum_loan.' || p_borrower::text, 0));
  perform pg_advisory_xact_lock(hashtextextended('museum_thing.' || uid::text || '.' || p_thing, 0));
  if exists (select 1 from public.museum_loans where lender_id = uid and thing_id = p_thing and until >= today) then
    raise exception 'already_lent' using errcode = 'P0001';
  end if;
  if private.museum_loan_count(p_borrower) >= private.museum_room() then raise exception 'no_room' using errcode = 'P0001'; end if;
  back := today + p_days;
  insert into public.museum_loans (lender_id, borrower_id, thing_id, title, kind, art_item, until)
    values (uid, p_borrower, p_thing, p_title, p_kind, p_art, back);
  return jsonb_build_object('until', back);
end $$;

create function public.my_museum_loans() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); today date := (now() at time zone 'utc')::date;
begin
  return jsonb_build_object(
    'given', coalesce((select jsonb_agg(jsonb_build_object('thingID', thing_id, 'title', title, 'name', private.display_name(borrower_id), 'until', until) order by until)
      from public.museum_loans where lender_id = uid and until >= today), '[]'::jsonb),
    'received', private.museum_loans_json(uid));
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('museum_lend_targets', 30, 1000, false, false), ('museum_lend', 10, 60, false, false), ('my_museum_loans', 30, 1000, false, false)
on conflict (rpc) do nothing;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'museumLoans', private.acct_rows('select * from public.museum_loans where lender_id = $1 or borrower_id = $1', uid), $a$ || marker);
end $$;

revoke all on function private.museum_room(), private.museum_loan_count(uuid), private.museum_loans_json(uuid) from public, anon, authenticated;
revoke execute on function public.museum_lend_targets(), public.museum_lend(uuid, text, text, text, text, int), public.my_museum_loans() from public, anon, authenticated;
grant execute on function public.museum_lend_targets(), public.museum_lend(uuid, text, text, text, text, int), public.my_museum_loans() to authenticated;
