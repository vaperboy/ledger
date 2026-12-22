insert into public.player_market_rules (key, value, minimum, maximum) values
  ('land.share', 0.0002, 0.000001, 0.01),
  ('land.floor_m2', 2000000, 0, 1000000000),
  ('land.price_top', 3, 1, 20),
  ('land.min_m2', 600, 1, 100000),
  ('land.max_m2', 100000, 600, 1000000),
  ('land.hold_minutes', 10, 1, 1440),
  ('land.claim_hour', 10, 1, 1000),
  ('land.claim_day', 40, 1, 10000),
  ('land.register_cap_m2', 200000, 0, 10000000),
  ('land.register_before', extract(epoch from now() + interval '90 days')::bigint, 0, 100000000000)
on conflict (key) do nothing;

create table public.land_countries (
  code text primary key references public.player_market_countries (code),
  area_km2 numeric not null check (area_km2 > 0),
  taken_m2 bigint not null default 0 check (taken_m2 >= 0)
);

insert into public.land_countries (code, area_km2) values
  ('NO', 385207), ('SE', 450295), ('PL', 312696), ('LT', 65300), ('DE', 357592), ('UK', 243610),
  ('FR', 551695), ('ES', 505990), ('NL', 41850), ('US', 9833517), ('CA', 9984670), ('AU', 7692024),
  ('JP', 377975), ('KR', 100412), ('BR', 8515767), ('CH', 41285), ('MX', 1964375), ('AE', 83600),
  ('IT', 301340), ('DK', 42952), ('FI', 338455), ('IE', 70273), ('SG', 734)
on conflict (code) do update set area_km2 = excluded.area_km2;

create table public.land_plots (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.profiles (id) on delete cascade,
  claimed_by uuid,
  claim_key uuid,
  country_code text not null references public.land_countries (code),
  city text not null check (char_length(city) between 1 and 64),
  district text not null check (char_length(district) between 1 and 64),
  m2 int not null check (m2 > 0),
  source text not null check (source in ('state', 'saved')),
  status text not null check (status in ('held', 'owned', 'released', 'expired')),
  price_factor numeric(6, 4) not null default 1 check (price_factor >= 1),
  asset_kind text check (asset_kind in ('plot', 'building')),
  item_id bigint check (item_id between 0 and 999999999999),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  expires_at timestamptz,
  check ((status = 'held') = (expires_at is not null)),
  check ((asset_kind is null) = (item_id is null)),
  check (status <> 'owned' or item_id is not null)
);
create unique index land_plots_claim on public.land_plots (claimed_by, claim_key) where claim_key is not null;
create unique index land_plots_asset on public.land_plots (owner_id, asset_kind, item_id) where status = 'owned';
create index land_plots_holds on public.land_plots (country_code, expires_at) where status = 'held';
create index land_plots_owner on public.land_plots (owner_id, created_at desc);

create table public.land_registrations (
  owner_id uuid primary key references public.profiles (id) on delete cascade,
  accepted int not null check (accepted >= 0),
  accepted_m2 bigint not null check (accepted_m2 >= 0),
  skipped int not null check (skipped >= 0),
  created_at timestamptz not null default now()
);

alter table public.land_countries enable row level security;
alter table public.land_plots enable row level security;
alter table public.land_registrations enable row level security;
revoke all on public.land_countries, public.land_plots, public.land_registrations from anon, authenticated;
grant select on public.land_countries, public.land_plots, public.land_registrations to authenticated;
create policy land_countries_read on public.land_countries for select to authenticated using (true);
create policy land_plots_own on public.land_plots for select to authenticated using (owner_id = (select auth.uid()));
create policy land_registrations_own on public.land_registrations for select to authenticated using (owner_id = (select auth.uid()));

create function private.land_count() returns trigger language plpgsql security definer set search_path = '' as $$
declare was bigint := 0; is_now bigint := 0; cc text;
begin
  if tg_op <> 'INSERT' then
    cc := old.country_code;
    if old.status in ('held', 'owned') then was := old.m2; end if;
  end if;
  if tg_op <> 'DELETE' then
    cc := new.country_code;
    if new.status in ('held', 'owned') then is_now := new.m2; end if;
  end if;
  if is_now <> was then update public.land_countries set taken_m2 = greatest(0, taken_m2 + is_now - was) where code = cc; end if;
  return null;
