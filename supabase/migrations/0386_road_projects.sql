insert into public.city_rules (key, value) values
  ('roadNoticeDays', 4), ('roadSuitDays', 2), ('roadWorkDays', 2), ('roadPickDays', 4), ('roadBonusPercent', 15), ('roadMovingPercent', 2), ('roadMovingMin', 20000),
  ('roadValueCapPercent', 125), ('roadCourtPercent', 3), ('roadCourtMin', 15000), ('roadFirmPercent', 2), ('roadFirmMin', 10000),
  ('roadOddsMore', 20), ('roadOddsMoved', 10), ('roadOddsBusy', 10), ('roadOddsJobs', 10), ('roadOddsLandmark', 25), ('roadOddsFirm', 10), ('roadBusyFootfall', 1500),
  ('roadWidenCost', 2600000), ('roadNewCost', 3800000), ('roadWidenRoom', 60), ('roadNewRoom', 120), ('roadWidenPlaces', 2), ('roadNewPlaces', 3)
on conflict (key) do nothing;

create table private.road_projects (
  id uuid primary key default gen_random_uuid(),
  key uuid not null unique,
  country_code text not null,
  city_id text not null,
  street text not null,
  kind text not null check (kind in ('widen', 'new')),
  room int not null check (room > 0),
  works bigint not null check (works >= 0),
  status text not null default 'buying' check (status in ('buying', 'building', 'done')),
  done_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index road_project_open on private.road_projects (country_code, city_id, street) where status <> 'done';
create table private.road_takings (
  id uuid primary key default gen_random_uuid(),
  project_id uuid not null references private.road_projects (id) on delete cascade,
  place_id text not null references public.city_places (id),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  tenure text not null check (tenure in ('own', 'lease')),
  value bigint not null check (value >= 0),
  bonus bigint not null check (bonus >= 0),
  moving bigint not null check (moving >= 0),
  total bigint not null check (total >= 0),
  free_place text,
  status text not null default 'offered' check (status in ('offered', 'accepted', 'sued', 'paid', 'more', 'moved', 'gone')),
  deadline timestamptz not null,
  suit_ends timestamptz,
  court_fee bigint not null default 0,
  firm_owner uuid references public.profiles (id) on delete set null,
  firm_company text,
  firm_fee bigint not null default 0,
  odds_more int,
  odds_moved int,
  paid bigint not null default 0,
  decided_at timestamptz,
  unique (project_id, place_id)
);
create unique index road_taking_open on private.road_takings (place_id) where status in ('offered', 'accepted', 'sued');
create index road_takings_owner on private.road_takings (owner_id, status);
create table private.road_taken (place_id text primary key references public.city_places (id), project_id uuid not null references private.road_projects (id) on delete cascade);
create index road_taken_project on private.road_taken (project_id);
create index road_takings_firm on private.road_takings (firm_owner);
alter table private.road_projects enable row level security;
alter table private.road_takings enable row level security;
alter table private.road_taken enable row level security;

create function private.road_value(p public.city_places) returns bigint language plpgsql stable security definer set search_path = '' as $$
declare got jsonb; mille numeric := 1000;
begin
  if to_regprocedure('private.city_stats(text,text,integer,text,text,bigint,integer)') is not null then
    execute 'select private.city_stats($1, $2, $3, $4, ''own'', null, 90)' into got using p.country_code, p.city_id, p.area::int, p.kind;
    mille := least(greatest(coalesce((got ->> 'price')::numeric, 1000), 1000), private.city_num('roadValueCapPercent') * 10);
  end if;
  return floor(p.base_price * mille / 1000)::bigint;
end $$;

create function private.road_offer(p public.city_places, p_tenure text, p_deposit bigint, out value bigint, out bonus bigint, out moving bigint, out total bigint)
language plpgsql stable security definer set search_path = '' as $$
begin
  value := case when p_tenure = 'own' then private.road_value(p) else coalesce(p_deposit, 0) end;
  bonus := case when p_tenure = 'own' then floor(value * private.city_num('roadBonusPercent') / 100)::bigint else 0 end;
  moving := greatest(private.city_num('roadMovingMin')::bigint,
    floor(case when p_tenure = 'own' then value else p.base_price end * private.city_num('roadMovingPercent') / 100)::bigint);
  total := value + bonus + moving;
end $$;

create function private.road_places(cc text, p_city text, p_street text, p_kind text) returns setof public.city_places
language sql stable security definer set search_path = '' as $$
  select p.* from public.city_places p left join public.city_holds h on h.place_id = p.id
   where p.country_code = cc and p.city_id = p_city and private.road_street(p.area, p.address) = p_street
     and p.civic is null and p.role <> 'public' and not p.starter
     and not exists (select 1 from private.city_centres c where c.place_id = p.id)
     and not exists (select 1 from private.road_taken t where t.place_id = p.id)
     and not exists (select 1 from private.road_takings t where t.place_id = p.id and t.status in ('offered', 'accepted', 'sued'))
     and (h.place_id is null or (h.source <> 'saved' and not (p.kind = 'emptyPlot' and h.asset_kind is not distinct from 'building')))
   order by (h.place_id is not null), p.base_price, p.id
   limit private.city_num(case when p_kind = 'new' then 'roadNewPlaces' else 'roadWidenPlaces' end)::int;
$$;

create function private.road_plan_json(cc text, p_city text, p_street text, p_kind text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p public.city_places; h public.city_holds; o record; places jsonb := '[]'::jsonb; buys bigint := 0; works bigint; added int; s record;
begin
  if p_kind not in ('widen', 'new') then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into s from private.road_streets(cc, p_city) x where x.street = p_street;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  for p in select * from private.road_places(cc, p_city, p_street, p_kind) loop
    select * into h from public.city_holds where place_id = p.id;
    if found then
      select * into o from private.road_offer(p, h.tenure, h.deposit);
      buys := buys + o.total;
      places := places || jsonb_build_object('placeID', p.id, 'address', p.address, 'owner', private.display_name(h.owner_id), 'tenure', h.tenure, 'total', o.total);
    else
      places := places || jsonb_build_object('placeID', p.id, 'address', p.address, 'owner', null, 'tenure', null, 'total', 0);
    end if;
  end loop;
  works := private.city_num(case when p_kind = 'new' then 'roadNewCost' else 'roadWidenCost' end)::bigint;
  added := private.city_num(case when p_kind = 'new' then 'roadNewRoom' else 'roadWidenRoom' end)::int;
  return jsonb_build_object('street', p_street, 'kind', p_kind, 'trips', s.trips, 'room', s.room, 'roomAfter', s.room + added, 'places', places, 'works', works,
    'purchases', buys, 'balance', private.road_balance(cc, p_city), 'weeks', private.city_num('roadWorkDays')::int);
end $$;

create function public.road_plan(p_country text, p_city text, p_street text, p_kind text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_admin();
  return private.road_plan_json(p_country, p_city, p_street, p_kind);
end $$;

create function private.road_free_place(cc text, p_city text, p_near public.city_places) returns text language sql stable security definer set search_path = '' as $$
  select p.id from public.city_places p
   where p.country_code = cc and p.city_id = p_city and p.kind = 'emptyPlot' and not p.starter and p.role not in ('home', 'public')
     and not exists (select 1 from public.city_holds h where h.place_id = p.id)
     and not exists (select 1 from private.road_taken t where t.place_id = p.id)
     and not exists (select 1 from private.road_takings t where t.free_place = p.id and coalesce(t.decided_at, t.deadline) + make_interval(days => private.city_num('roadPickDays')::int) > now())
   order by (p.area <> p_near.area), (p.x - p_near.x) * (p.x - p_near.x) + (p.y - p_near.y) * (p.y - p_near.y), p.id limit 1;
$$;

create function public.road_start(p_key uuid, p_country text, p_city text, p_street text, p_kind text) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_admin(); plan jsonb; pid uuid; p public.city_places; h public.city_holds; o record; free text; name text; need bigint; old private.road_projects;
begin
  if p_key is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('road:' || p_country || ':' || p_city, 0));
  select * into old from private.road_projects where key = p_key;
  if found then return jsonb_build_object('project', old.id, 'duplicate', true); end if;
  if exists (select 1 from private.road_projects j where j.country_code = p_country and j.city_id = p_city and j.street = p_street and j.status <> 'done') then
    raise exception 'road_busy' using errcode = 'P0001';
  end if;
  plan := private.road_plan_json(p_country, p_city, p_street, p_kind);
  need := (plan ->> 'works')::bigint + (plan ->> 'purchases')::bigint;
  if need > private.road_balance(p_country, p_city) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into private.road_projects (key, country_code, city_id, street, kind, room, works)
    values (p_key, p_country, p_city, p_street, p_kind, (plan ->> 'roomAfter')::int - (plan ->> 'room')::int, (plan ->> 'works')::bigint) returning id into pid;
  perform private.road_book(p_country, p_city, -(plan ->> 'works')::bigint, 'works', pid::text);
  name := substr(p_street, position(':' in p_street) + 1);
  for p in select c.* from jsonb_array_elements(plan -> 'places') with ordinality as j(v, i) join public.city_places c on c.id = j.v ->> 'placeID' order by j.i loop
    select * into h from public.city_holds where place_id = p.id for update;
    if not found then
      insert into private.road_taken (place_id, project_id) values (p.id, pid);
      continue;
    end if;
    select * into o from private.road_offer(p, h.tenure, h.deposit);
    free := private.road_free_place(p_country, p_city, p);
    insert into private.road_takings (project_id, place_id, owner_id, tenure, value, bonus, moving, total, free_place, deadline)
      values (pid, p.id, h.owner_id, h.tenure, o.value, o.bonus, o.moving, o.total, free, now() + make_interval(days => private.city_num('roadNoticeDays')::int));
    perform private.road_book(p_country, p_city, -o.total, 'purchase', pid::text);
    update public.city_holds set ask_price = null where place_id = p.id;
    perform private.road_tell(h.owner_id, 'The city needs ' || p.address,
      'For a road on ' || name || '. You have 4 weeks: sell for ' || o.total || ' kr, or sue.', 'taking:' || pid || ':' || p.id, jsonb_build_object('place', p.id, 'tone', 'bad'));
  end loop;
  if not exists (select 1 from private.road_takings t where t.project_id = pid) then
    update private.road_projects set status = 'building', done_at = now() + make_interval(days => private.city_num('roadWorkDays')::int) where id = pid;
  end if;
  perform private.audit(uid, 'road_project', p_country || '.' || p_city || ':' || p_street, null, plan, p_kind);
  return jsonb_build_object('project', pid, 'duplicate', false);
end $$;

create function private.road_firm_ok(uid uuid, p_firm uuid, p_company text) returns boolean language sql stable security definer set search_path = '' as $$
  select p_firm <> uid and not private.linked(uid, p_firm) and not private.is_blocked_between(uid, p_firm)
     and exists (select 1 from public.companies_public c where c.owner_id = p_firm and c.company_key = p_company and private.city_trade_id(c.trade) = 'law');
$$;

create function private.road_facts(t private.road_takings) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p public.city_places; busy boolean; jobs boolean; landmark boolean;
begin
  select * into p from public.city_places where id = t.place_id;
  busy := p.footfall >= private.city_num('roadBusyFootfall');
  jobs := exists (select 1 from public.city_holds h join public.companies_public c on c.owner_id = h.owner_id and c.company_key = h.company_key
                   where h.place_id = p.id and c.updated_at > now() - interval '30 days');
  landmark := p.civic is not null;
  return jsonb_build_object('busy', busy, 'footfall', p.footfall, 'jobs', jobs, 'landmark', landmark);
end $$;

create function private.road_odds(f jsonb, p_firm boolean, out more int, out moved int) language sql stable security definer set search_path = '' as $$
  select (private.city_num('roadOddsMore') + case when (f ->> 'busy')::boolean then private.city_num('roadOddsBusy') else 0 end
          + case when p_firm then private.city_num('roadOddsFirm') else 0 end)::int,
         (private.city_num('roadOddsMoved') + case when (f ->> 'jobs')::boolean then private.city_num('roadOddsJobs') else 0 end
          + case when (f ->> 'landmark')::boolean then private.city_num('roadOddsLandmark') else 0 end)::int;
$$;

create function private.road_fee(p_value bigint, p_percent text, p_min text) returns bigint language sql stable security definer set search_path = '' as $$
  select greatest(private.city_num(p_min)::bigint, floor(p_value * private.city_num(p_percent) / 100)::bigint);
$$;

create function public.road_accept(p_taking uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); t private.road_takings;
begin
  select * into t from private.road_takings where id = p_taking and owner_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if t.status = 'accepted' then return jsonb_build_object('status', t.status); end if;
  if t.status <> 'offered' or t.deadline <= now() then raise exception 'road_closed' using errcode = 'P0001'; end if;
  update private.road_takings set status = 'accepted' where id = t.id;
  return jsonb_build_object('status', 'accepted');
end $$;

create function public.road_sue(p_taking uuid, p_firm uuid default null, p_firm_company text default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); t private.road_takings; j private.road_projects; f jsonb; o record; court bigint; fee bigint := 0; address text;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into t from private.road_takings where id = p_taking and owner_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if t.status <> 'offered' or t.deadline <= now() or t.tenure <> 'own' then raise exception 'road_closed' using errcode = 'P0001'; end if;
  if p_firm is not null and not coalesce(private.road_firm_ok(uid, p_firm, p_firm_company), false) then raise exception 'road_firm' using errcode = 'P0001'; end if;
  select * into j from private.road_projects where id = t.project_id;
  court := private.road_fee(t.value, 'roadCourtPercent', 'roadCourtMin');
  if p_firm is not null then fee := private.road_fee(t.value, 'roadFirmPercent', 'roadFirmMin'); end if;
  if not private.city_can_pay(uid, court + fee) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  f := private.road_facts(t);
  select * into o from private.road_odds(f, p_firm is not null);
  select p.address into address from public.city_places p where p.id = t.place_id;
  perform private.city_note(uid, -court, 'city_court', 'Court fee paid', 'Your case about ' || address || '.', t.place_id, jsonb_build_object('tone', 'n'));
  perform private.road_book(j.country_code, j.city_id, court, 'court_fee', t.id::text);
  if p_firm is not null then
    perform private.city_note(uid, -fee, 'city_court', 'Law firm paid', 'Your case about ' || address || '.', t.place_id, jsonb_build_object('tone', 'n'));
    perform private.city_note(p_firm, fee, 'city_case', 'A case for your law firm', 'The case about ' || address || '.', t.place_id,
      jsonb_build_object('tone', 'good', 'companyKey', p_firm_company));
  end if;
  update private.road_takings set status = 'sued', suit_ends = now() + make_interval(days => private.city_num('roadSuitDays')::int), court_fee = court,
    firm_owner = p_firm, firm_company = p_firm_company, firm_fee = fee, odds_more = o.more, odds_moved = o.moved where id = t.id;
  return jsonb_build_object('status', 'sued', 'courtFee', court, 'firmFee', fee, 'more', o.more, 'moved', o.moved);
end $$;

create function private.road_settle(p_taking uuid) returns void language plpgsql security definer set search_path = '' as $$
declare t private.road_takings; j private.road_projects; h public.city_holds; address text; outcome text := 'paid'; amount bigint; extra bigint := 0; draw int;
begin
  select * into t from private.road_takings where id = p_taking for update;
  if not found or t.status not in ('offered', 'accepted', 'sued') then return; end if;
  if (t.status = 'sued' and t.suit_ends > now()) or (t.status <> 'sued' and t.deadline > now()) then return; end if;
  select * into j from private.road_projects where id = t.project_id;
  select p.address into address from public.city_places p where p.id = t.place_id;
  select * into h from public.city_holds where place_id = t.place_id for update;
  if not found or h.owner_id <> t.owner_id then
    update private.road_takings set status = 'gone', decided_at = now() where id = t.id;
    perform private.road_book(j.country_code, j.city_id, t.total, 'returned', t.id::text);
    insert into private.road_taken (place_id, project_id) select t.place_id, t.project_id where h.place_id is null on conflict do nothing;
    return;
  end if;
  if t.status = 'sued' then
    draw := floor(random() * 100)::int;
    if draw < t.odds_moved then outcome := 'moved';
    elsif draw < t.odds_moved + t.odds_more then outcome := 'more'; extra := floor(t.value * private.city_num('roadBonusPercent') / 100)::bigint;
    end if;
  end if;
  if outcome = 'moved' then
    update private.road_takings set status = 'moved', decided_at = now() where id = t.id;
    perform private.road_book(j.country_code, j.city_id, t.total, 'returned', t.id::text);
    perform private.road_tell(t.owner_id, 'You won: the road is moved', 'You keep ' || address || '.', 'verdict:' || t.id, jsonb_build_object('tone', 'good'));
    return;
  end if;
  amount := t.total + extra;
  update private.road_takings set status = case when outcome = 'more' then 'more' else 'paid' end, paid = amount, decided_at = now() where id = t.id;
  perform private.road_book(j.country_code, j.city_id, -extra, 'purchase', t.id::text);
  insert into private.road_taken (place_id, project_id) values (t.place_id, t.project_id) on conflict do nothing;
  delete from public.city_holds where place_id = t.place_id;
  perform private.city_note(t.owner_id, amount, 'city_road_paid',
    case when outcome = 'more' then 'You won more money' when t.court_fee > 0 then 'You lost the case' else 'The city bought your place' end,
    'Paid for ' || address || '.', t.place_id, jsonb_build_object('release', t.place_id, 'tone', case when outcome = 'paid' and t.court_fee > 0 then 'bad' else 'good' end,
      'companyKey', h.company_key));
end $$;

create function private.road_tick_city(cc text, p_city text) returns void language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  perform pg_advisory_xact_lock(hashtextextended('road:' || cc || ':' || p_city, 0));
  for r in select t.id from private.road_takings t join private.road_projects j on j.id = t.project_id
            where j.country_code = cc and j.city_id = p_city and t.status in ('offered', 'accepted', 'sued') order by t.id loop
    perform private.road_settle(r.id);
  end loop;
  update private.road_projects j set status = 'building', done_at = now() + make_interval(days => private.city_num('roadWorkDays')::int)
   where j.country_code = cc and j.city_id = p_city and j.status = 'buying'
     and not exists (select 1 from private.road_takings t where t.project_id = j.id and t.status in ('offered', 'accepted', 'sued'));
  for r in update private.road_projects j set status = 'done' where j.country_code = cc and j.city_id = p_city and j.status = 'building' and j.done_at <= now() returning j.* loop
    insert into private.road_bonus (country_code, city_id, street, room, project_id) values (cc, p_city, r.street, r.room, r.id) on conflict (project_id) do nothing;
  end loop;
  perform private.road_tolls(cc, p_city);
  perform private.road_jam_tick(cc, p_city);
end $$;

create function private.road_jobs() returns void language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select country_code, city_id from public.city_opened order by 1, 2 loop
    perform private.road_tick_city(r.country_code, r.city_id);
  end loop;
end $$;

create function private.road_guard() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if exists (select 1 from private.road_taken t where t.place_id = new.place_id)
       or exists (select 1 from private.road_takings t where t.free_place = new.place_id and t.owner_id <> new.owner_id
                   and coalesce(t.decided_at, t.deadline) + make_interval(days => private.city_num('roadPickDays')::int) > now()) then
      raise exception 'place_taken' using errcode = 'P0001';
    end if;
    return new;
  end if;
  if (new.owner_id <> old.owner_id or (new.ask_price is not null and new.ask_price is distinct from old.ask_price))
     and exists (select 1 from private.road_takings t where t.place_id = old.place_id and t.status in ('offered', 'accepted', 'sued')) then
    raise exception 'road_taking' using errcode = 'P0001';
  end if;
  return new;
end $$;
create trigger road_guard before insert or update on public.city_holds for each row execute function private.road_guard();

create function private.road_project_json(j private.road_projects) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', j.id, 'street', j.street, 'kind', j.kind, 'status', j.status, 'works', j.works,
    'purchases', coalesce((select sum(case when t.status in ('offered', 'accepted', 'sued') then t.total else t.paid end) from private.road_takings t where t.project_id = j.id), 0),
    'doneAt', extract(epoch from j.done_at), 'noticeEnds', (select extract(epoch from max(t.deadline)) from private.road_takings t where t.project_id = j.id and t.status in ('offered', 'accepted', 'sued')),
    'places', coalesce((select jsonb_agg(x.place_id order by x.place_id) from (select place_id from private.road_taken where project_id = j.id
        union select place_id from private.road_takings where project_id = j.id and status in ('offered', 'accepted', 'sued')) x), '[]'::jsonb));
$$;

create function private.road_taking_json(t private.road_takings, uid uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare p public.city_places; j private.road_projects; f jsonb; plain record; firm record; free public.city_places;
begin
  select * into p from public.city_places where id = t.place_id;
  select * into j from private.road_projects where id = t.project_id;
  select * into free from public.city_places where id = t.free_place;
  f := private.road_facts(t);
  select * into plain from private.road_odds(f, false);
  select * into firm from private.road_odds(f, true);
  return jsonb_build_object('id', t.id, 'placeID', t.place_id, 'address', p.address, 'countryCode', j.country_code, 'cityID', j.city_id, 'street', j.street,
    'tenure', t.tenure, 'value', t.value, 'bonus', t.bonus, 'moving', t.moving, 'total', t.total, 'status', t.status, 'deadline', extract(epoch from t.deadline),
    'suitEnds', extract(epoch from t.suit_ends), 'paid', t.paid,
    'free', case when free.id is null then null else jsonb_build_object('placeID', free.id, 'address', free.address, 'landM2', free.land_m2) end,
    'courtFee', private.road_fee(t.value, 'roadCourtPercent', 'roadCourtMin'), 'firmFee', private.road_fee(t.value, 'roadFirmPercent', 'roadFirmMin'),
    'facts', f, 'points', jsonb_build_object('busy', private.city_num('roadOddsBusy')::int, 'jobs', private.city_num('roadOddsJobs')::int,
      'landmark', private.city_num('roadOddsLandmark')::int), 'more', coalesce(t.odds_more, plain.more), 'moved', coalesce(t.odds_moved, plain.moved), 'firmMore', firm.more, 'firmMoved', firm.moved,
    'firms', case when t.status <> 'offered' then '[]'::jsonb else coalesce((select jsonb_agg(jsonb_build_object('ownerID', x.owner_id, 'companyKey', x.company_key, 'name', x.name, 'owner', private.display_name(x.owner_id)) order by x.name, x.owner_id)
        from (select c.owner_id, c.company_key, c.name from public.companies_public c
               where c.country = j.country_code and private.city_trade_id(c.trade) = 'law' and c.owner_id <> uid and c.updated_at > now() - interval '30 days'
                 and not private.linked(uid, c.owner_id) and not private.is_blocked_between(uid, c.owner_id)
               order by c.updated_at desc limit 12) x), '[]'::jsonb) end);
end $$;

create function public.road_state(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); since timestamptz := now() - make_interval(days => private.city_num('roadTollDays')::int / 7);
begin
  perform private.city_require_open(p_country, p_city);
  perform private.road_tick_city(p_country, p_city);
  return jsonb_build_object(
    'streets', coalesce((select jsonb_agg(jsonb_build_object('street', s.street, 'area', s.area, 'trips', s.trips, 'room', s.room, 'level', s.level,
        'since', (select extract(epoch from x.since) from private.road_jams x where x.country_code = p_country and x.city_id = p_city and x.street = s.street),
        'companies', case when s.level = 0 and not exists (select 1 from private.road_companies(p_country, p_city) m where m.street = s.street and m.owner_id = uid) then '[]'::jsonb
          else (select coalesce(jsonb_agg(jsonb_build_object('name', c.name, 'vans', c.vans, 'cars', c.cars, 'night', c.night, 'mine', c.owner_id = uid,
              'companyKey', case when c.owner_id = uid then c.company_key end, 'placeID', c.place_id) order by c.vans + c.cars desc, c.name), '[]'::jsonb)
            from private.road_companies(p_country, p_city) c where c.street = s.street) end) order by s.level desc, s.trips desc, s.street)
      from private.road_streets(p_country, p_city) s), '[]'::jsonb),
    'balance', private.road_balance(p_country, p_city),
    'income', coalesce((select jsonb_object_agg(k.kind, k.total) from (select l.kind, sum(l.amount)::bigint as total from private.road_ledger l
        where l.country_code = p_country and l.city_id = p_city and l.at > since and l.kind in ('land_tax', 'vehicle_tax', 'toll', 'court_fee') group by l.kind) k), '{}'::jsonb),
    'mine', coalesce((select jsonb_object_agg(k.kind, k.total) from (select l.kind, sum(l.amount)::bigint as total from private.road_ledger l
        where l.country_code = p_country and l.city_id = p_city and l.at > since and l.ref = uid::text and l.kind in ('vehicle_tax', 'toll') group by l.kind) k), '{}'::jsonb),
    'projects', coalesce((select jsonb_agg(private.road_project_json(j) order by j.created_at desc) from (select * from private.road_projects
        where country_code = p_country and city_id = p_city order by created_at desc limit 20) j), '[]'::jsonb),
    'takings', coalesce((select jsonb_agg(private.road_taking_json(t, uid) order by t.deadline desc) from private.road_takings t
        join private.road_projects j on j.id = t.project_id
        where t.owner_id = uid and j.country_code = p_country and j.city_id = p_city
          and (t.status in ('offered', 'accepted', 'sued') or t.decided_at > now() - interval '14 days')), '[]'::jsonb),
    'tollPerTrip', private.city_num('roadTollPerTrip')::int);
end $$;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'roadOffers', private.acct_rows('select * from private.road_takings where owner_id = $1', uid), $a$ || marker);
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('road_state', 60, 5000, false, false), ('road_plan', 60, 1000, false, false), ('road_start', 10, 50, false, false),
  ('road_accept', 20, 200, true, true), ('road_sue', 10, 50, true, true)
on conflict (rpc) do nothing;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-roads', '53 * * * *', 'select private.road_jobs()');
  end if;
end $$;

revoke all on function private.road_value(public.city_places), private.road_offer(public.city_places, text, bigint), private.road_places(text, text, text, text),
  private.road_plan_json(text, text, text, text), private.road_free_place(text, text, public.city_places), private.road_firm_ok(uuid, uuid, text),
  private.road_facts(private.road_takings), private.road_odds(jsonb, boolean), private.road_fee(bigint, text, text), private.road_settle(uuid),
  private.road_tick_city(text, text), private.road_jobs(), private.road_guard(), private.road_project_json(private.road_projects),
  private.road_taking_json(private.road_takings, uuid) from public, anon, authenticated;
revoke execute on function public.road_plan(text, text, text, text), public.road_start(uuid, text, text, text, text), public.road_accept(uuid),
  public.road_sue(uuid, uuid, text), public.road_state(text, text) from public, anon;
grant execute on function public.road_plan(text, text, text, text), public.road_start(uuid, text, text, text, text), public.road_accept(uuid),
  public.road_sue(uuid, uuid, text), public.road_state(text, text) to authenticated;
