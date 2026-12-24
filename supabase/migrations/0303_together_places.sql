create table private.city_landmarks (
  place_id text primary key references public.city_places (id) on delete cascade,
  country_code text not null,
  city_id text not null,
  kind text not null check (kind in ('theatre', 'station', 'mill')),
  restorer uuid references public.profiles (id) on delete set null,
  plaque text,
  restored_at timestamptz,
  ready_at timestamptz,
  unique (country_code, city_id, kind)
);
create unique index city_landmarks_restorer on private.city_landmarks (restorer, country_code, city_id);
alter table private.rare_places add column kind text;
create table private.use_changes (place_id text primary key references public.city_places (id) on delete cascade, ready_at timestamptz not null);
create table private.popup_kinds (kind text primary key, category text not null, weekly_percent int not null check (weekly_percent > 0), from_month int not null, to_month int not null);
insert into private.popup_kinds (kind, category, weekly_percent, from_month, to_month) values
  ('foodtruck', 'food', 30, 1, 12), ('stall', 'shop', 20, 1, 12), ('christmas', 'shop', 30, 11, 12);
create table private.city_popups (
  id uuid primary key default gen_random_uuid(),
  place_id text not null references public.city_places (id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null references private.popup_kinds (kind),
  company_key text,
  paid bigint not null check (paid > 0),
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  done boolean not null default false
);
create unique index city_popups_place on private.city_popups (place_id) where not done;
create index city_popups_owner on private.city_popups (owner_id) where not done;
alter table private.city_landmarks enable row level security;
alter table private.use_changes enable row level security;
alter table private.popup_kinds enable row level security;
alter table private.city_popups enable row level security;
revoke all on private.city_landmarks, private.use_changes, private.popup_kinds, private.city_popups from public, anon, authenticated;

create function private.together_specials(cc text, p_city text) returns void language plpgsql security definer set search_path = '' as $$
declare k record; p public.city_places; a int;
begin
  perform pg_advisory_xact_lock(hashtextextended('specials:' || cc || '.' || p_city, 0));
  for a in select area from public.city_area_kinds order by area loop
    perform private.city_open(cc, p_city, a);
  end loop;
  for k in select * from (values ('theatre', 'Old theatre', array[0, 1]), ('station', 'Old station', array[0, 1]), ('mill', 'Old mill', array[3, 5])) x (kind, label, areas) loop
    continue when exists (select 1 from private.city_landmarks where country_code = cc and city_id = p_city and kind = k.kind);
    select q.* into p from public.city_places q where q.country_code = cc and q.city_id = p_city and q.area = any (k.areas) and q.floor_m2 > 0 and not q.starter
        and q.role in ('ready', 'firm', 'plot') and not exists (select 1 from public.city_holds h where h.place_id = q.id)
        and not exists (select 1 from private.city_landmarks l where l.place_id = q.id) and not exists (select 1 from private.rare_places r where r.place_id = q.id)
      order by q.floor_m2 desc, private.city_hash(q.id || k.kind), q.id limit 1;
    continue when not found;
    insert into private.city_landmarks (place_id, country_code, city_id, kind) values (p.id, cc, p_city, k.kind);
    update public.city_places set role = 'public', civic = k.label where id = p.id;
  end loop;
  for k in select * from (values ('corner', 'Corner on the main square', array[0]), ('cinema', 'Old cinema', array[0, 1]), ('lighthouse', 'Lighthouse', array[3])) x (kind, label, areas) loop
    continue when exists (select 1 from private.rare_places r join public.city_places q on q.id = r.place_id where q.country_code = cc and q.city_id = p_city and r.kind = k.kind);
    continue when k.kind = 'lighthouse' and exists (select 1 from public.city_inland where country_code = cc and city_id = p_city);
    select q.* into p from public.city_places q where q.country_code = cc and q.city_id = p_city and q.area = any (k.areas) and not q.starter
        and q.role in ('ready', 'firm', 'plot') and (k.kind <> 'cinema' or q.floor_m2 > 0) and not exists (select 1 from public.city_holds h where h.place_id = q.id)
        and not exists (select 1 from private.city_landmarks l where l.place_id = q.id) and not exists (select 1 from private.rare_places r where r.place_id = q.id)
      order by case when k.kind = 'corner' then q.block * 4 + q.lot else 0 end, private.city_hash(q.id || k.kind), q.id limit 1;
    continue when not found;
    insert into private.rare_places (place_id, kind) values (p.id, k.kind);
    update public.city_places set role = 'public', civic = k.label where id = p.id;
  end loop;
end $$;

create function private.landmark_cost(p_kind text) returns bigint language sql stable security definer set search_path = '' as $$
  select private.city_num(case p_kind when 'theatre' then 'restoreTheatre' when 'station' then 'restoreStation' else 'restoreMill' end)::bigint;
$$;

create function public.city_specials(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.city_require_open(p_country, p_city);
  perform private.together_specials(p_country, p_city);
  return jsonb_build_object(
    'landmarks', (select coalesce(jsonb_agg(jsonb_build_object('placeID', l.place_id, 'kind', l.kind, 'address', p.address, 'floorM2', p.floor_m2,
        'price', p.base_price, 'restoreCost', case when l.restored_at is null then private.landmark_cost(l.kind) else 0 end,
        'restored', l.restored_at is not null, 'plaque', l.plaque, 'readyAt', extract(epoch from l.ready_at),
        'taken', h.place_id is not null, 'mine', coalesce(h.owner_id = uid, false), 'askPrice', h.ask_price) order by l.kind), '[]'::jsonb)
      from private.city_landmarks l join public.city_places p on p.id = l.place_id left join public.city_holds h on h.place_id = l.place_id
     where l.country_code = p_country and l.city_id = p_city),
    'rare', (select coalesce(jsonb_agg(jsonb_build_object('placeID', r.place_id, 'kind', r.kind, 'address', p.address, 'taken', h.place_id is not null) order by r.kind), '[]'::jsonb)
      from private.rare_places r join public.city_places p on p.id = r.place_id left join public.city_holds h on h.place_id = r.place_id
     where p.country_code = p_country and p.city_id = p_city),
    'popups', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'placeID', x.place_id, 'kind', x.kind, 'owner', private.display_name(x.owner_id), 'mine', x.owner_id = uid,
        'company', f.name, 'endsAt', extract(epoch from x.ends_at)) order by x.ends_at, x.id), '[]'::jsonb)
      from private.city_popups x join public.city_places p on p.id = x.place_id left join public.companies_public f on f.owner_id = x.owner_id and f.company_key = x.company_key
     where p.country_code = p_country and p.city_id = p_city and not x.done and x.ends_at > now() and not private.is_blocked_between(uid, x.owner_id)));