end $$;
create trigger land_plots_count after insert or delete or update of status, m2 on public.land_plots for each row execute function private.land_count();

create function private.land_total(area_km2 numeric) returns bigint language sql stable security definer set search_path = '' as $$
  select greatest(private.pm_num('land.floor_m2'), round(area_km2 * 1000000 * private.pm_num('land.share')))::bigint;
$$;

create function private.land_factor(total bigint, taken bigint) returns numeric language sql stable security definer set search_path = '' as $$
  select round(1 + (private.pm_num('land.price_top') - 1) * case when total > 0 then least(1, greatest(0, taken)::numeric / total) else 1 end, 4);
$$;

create function private.land_country_json(c public.land_countries) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('country', c.code, 'totalM2', t.total, 'takenM2', c.taken_m2, 'leftM2', greatest(0, t.total - c.taken_m2),
    'priceFactor', private.land_factor(t.total, c.taken_m2))
    from (select private.land_total(c.area_km2) as total) t;
$$;

create function private.land_lock(cc text) returns public.land_countries language plpgsql security definer set search_path = '' as $$
declare c public.land_countries;
begin
  select * into c from public.land_countries where code = cc for update;
  if not found then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  return c;
end $$;

create function private.land_expire(cc text) returns void language sql security definer set search_path = '' as $$
  update public.land_plots set status = 'expired', expires_at = null, updated_at = now()
   where country_code = cc and status = 'held' and expires_at <= now();
$$;

create function private.land_expire_all(cc text default null) returns void language plpgsql security definer set search_path = '' as $$
declare code_due text;
begin
  for code_due in select distinct p.country_code from public.land_plots p
                   where p.status = 'held' and p.expires_at <= now() and (cc is null or p.country_code = cc) order by 1 loop
    perform 1 from public.land_countries c where c.code = code_due for update skip locked;
    if found then perform private.land_expire(code_due); end if;
  end loop;
end $$;

create function private.land_user_lock(uid uuid) returns void language sql security definer set search_path = '' as $$
  select pg_advisory_xact_lock(hashtextextended('land:' || uid::text, 0));
$$;

create function private.land_plot_json(p public.land_plots) returns jsonb language sql stable set search_path = '' as $$
  select jsonb_build_object('plotID', p.id, 'country', p.country_code, 'city', p.city, 'district', p.district, 'm2', p.m2,
    'status', p.status, 'source', p.source, 'priceFactor', p.price_factor, 'kind', p.asset_kind, 'itemID', p.item_id,
    'expiresAt', extract(epoch from p.expires_at));
$$;

create function private.land_move(from_uid uuid, to_uid uuid, k text, old_id bigint, new_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.land_plots;
begin
  if k not in ('plot', 'building') then return; end if;
  select * into p from public.land_plots where owner_id = from_uid and asset_kind = k and item_id = old_id and status = 'owned';
  if not found then return; end if;
  if to_uid is null then
    perform private.land_lock(p.country_code);
    update public.land_plots set status = 'released', updated_at = now() where id = p.id;
  else
    update public.land_plots set owner_id = to_uid, item_id = new_id, updated_at = now() where id = p.id;
  end if;
end $$;

create or replace function private.holding_move_asset(from_uid uuid, to_uid uuid, k text, old_id bigint, trade uuid) returns bigint language plpgsql security definer set search_path = '' as $$
declare h public.player_holdings; id bigint;
begin
  delete from public.player_holdings where owner_id = from_uid and kind = k and item_id = old_id returning * into h;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  insert into public.holding_retired (owner_id, kind, item_id) values (from_uid, k, old_id) on conflict do nothing;
  if to_uid is null then
    perform private.land_move(from_uid, null, k, old_id, null);
    return null;
  end if;
  id := nextval('private.holding_ids');
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value, trade_id) values (to_uid, k, id, 1, h.value, trade);
  perform private.land_move(from_uid, to_uid, k, old_id, id);
  return id;
