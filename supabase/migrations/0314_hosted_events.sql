create table public.hosted_events (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references public.profiles (id) on delete cascade,
  country_code text not null,
  city_id text not null,
  kind text not null check (kind in ('tradeFair', 'raceDay', 'gala')),
  colour int not null check (colour between 0 and 15),
  place text not null check (char_length(place) between 1 and 64),
  held_on date not null,
  stands int not null check (stands > 0),
  cost bigint not null check (cost > 0),
  repaid bigint not null default 0 check (repaid >= 0),
  created_at timestamptz not null default now(),
  check (repaid <= cost)
);
create index hosted_events_city on public.hosted_events (country_code, city_id, held_on);
create index hosted_events_host on public.hosted_events (host_id, created_at desc);
create table public.event_stands (
  event_id uuid not null references public.hosted_events (id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_key text not null,
  name text not null,
  fee bigint not null check (fee >= 0),
  taken_at timestamptz not null default now(),
  primary key (event_id, owner_id)
);
create table public.event_visits (
  event_id uuid not null,
  owner_id uuid not null,
  visitor_id uuid not null references public.profiles (id) on delete cascade,
  primary key (event_id, owner_id, visitor_id),
  foreign key (event_id, owner_id) references public.event_stands (event_id, owner_id) on delete cascade
);
create index event_stands_owner on public.event_stands (owner_id);
create index event_visits_visitor on public.event_visits (visitor_id);
alter table public.hosted_events enable row level security;
alter table public.event_stands enable row level security;
alter table public.event_visits enable row level security;

create function public.event_create(p_key uuid, p_country text, p_city text, p_kind text, p_colour int, p_place text, p_day date, p_stands int)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done jsonb; made uuid; price bigint; ahead int;
        args jsonb := jsonb_build_object('country', p_country, 'city', p_city, 'kind', p_kind, 'colour', p_colour, 'place', p_place, 'day', p_day, 'stands', p_stands);
begin
  perform private.require_free(uid, 'trade');
  if private.is_new_player(uid) then raise exception 'too_new' using errcode = 'P0001'; end if;
  done := private.late_replay(uid, p_key, 'event_create', args);
  if done is not null then return done; end if;
  if p_kind is null or p_kind not in ('tradeFair', 'raceDay', 'gala') or p_colour is null or p_colour not between 0 and 15
     or p_place is null or char_length(p_place) not between 1 and 64 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.city_require_open(p_country, p_city);
  perform pg_advisory_xact_lock(hashtextextended('events:' || p_country || p_city, 0));
  if exists (select 1 from public.hosted_events e where e.host_id = uid and e.created_at > now() - make_interval(days => private.late_num('ev.hostDays')::int)) then
    raise exception 'too_soon' using errcode = 'P0001';
  end if;
  ahead := p_day - (now() at time zone 'utc')::date;
  if ahead is null or ahead < private.late_num('ev.minDays') or ahead > private.late_num('ev.maxDays') then raise exception 'bad_day' using errcode = 'P0001'; end if;
  if p_stands is null or p_stands < 1 or p_stands > private.late_num('ev.' || p_kind || '.stands') then raise exception 'bad_stands' using errcode = 'P0001'; end if;
  if p_stands > private.late_num('ev.stadiumAbove') and not exists (select 1 from public.landmarks l where l.country_code = p_country and l.city_id = p_city and l.kind = 'stadium' and l.opened_at is not null) then
    raise exception 'needs_stadium' using errcode = 'P0001';
  end if;
  if (select count(*) from public.hosted_events e where e.country_code = p_country and e.city_id = p_city and date_trunc('week', e.held_on) = date_trunc('week', p_day))
     >= private.late_num('ev.cityWeek') then raise exception 'city_full' using errcode = 'P0001'; end if;
  price := private.late_num('ev.' || p_kind || '.cost');
  insert into public.hosted_events (host_id, country_code, city_id, kind, colour, place, held_on, stands, cost)
    values (uid, p_country, p_city, p_kind, p_colour, p_place, p_day, p_stands, price) returning id into made;
  perform private.late_money(uid, -price, 'event_host', made::text, 'Cost of your event');
  return private.late_remember(uid, p_key, 'event_create', args, jsonb_build_object('id', made, 'charged', price));
end $$;

create function public.event_take_stand(p_key uuid, p_event uuid, p_company_key text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done jsonb; args jsonb := jsonb_build_object('event', p_event, 'company', p_company_key);
        e public.hosted_events; company text; ahead int; fresh boolean; price bigint := 0; pts int := 0;
begin
  perform private.require_free(uid, 'trade');
  done := private.late_replay(uid, p_key, 'event_stand', args);
  if done is not null then return done; end if;
  select * into e from public.hosted_events where id = p_event for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if e.host_id = uid then raise exception 'own_event' using errcode = 'P0001'; end if;
  if private.linked(uid, e.host_id) or private.same_device(uid, e.host_id) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, e.host_id) then raise exception 'blocked' using errcode = 'P0001'; end if;
  select c.name into company from public.companies_public c where c.owner_id = uid and c.company_key = p_company_key;
  if company is null then raise exception 'invalid_company' using errcode = 'P0001'; end if;
  if exists (select 1 from public.event_stands s where s.event_id = e.id and s.owner_id = uid) then raise exception 'already_there' using errcode = 'P0001'; end if;
  ahead := e.held_on - (now() at time zone 'utc')::date;
  if ahead < 0 then raise exception 'bad_day' using errcode = 'P0001'; end if;
  if (select count(*) from public.event_stands s where s.event_id = e.id) >= e.stands then raise exception 'full' using errcode = 'P0001'; end if;
  fresh := private.is_new_player(uid);
  if not fresh then
    if ahead > private.late_num('ev.openDays') then raise exception 'new_first' using errcode = 'P0001'; end if;
    price := greatest(0, least(e.cost / e.stands, e.cost - e.repaid));
  end if;
  insert into public.event_stands (event_id, owner_id, company_key, name, fee) values (e.id, uid, p_company_key, company, price);
  if price > 0 then
    update public.hosted_events set repaid = repaid + price where id = e.id;
    perform private.late_money(uid, -price, 'event_stand', e.id::text, 'Stand fee');
    perform private.late_money(e.host_id, price, 'event_stand_income', e.id::text, company || ' took a stand at your event');
  else
    pts := private.help_award(e.host_id, uid, 'stand', e.id::text || ':' || uid::text);
  end if;
  return private.late_remember(uid, p_key, 'event_stand', args, jsonb_build_object('event', e.id, 'charged', price, 'hostPoints', pts));
end $$;

create function public.event_visit(p_event uuid, p_owner uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_owner = uid or private.linked(uid, p_owner) or private.same_device(uid, p_owner) then raise exception 'own_event' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.hosted_events e join public.event_stands s on s.event_id = e.id
                  where e.id = p_event and s.owner_id = p_owner and e.held_on = (now() at time zone 'utc')::date) then
    raise exception 'not_found' using errcode = 'P0001';
  end if;
  insert into public.event_visits (event_id, owner_id, visitor_id) values (p_event, p_owner, uid) on conflict do nothing;
  return jsonb_build_object('counted', found);
end $$;

create function public.city_events(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'colour', e.colour, 'place', e.place, 'day', e.held_on, 'host', private.display_name(e.host_id),
      'mine', e.host_id = uid, 'stands', e.stands, 'fee', e.cost / e.stands,
      'openToAll', e.held_on - (now() at time zone 'utc')::date <= private.late_num('ev.openDays'),
      'taken', coalesce((select jsonb_agg(jsonb_build_object('owner', s.owner_id, 'name', s.name, 'mine', s.owner_id = uid,
          'visitors', (select count(*) from public.event_visits v where v.event_id = s.event_id and v.owner_id = s.owner_id)) order by s.taken_at)
        from public.event_stands s where s.event_id = e.id), '[]'::jsonb))
      order by e.held_on, e.created_at)
    from public.hosted_events e where e.country_code = p_country and e.city_id = p_city and e.held_on >= (now() at time zone 'utc')::date - 7
      and not private.is_blocked_between(uid, e.host_id)), '[]'::jsonb);
end $$;

revoke execute on function public.event_create(uuid, text, text, text, int, text, date, int), public.event_take_stand(uuid, uuid, text), public.event_visit(uuid, uuid),
  public.city_events(text, text) from public, anon, authenticated;
grant execute on function public.event_create(uuid, text, text, text, int, text, date, int), public.event_take_stand(uuid, uuid, text), public.event_visit(uuid, uuid),
  public.city_events(text, text) to authenticated;