end $$;

create function public.popup_quote(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.city_places; month int := extract(month from now())::int;
begin
  perform private.require_player();
  p := private.city_lock_place(p_place);
  return (select coalesce(jsonb_agg(jsonb_build_object('kind', k.kind, 'weekly', greatest(100, p.base_rent * k.weekly_percent / 100), 'maxWeeks', private.city_num('popupMaxWeeks')::int,
      'refusal', private.city_refusal(p.country_code, p.city_id, p.area, k.category, private.city_num('popupM2')::bigint, 1)) order by k.kind), '[]'::jsonb)
    from private.popup_kinds k where month between k.from_month and k.to_month);
end $$;

create function public.use_quote(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; area bigint; now_kind text;
begin
  select * into h from public.city_holds where place_id = p_place and owner_id = uid;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  if h.tenure <> 'own' or (p.floor_m2 = 0 and h.built_kind is null) then raise exception 'unsuitable_place' using errcode = 'P0001'; end if;
  now_kind := coalesce(h.built_kind, case p.kind when 'warehouse' then 'warehouse' when 'office' then 'office' when 'house' then 'house' when 'farm' then 'farm' else 'shop' end);
  area := case when p.floor_m2 > 0 then p.floor_m2 else p.land_m2 * 6 / 10 * h.built_floors end;
  return (select jsonb_agg(jsonb_build_object('kind', u.kind, 'cost', private.city_num('usePermit')::bigint + private.together_price(p, area, u.rate_use) * private.city_num('useWorkPercent')::int / 100,
      'days', private.city_num('useChangeDays')::int,
      'refusal', coalesce(private.city_refusal(p.country_code, p.city_id, p.area, b.category, p.land_m2, private.city_side(p.land_m2)), private.city_noise(p, b.category))) order by u.kind)
    from private.together_uses u join public.city_building_categories b on b.kind = u.kind where u.kind <> now_kind);
end $$;

create function public.landmark_restore(p_key uuid, p_place text, p_at_most bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); l private.city_landmarks; p public.city_places; done jsonb; work bigint; total bigint; name text; new_uses text[];
  args jsonb := jsonb_build_object('place', p_place, 'atMost', p_at_most);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'landmark_restore', args);
  if done is not null then return done; end if;
  if private.pm_num('grace.block_big') >= 1 and private.in_grace(uid) then raise exception 'in_grace' using errcode = 'P0001'; end if;
  p := private.city_lock_place(p_place);
  select * into l from private.city_landmarks where place_id = p.id for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if exists (select 1 from public.city_holds where place_id = p.id) then raise exception 'place_taken' using errcode = 'P0001'; end if;
  work := case when l.restored_at is null then private.landmark_cost(l.kind) else 0 end;
  total := p.base_price + work;
  if p_at_most is null or total > p_at_most then raise exception 'price_changed' using errcode = 'P0001', detail = total::text; end if;
  if work > 0 and exists (select 1 from private.city_landmarks where restorer = uid and country_code = l.country_code and city_id = l.city_id) then
    raise exception 'landmark_limit' using errcode = 'P0001';
  end if;
  if not private.city_can_pay(uid, total) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into public.city_holds (place_id, owner_id, tenure, source, paid, billed_until, empty_since)
    values (p.id, uid, 'own', 'city', total, now() + private.city_period(), now());
  perform private.city_note(uid, -total, 'landmark_restore', 'Landmark bought', p.civic || ', ' || p.address || '.', p.id, jsonb_build_object('tone', 'good'));
  perform private.treasury_post(l.country_code, total, 'landmark_restore', p.id);
  if l.restored_at is null then
    name := left(private.display_name(uid), 40);
    new_uses := case l.kind when 'theatre' then array['shop', 'kitchen'] when 'station' then array['shop', 'kitchen', 'office'] else array['kitchen', 'industrial', 'warehouse'] end;
    update public.city_places set uses = new_uses, kind = 'shopBuilding' where id = p.id;
    update private.city_landmarks set restorer = uid, plaque = 'Restored by ' || name, restored_at = now(), ready_at = now() + private.game_days(private.city_num('restoreDays')::int)
      where place_id = p.id returning * into l;
    insert into private.use_changes (place_id, ready_at) values (p.id, l.ready_at) on conflict (place_id) do update set ready_at = excluded.ready_at;
    perform private.together_event(p.id, 'restoring', uid);
  end if;
  return private.city_remember(uid, p_key, 'landmark_restore', args, jsonb_build_object('placeID', p.id, 'charged', total, 'plaque', l.plaque, 'readyAt', extract(epoch from l.ready_at)));
end $$;

create function public.use_change(p_key uuid, p_place text, p_kind text, p_at_most bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; u private.together_uses; done jsonb; now_kind text; floors int; area bigint; total bigint; ready timestamptz;
  args jsonb := jsonb_build_object('place', p_place, 'kind', p_kind, 'atMost', p_at_most);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'use_change', args);
  if done is not null then return done; end if;
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place for update;
  if h.tenure <> 'own' or (p.floor_m2 = 0 and h.built_kind is null) then raise exception 'unsuitable_place' using errcode = 'P0001'; end if;
  if h.company_key is not null or exists (select 1 from private.city_centres where place_id = p.id) then raise exception 'in_use' using errcode = 'P0001'; end if;
  if h.ask_price is not null or private.city_listed(uid, h.asset_kind, h.item_id) then raise exception 'place_listed' using errcode = 'P0001'; end if;
  if private.venture_on(p.id) then raise exception 'venture_open' using errcode = 'P0001'; end if;
  if h.built_ready_at > now() or exists (select 1 from private.use_changes where place_id = p.id and ready_at > now()) then raise exception 'still_building' using errcode = 'P0001'; end if;
  select * into u from private.together_uses where kind = p_kind;
  now_kind := coalesce(h.built_kind, case p.kind when 'warehouse' then 'warehouse' when 'office' then 'office' when 'house' then 'house' when 'farm' then 'farm' else 'shop' end);
  if not found or u.kind is null or p_kind = now_kind then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  floors := greatest(1, coalesce(h.built_floors, p.floors));
  area := case when p.floor_m2 > 0 then p.floor_m2 else p.land_m2 * 6 / 10 * floors end;
  total := private.city_num('usePermit')::bigint + private.together_price(p, area, u.rate_use) * private.city_num('useWorkPercent')::int / 100;
  if p_at_most is null or total > p_at_most then raise exception 'price_changed' using errcode = 'P0001', detail = total::text; end if;
  if not private.city_can_pay(uid, total) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.city_build_as(uid, p.id, p_kind, floors);
  ready := now() + private.game_days(private.city_num('useChangeDays')::int);
  update public.city_holds set built_ready_at = ready, empty_since = now() where place_id = p.id;
  update public.city_places set uses = u.uses, kind = u.place_kind where id = p.id;
  insert into private.use_changes (place_id, ready_at) values (p.id, ready) on conflict (place_id) do update set ready_at = excluded.ready_at;
  perform private.city_note(uid, -total, 'use_change', 'Permit and works', p.address || '.', p.id, jsonb_build_object('tone', 'n'));
  perform private.treasury_post(p.country_code, total, 'use_change', p.id);
  return private.city_remember(uid, p_key, 'use_change', args, jsonb_build_object('placeID', p.id, 'kind', p_kind, 'charged', total, 'readyAt', extract(epoch from ready)));
end $$;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('private.city_company_ok(uuid, text, public.city_places)'::regprocedure);
  a := 'if (select count(*) from public.city_holds where owner_id = uid and company_key = p_company';
  if position(a in def) = 0 then raise exception 'city_company_ok changed'; end if;
  execute replace(def, a, 'if exists (select 1 from private.use_changes where place_id = p.id and ready_at > now()) then
    raise exception ''still_building'' using errcode = ''P0001'', detail = ''The work is not finished yet.'';
  end if;
  ' || a);
end $$;

do $$
declare def text; a text;
begin
  def := pg_get_functiondef('public.sealed_read(text)'::regprocedure);
  a := 'where l.place_id = p.id and l.done_at is null) desc, p.base_price, p.id limit 30';
  if position(a in def) = 0 then raise exception 'sealed_read changed'; end if;
  execute replace(def, a, 'where l.place_id = p.id and l.done_at is null) desc, exists (select 1 from private.rare_places rp where rp.place_id = p.id) desc, p.base_price, p.id limit 30');
end $$;

create function public.popup_open(p_key uuid, p_place text, p_kind text, p_weeks int, p_company_key text default null, p_at_most bigint default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); k private.popup_kinds; p public.city_places; prior jsonb; total bigint; x private.city_popups; month int := extract(month from now())::int; why text;
  args jsonb := jsonb_build_object('place', p_place, 'kind', p_kind, 'weeks', p_weeks, 'company', p_company_key, 'atMost', p_at_most);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  prior := private.city_replay(uid, p_key, 'popup_open', args);
  if prior is not null then return prior; end if;
  select * into k from private.popup_kinds where kind = p_kind;
  if not found or p_weeks is null or p_weeks not between 1 and private.city_num('popupMaxWeeks')::int then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if month not between k.from_month and k.to_month then raise exception 'not_in_season' using errcode = 'P0001'; end if;
  p := private.city_lock_place(p_place);
  update private.city_popups set done = true where place_id = p.id and not done and ends_at <= now();
  if p.starter or p.role in ('home', 'public') or exists (select 1 from public.city_holds where place_id = p.id)
     or exists (select 1 from private.city_popups where place_id = p.id and not done) or exists (select 1 from private.sealed_lots where place_id = p.id and done_at is null) then
    raise exception 'place_taken' using errcode = 'P0001';
  end if;
  why := private.city_refusal(p.country_code, p.city_id, p.area, k.category, private.city_num('popupM2')::bigint, 1);
  if why is not null then raise exception 'zone_refused' using errcode = 'P0001', detail = why; end if;
  if p_company_key is not null and not exists (select 1 from public.companies_public where owner_id = uid and company_key = p_company_key) then
    raise exception 'unknown_company' using errcode = 'P0001';
  end if;
  if (select count(*) from private.city_popups where owner_id = uid and not done and ends_at > now()) >= private.city_num('popupsPerPlayer') then
    raise exception 'popup_limit' using errcode = 'P0001';
  end if;
  total := greatest(100, p.base_rent * k.weekly_percent / 100) * p_weeks;
  if p_at_most is not null and total > p_at_most then raise exception 'price_changed' using errcode = 'P0001', detail = total::text; end if;
  if not private.city_can_pay(uid, total) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into private.city_popups (place_id, owner_id, kind, company_key, paid, ends_at)
    values (p.id, uid, p_kind, p_company_key, total, now() + private.game_days(7 * p_weeks)) returning * into x;
  perform private.city_note(uid, -total, 'popup_fee', 'Pop-up place', p.address || '.', p.id, jsonb_build_object('tone', 'n'));
  perform private.treasury_post(p.country_code, total, 'popup_fee', x.id::text);
  perform private.together_event(p.id, 'popup', uid);
  perform private.push_city(p.country_code, p.city_id, 'place', p.id);
  return private.city_remember(uid, p_key, 'popup_open', args, jsonb_build_object('id', x.id, 'placeID', p.id, 'charged', total, 'endsAt', extract(epoch from x.ends_at)));
end $$;

create function public.popup_close(p_popup uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); x private.city_popups;
begin
  update private.city_popups set done = true where id = p_popup and owner_id = uid returning * into x;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  perform private.push_city(p.country_code, p.city_id, 'place', p.id) from public.city_places p where p.id = x.place_id;
  return jsonb_build_object('id', x.id, 'closed', true);
end $$;

create function private.popup_on_hold() returns trigger language plpgsql security definer set search_path = '' as $$
declare x private.city_popups; back bigint; p public.city_places;
begin
  select * into x from private.city_popups where place_id = new.place_id and not done for update;
  if not found then return new; end if;
  update private.city_popups set done = true where id = x.id;
  if x.owner_id <> new.owner_id and x.ends_at > now() then
    back := floor(x.paid * extract(epoch from x.ends_at - now()) / greatest(1, extract(epoch from x.ends_at - x.starts_at)))::bigint;
    select * into p from public.city_places where id = x.place_id;
    if back > 0 then
      perform private.city_note(x.owner_id, back, 'popup_refund', 'Your pop-up had to move', 'Money back for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n'));
    end if;
  end if;
  return new;
end $$;
create trigger popup_on_hold after insert on public.city_holds for each row execute function private.popup_on_hold();

revoke all on function private.together_specials(text, text), private.landmark_cost(text), private.popup_on_hold() from public, anon, authenticated;
revoke execute on function public.city_specials(text, text), public.landmark_restore(uuid, text, bigint), public.use_change(uuid, text, text, bigint),
  public.popup_open(uuid, text, text, int, text, bigint), public.popup_close(uuid), public.popup_quote(text), public.use_quote(text) from public, anon, authenticated;
grant execute on function public.city_specials(text, text), public.landmark_restore(uuid, text, bigint), public.use_change(uuid, text, text, bigint),
  public.popup_open(uuid, text, text, int, text, bigint), public.popup_close(uuid), public.popup_quote(text), public.use_quote(text) to authenticated;