end $$;

create function public.land_read(p_country text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if p_country is not null and not exists (select 1 from public.land_countries where code = p_country) then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  perform private.land_expire_all(p_country);
  return jsonb_build_object('countries', (select coalesce(jsonb_agg(private.land_country_json(c) order by c.code), '[]'::jsonb)
    from public.land_countries c where p_country is null or c.code = p_country));
end $$;

create function public.land_claim(p_key uuid, p_country text, p_city text, p_district text, p_m2 int) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.land_countries; p public.land_plots; total bigint; factor numeric; repeated boolean := false;
begin
  perform private.require_free(uid, 'trade');
  if p_key is null or p_country is null or p_city is null or char_length(p_city) not between 1 and 64
     or p_district is null or char_length(p_district) not between 1 and 64 or p_m2 is null then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.land_user_lock(uid);
  select * into p from public.land_plots where claimed_by = uid and claim_key = p_key;
  repeated := found;
  if repeated then
    if p.country_code <> p_country or p.city <> p_city or p.district <> p_district or p.m2 <> p_m2 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
    c := private.land_lock(p_country);
    perform private.land_expire(p_country);
    select * into p from public.land_plots where id = p.id;
  else
    if p_m2 < private.pm_num('land.min_m2') or p_m2 > private.pm_num('land.max_m2') then raise exception 'invalid_size' using errcode = 'P0001'; end if;
    if private.pm_num('grace.block_big') >= 1 and private.in_grace(uid) then raise exception 'in_grace' using errcode = 'P0001'; end if;
    if (select count(*) from public.land_plots where claimed_by = uid and created_at > now() - interval '1 hour') >= private.pm_num('land.claim_hour')
       or (select count(*) from public.land_plots where claimed_by = uid and created_at > now() - interval '1 day') >= private.pm_num('land.claim_day') then
      raise exception 'rate_limited' using errcode = 'P0001';
    end if;
    perform private.land_lock(p_country);
    perform private.land_expire(p_country);
    select * into c from public.land_countries where code = p_country;
    total := private.land_total(c.area_km2);
    if p_m2 > total - c.taken_m2 then raise exception 'no_land_left' using errcode = 'P0001', detail = greatest(0, total - c.taken_m2)::text; end if;
    factor := private.land_factor(total, c.taken_m2);
    insert into public.land_plots (owner_id, claimed_by, claim_key, country_code, city, district, m2, source, status, price_factor, expires_at)
      values (uid, uid, p_key, p_country, p_city, p_district, p_m2, 'state', 'held', factor,
              now() + make_interval(mins => private.pm_num('land.hold_minutes')::int))
      returning * into p;
  end if;
  select * into c from public.land_countries where code = p_country;
  return private.land_plot_json(p) || jsonb_build_object('status', case when p.owner_id <> uid then 'transferred' else p.status end,
    'duplicate', repeated, 'leftM2', greatest(0, private.land_total(c.area_km2) - c.taken_m2));
end $$;

create function public.land_confirm(p_plot uuid, p_item_id bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.land_countries; p public.land_plots;
begin
  if p_plot is null or p_item_id is null or p_item_id not between 0 and 999999999999 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.land_user_lock(uid);
  select * into p from public.land_plots where id = p_plot and owner_id = uid;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  c := private.land_lock(p.country_code);
  perform private.land_expire(p.country_code);
  select * into p from public.land_plots where id = p_plot for update;
  if p.status = 'owned' then
    if p.asset_kind = 'plot' and p.item_id = p_item_id then return private.land_plot_json(p) || jsonb_build_object('duplicate', true); end if;
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  if p.status = 'released' then raise exception 'land_hold_released' using errcode = 'P0001'; end if;
  if p.status = 'expired' then
    select * into c from public.land_countries where code = p.country_code;
    if p.m2 > private.land_total(c.area_km2) - c.taken_m2 then raise exception 'land_hold_expired' using errcode = 'P0001'; end if;
  end if;
  update public.land_plots set status = 'released', updated_at = now()
   where owner_id = uid and status = 'owned' and asset_kind = 'plot' and item_id = p_item_id;
  update public.land_plots set status = 'owned', expires_at = null, asset_kind = 'plot', item_id = p_item_id, updated_at = now()
   where id = p.id returning * into p;
  return private.land_plot_json(p) || jsonb_build_object('duplicate', false);
end $$;

create function public.land_release(p_plot uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.land_plots;
begin
  perform private.land_user_lock(uid);
  select * into p from public.land_plots where id = p_plot and owner_id = uid;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  perform private.land_lock(p.country_code);
  select * into p from public.land_plots where id = p_plot for update;
  if p.status = 'owned' then raise exception 'land_owned' using errcode = 'P0001'; end if;
  if p.status <> 'released' then
    update public.land_plots set status = 'released', expires_at = null, updated_at = now() where id = p.id returning * into p;
  end if;
  return private.land_plot_json(p);
end $$;

create function public.land_relink(p_kind text, p_item_id bigint, p_new_kind text, p_new_item_id bigint) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.land_plots;
begin
  if p_kind is null or p_kind not in ('plot', 'building') or p_new_kind is null or p_new_kind not in ('plot', 'building')
     or p_item_id is null or p_item_id not between 0 and 999999999999 or p_new_item_id is null or p_new_item_id not between 0 and 999999999999 then
    raise exception 'invalid_request' using errcode = 'P0001';
  end if;
  perform private.land_user_lock(uid);
  select * into p from public.land_plots where owner_id = uid and status = 'owned' and asset_kind = p_kind and item_id = p_item_id;
  if not found then
    return jsonb_build_object('linked', exists (select 1 from public.land_plots where owner_id = uid and status = 'owned' and asset_kind = p_new_kind and item_id = p_new_item_id));
  end if;
  if p_kind = p_new_kind and p_item_id = p_new_item_id then return jsonb_build_object('linked', true); end if;
  if exists (select 1 from public.player_market_listings l where l.seller_id = uid and l.status = 'live' and l.asset_keys && array[p_kind || ':' || p_item_id]) then
    raise exception 'land_listed' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.land_plots where owner_id = uid and status = 'owned' and asset_kind = p_new_kind and item_id = p_new_item_id) then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;
  update public.land_plots set asset_kind = p_new_kind, item_id = p_new_item_id, updated_at = now() where id = p.id;
  return jsonb_build_object('linked', true);
end $$;

create function public.land_give_back(p_kind text, p_item_id bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.land_plots;
begin
  perform private.land_user_lock(uid);
  select * into p from public.land_plots where owner_id = uid and status = 'owned' and asset_kind = p_kind and item_id = p_item_id;
  if not found then return jsonb_build_object('released', false, 'm2', 0); end if;
  if exists (select 1 from public.player_market_listings l where l.seller_id = uid and l.status = 'live' and l.asset_keys && array[p_kind || ':' || p_item_id]) then
    raise exception 'land_listed' using errcode = 'P0001';
  end if;
  perform private.land_lock(p.country_code);
  update public.land_plots set status = 'released', updated_at = now() where id = p.id;
  return jsonb_build_object('released', true, 'm2', p.m2);
end $$;

create function public.land_register(p_plots jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done public.land_registrations; e jsonb; size int; used bigint := 0; n int := 0; skipped int := 0;
  cap numeric := private.pm_num('land.register_cap_m2'); top numeric := private.pm_num('land.max_m2');
begin
  perform private.land_user_lock(uid);
  select * into done from public.land_registrations where owner_id = uid;
  if found then return jsonb_build_object('accepted', done.accepted, 'acceptedM2', done.accepted_m2, 'skipped', done.skipped, 'duplicate', true); end if;
  if p_plots is null or jsonb_typeof(p_plots) <> 'array' or jsonb_array_length(p_plots) > 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if (select extract(epoch from created_at) from public.profiles where id = uid) > private.pm_num('land.register_before') then
    raise exception 'land_register_closed' using errcode = 'P0001';
  end if;
  if jsonb_array_length(p_plots) = 0 then return jsonb_build_object('accepted', 0, 'acceptedM2', 0, 'skipped', 0, 'duplicate', false); end if;
  for e in select value from jsonb_array_elements(p_plots) loop
    if jsonb_typeof(e) <> 'object' or coalesce(e ->> 'kind', '') not in ('plot', 'building')
       or jsonb_typeof(e -> 'id') is distinct from 'number' or coalesce(e ->> 'id', '') !~ '^[0-9]{1,12}$'
       or jsonb_typeof(e -> 'm2') is distinct from 'number' or not (e ->> 'm2')::numeric > 0
       or coalesce(char_length(e ->> 'city'), 0) not between 1 and 64 or coalesce(char_length(e ->> 'district'), 0) not between 1 and 64
       or not exists (select 1 from public.land_countries where code = e ->> 'country') then
      raise exception 'invalid_request' using errcode = 'P0001';
    end if;
  end loop;
  perform 1 from public.land_countries where code in (select x ->> 'country' from jsonb_array_elements(p_plots) x) order by code for update;
  for e in select value from jsonb_array_elements(p_plots) with ordinality o (value, i) order by i loop
    if (e ->> 'm2')::numeric > top or used + ceil((e ->> 'm2')::numeric) > cap
       or exists (select 1 from public.land_plots where owner_id = uid and status = 'owned' and asset_kind = e ->> 'kind' and item_id = (e ->> 'id')::bigint) then
      skipped := skipped + 1;
      continue;
    end if;
    size := ceil((e ->> 'm2')::numeric)::int;
    insert into public.land_plots (owner_id, country_code, city, district, m2, source, status, asset_kind, item_id)
      values (uid, e ->> 'country', e ->> 'city', e ->> 'district', size, 'saved', 'owned', e ->> 'kind', (e ->> 'id')::bigint);
    used := used + size;
    n := n + 1;
  end loop;
  insert into public.land_registrations (owner_id, accepted, accepted_m2, skipped) values (uid, n, used, skipped);
  return jsonb_build_object('accepted', n, 'acceptedM2', used, 'skipped', skipped, 'duplicate', false);
end $$;

create function public.land_mine() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.land_expire_all();
  return jsonb_build_object(
    'registered', exists (select 1 from public.land_registrations where owner_id = uid),
    'plots', (select coalesce(jsonb_agg(private.land_plot_json(p) order by p.created_at, p.id), '[]'::jsonb)
                from public.land_plots p where p.owner_id = uid and p.status in ('held', 'owned')));
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('land_read', 60, 5000, false, false), ('land_mine', 30, 2000, false, false), ('land_claim', 10, 100, false, false),
  ('land_confirm', 20, 300, false, false), ('land_release', 20, 300, false, false), ('land_relink', 30, 1000, false, false),
  ('land_give_back', 30, 1000, false, false), ('land_register', 5, 20, false, false)
on conflict (rpc) do nothing;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'friendRace',$a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'land', private.acct_rows('select * from public.land_plots where owner_id = $1', uid), $a$ || marker);
end $$;

revoke all on function private.land_count(), private.land_total(numeric), private.land_factor(bigint, bigint), private.land_country_json(public.land_countries),
  private.land_lock(text), private.land_expire(text), private.land_expire_all(text), private.land_user_lock(uuid), private.land_plot_json(public.land_plots),
  private.land_move(uuid, uuid, text, bigint, bigint), private.holding_move_asset(uuid, uuid, text, bigint, uuid) from public, anon, authenticated;
revoke execute on function public.land_read(text), public.land_claim(uuid, text, text, text, int), public.land_confirm(uuid, bigint), public.land_release(uuid),
  public.land_relink(text, bigint, text, bigint), public.land_give_back(text, bigint), public.land_register(jsonb), public.land_mine() from public, anon, authenticated;
grant execute on function public.land_read(text), public.land_claim(uuid, text, text, text, int), public.land_confirm(uuid, bigint), public.land_release(uuid),
  public.land_relink(text, bigint, text, bigint), public.land_give_back(text, bigint), public.land_register(jsonb), public.land_mine() to authenticated;
