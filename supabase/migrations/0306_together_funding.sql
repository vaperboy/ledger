create table private.funding_kinds (
  kind text primary key,
  label text not null,
  target bigint not null check (target > 0),
  min_pledge bigint not null check (min_pledge > 0),
  open_days int not null check (open_days > 0),
  work_days int not null check (work_days > 0),
  on_place boolean not null default false,
  owned boolean not null default false
);
insert into private.funding_kinds (kind, label, target, min_pledge, open_days, work_days, on_place) values
  ('theatre', 'Old theatre', 25000000, 10000, 182, 56, true),
  ('station', 'Old station', 60000000, 10000, 182, 56, true),
  ('mill', 'Old mill', 12000000, 10000, 182, 56, true);

create table private.city_funding (
  id uuid primary key default gen_random_uuid(),
  country_code text not null,
  city_id text not null,
  kind text not null references private.funding_kinds (kind),
  place_id text references public.city_places (id) on delete cascade,
  target bigint not null check (target > 0),
  status text not null default 'open' check (status in ('open', 'funded', 'cancelled', 'expired')),
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  funded_at timestamptz,
  ready_at timestamptz,
  owned boolean not null default false,
  owner_id uuid references public.profiles (id) on delete set null,
  venture_id uuid references private.city_ventures (id) on delete set null,
  audience text not null default 'open' check (audience in ('open', 'friends'))
);
create unique index city_funding_live on private.city_funding (country_code, city_id, kind) where status in ('open', 'funded') and not owned;
create unique index city_funding_venture on private.city_funding (venture_id) where status in ('open', 'funded');
create index city_funding_venture_all on private.city_funding (venture_id);
create index city_funding_owner on private.city_funding (owner_id);
create index city_funding_kind on private.city_funding (kind);
create index city_funding_place on private.city_funding (place_id);
create table private.city_pledges (
  id bigint generated always as identity primary key,
  funding_id uuid not null references private.city_funding (id) on delete cascade,
  funder_id uuid references public.profiles (id) on delete cascade,
  amount bigint not null check (amount > 0),
  at timestamptz not null default now(),
  refunded_at timestamptz
);
create index city_pledges_funding on private.city_pledges (funding_id);
create index city_pledges_funder on private.city_pledges (funder_id);
alter table private.funding_kinds enable row level security;
alter table private.city_funding enable row level security;
alter table private.city_pledges enable row level security;
revoke all on private.funding_kinds, private.city_funding, private.city_pledges from public, anon, authenticated;

create function private.funding_raised(p_id uuid) returns bigint language sql stable security definer set search_path = '' as $$
  select coalesce(sum(amount), 0)::bigint from private.city_pledges where funding_id = p_id and refunded_at is null;
$$;

create function private.funding_terms(cc text, p_city text, k private.funding_kinds, out target bigint, out place_id text) language plpgsql stable security definer set search_path = '' as $$
begin
  if not k.on_place then target := k.target; return; end if;
  select k.target + p.base_price, p.id into target, place_id from private.city_landmarks l join public.city_places p on p.id = l.place_id
   where l.country_code = cc and l.city_id = p_city and l.kind = k.kind;
end $$;

create function private.funding_refund(p_id uuid, p_status text, p_funder uuid default null) returns bigint language plpgsql security definer set search_path = '' as $$
declare f private.city_funding; r record; total bigint := 0; label text;
begin
  select * into f from private.city_funding where id = p_id for update;
  if not found or f.status <> 'open' then return 0; end if;
  select k.label into label from private.funding_kinds k where k.kind = f.kind;
  for r in select funder_id, sum(amount)::bigint as amount from private.city_pledges
            where funding_id = f.id and refunded_at is null and (p_funder is null or funder_id = p_funder) group by funder_id order by funder_id loop
    total := total + r.amount;
    if r.funder_id is null then
      perform private.treasury_post(f.country_code, r.amount, 'funding_state_back', f.id::text);
    elsif private.together_alive(r.funder_id) then
      perform private.city_note(r.funder_id, r.amount, 'property_release', 'Your pledge is back', label || '.', f.place_id,
        jsonb_build_object('tone', 'n', 'fundingID', f.id, 'amount', r.amount));
    end if;
  end loop;
  update private.city_pledges g set refunded_at = now() where g.funding_id = f.id and g.refunded_at is null and (p_funder is null or g.funder_id = p_funder)
     and (g.funder_id is null or exists (select 1 from public.profiles u where u.id = g.funder_id));
  if p_status is not null then
    update private.city_funding x set status = p_status, owner_id = (select u.id from public.profiles u where u.id = x.owner_id) where x.id = f.id;
  end if;
  return total;
end $$;

create function private.funding_json(uid uuid, f private.city_funding, k private.funding_kinds) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('id', f.id, 'kind', f.kind, 'label', k.label, 'placeID', f.place_id, 'target', f.target, 'minPledge', k.min_pledge,
    'raised', private.funding_raised(f.id), 'status', f.status, 'expiresAt', extract(epoch from f.expires_at), 'readyAt', extract(epoch from f.ready_at),
    'owned', f.owned, 'owner', private.display_name(f.owner_id), 'mine', coalesce(f.owner_id = uid, false), 'audience', f.audience, 'ventureID', f.venture_id,
    'stateShare', (select coalesce(sum(amount), 0) from private.city_pledges where funding_id = f.id and refunded_at is null and funder_id is null),
    'funders', (select coalesce(jsonb_agg(jsonb_build_object('name', private.display_name(x.funder_id), 'amount', x.amount, 'mine', coalesce(x.funder_id = uid, false), 'state', x.funder_id is null)
          order by x.amount desc, x.first), '[]'::jsonb)
      from (select funder_id, sum(amount)::bigint as amount, min(id) as first from private.city_pledges where funding_id = f.id and refunded_at is null group by funder_id) x));
$$;

create function private.funding_may_join(uid uuid, f private.city_funding) returns boolean language sql stable security definer set search_path = '' as $$
  select not f.owned or f.owner_id = uid or (not private.is_blocked_between(uid, f.owner_id) and (f.audience = 'open' or private.are_friends(uid, f.owner_id)));
$$;

create function private.funding_expire() returns void language plpgsql security definer set search_path = '' as $$
declare r record; l private.city_landmarks; p public.city_places;
begin
  for r in select id from private.city_funding where status = 'open' and expires_at <= now() loop
    perform private.funding_refund(r.id, 'expired');
  end loop;
  for l in select * from private.city_landmarks where ready_at <= now() and opened_at is null for update skip locked loop
    select * into p from public.city_places where id = l.place_id;
    update public.city_places set footfall = footfall * (100 + private.city_num('restoreFootfallPercent')::int) / 100
     where country_code = p.country_code and city_id = p.city_id and area = p.area and block = p.block and id <> p.id;
    update private.city_landmarks set opened_at = now() where place_id = l.place_id;
    perform private.together_event(p.id, 'restored', null);
    perform private.push_city(p.country_code, p.city_id, 'place', p.id);
  end loop;
end $$;

create function private.funding_complete(p_id uuid) returns private.city_funding language plpgsql security definer set search_path = '' as $$
declare f private.city_funding; k private.funding_kinds;
begin
  select * into f from private.city_funding where id = p_id for update;
  select * into k from private.funding_kinds where kind = f.kind;
  update private.city_funding set status = 'funded', funded_at = now(), ready_at = now() + private.game_days(k.work_days) where id = f.id returning * into f;
  if not f.owned then perform private.treasury_post(f.country_code, f.target, 'funding_works', f.id::text); end if;
  return f;
end $$;

create function public.funding_read(p_country text, p_city text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); k private.funding_kinds; f private.city_funding; t record; out jsonb := '[]'::jsonb; state bigint;
begin
  perform private.city_require_open(p_country, p_city);
  perform private.together_specials(p_country, p_city);
  perform private.funding_expire();
  for k in select * from private.funding_kinds where not owned order by kind loop
    select * into f from private.city_funding where country_code = p_country and city_id = p_city and kind = k.kind and status in ('open', 'funded') and not owned;
    if found then
      out := out || private.funding_json(uid, f, k);
    else
      select * into t from private.funding_terms(p_country, p_city, k);
      continue when t.target is null;
      state := t.target * private.city_num('fundingStatePercent')::int / 100;
      out := out || jsonb_build_object('id', null, 'kind', k.kind, 'label', k.label, 'placeID', t.place_id, 'target', t.target, 'minPledge', k.min_pledge,
        'raised', 0, 'status', 'none', 'expiresAt', null, 'readyAt', null, 'owned', false, 'owner', null, 'mine', false, 'audience', 'open', 'ventureID', null,
        'stateShare', state, 'funders', '[]'::jsonb);
    end if;
  end loop;
  for f in select * from private.city_funding x where x.country_code = p_country and x.city_id = p_city and x.owned
             and (x.status = 'open' or (x.status = 'funded' and (x.owner_id = uid or exists (select 1 from private.city_pledges g where g.funding_id = x.id and g.funder_id = uid))))
           order by x.created_at desc limit 40 loop
    if private.funding_may_join(uid, f) then
      select * into k from private.funding_kinds where kind = f.kind;
      out := out || private.funding_json(uid, f, k);
    end if;
  end loop;
  return out;
end $$;

create function public.funding_pledge(p_key uuid, p_country text, p_city text, p_kind text, p_amount bigint, p_funding uuid default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); k private.funding_kinds; f private.city_funding; v private.city_ventures; t record; done jsonb; remaining bigint; state bigint;
  args jsonb := jsonb_build_object('country', p_country, 'city', p_city, 'kind', p_kind, 'amount', p_amount, 'funding', p_funding);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'funding_pledge', args);
  if done is not null then return done; end if;
  if private.is_computer(uid) or exists (select 1 from public.profiles where id = uid and is_bot)
     or exists (select 1 from public.leaderboard_flags where user_id = uid and not accepted and created_at > now() - interval '30 days') then
    raise exception 'account_flagged' using errcode = 'P0001';
  end if;
  if private.pm_num('grace.block_big') >= 1 and private.in_grace(uid) then raise exception 'in_grace' using errcode = 'P0001'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.funding_expire();
  if p_funding is not null then
    select * into f from private.city_funding where id = p_funding for update;
    if not found or not private.funding_may_join(uid, f) then raise exception 'not_found' using errcode = 'P0001'; end if;
    select * into k from private.funding_kinds where kind = f.kind;
  else
    perform private.city_require_open(p_country, p_city);
    perform private.together_specials(p_country, p_city);
    select * into k from private.funding_kinds where kind = p_kind and not owned;
    if not found then raise exception 'invalid_request' using errcode = 'P0001'; end if;
    perform pg_advisory_xact_lock(hashtextextended('funding:' || p_country || '.' || p_city || '.' || p_kind, 0));
    select * into f from private.city_funding where country_code = p_country and city_id = p_city and kind = p_kind and status in ('open', 'funded') and not owned for update;
    if not found then
      select * into t from private.funding_terms(p_country, p_city, k);
      if t.target is null then raise exception 'not_found' using errcode = 'P0001'; end if;
      insert into private.city_funding (country_code, city_id, kind, place_id, target, expires_at)
        values (p_country, p_city, p_kind, t.place_id, t.target, now() + private.game_days(k.open_days)) returning * into f;
      state := f.target * private.city_num('fundingStatePercent')::int / 100;
      if state > 0 then
        insert into private.city_pledges (funding_id, funder_id, amount) values (f.id, null, state);
        perform private.treasury_post(f.country_code, -state, 'funding_state', f.id::text);
      end if;
    end if;
  end if;
  if f.status <> 'open' then raise exception 'closed' using errcode = 'P0001'; end if;
  if f.owned then
    select * into v from private.city_ventures where id = f.venture_id for update;
    if not found or v.status <> 'open' then raise exception 'closed' using errcode = 'P0001'; end if;
    if not v.builder_signed then raise exception 'builder_not_signed' using errcode = 'P0001'; end if;
    if uid = v.builder_id then raise exception 'own_listing' using errcode = 'P0001'; end if;
    if uid <> v.owner_id then perform private.sale_people(v.owner_id, uid); end if;
    if v.builder_id is not null then perform private.sale_people(v.builder_id, uid); end if;
  end if;
  remaining := f.target - private.funding_raised(f.id);
  if p_amount > remaining then raise exception 'over_target' using errcode = 'P0001', detail = remaining::text; end if;
  if p_amount < least(k.min_pledge, remaining) then raise exception 'pledge_too_small' using errcode = 'P0001', detail = least(k.min_pledge, remaining)::text; end if;
  if not private.city_can_pay(uid, p_amount) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into private.city_pledges (funding_id, funder_id, amount) values (f.id, uid, p_amount);
  perform private.city_note(uid, -p_amount, 'property_hold', 'Pledge held', k.label || '.', f.place_id, jsonb_build_object('tone', 'n', 'fundingID', f.id, 'amount', p_amount));
  if p_amount = remaining then f := private.funding_complete(f.id); end if;
  return private.city_remember(uid, p_key, 'funding_pledge', args, private.funding_json(uid, f, k));
end $$;

create function public.funding_withdraw(p_key uuid, p_funding uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); f private.city_funding; done jsonb; back bigint; args jsonb := jsonb_build_object('funding', p_funding);
begin
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'funding_withdraw', args);
  if done is not null then return done; end if;
  select * into f from private.city_funding where id = p_funding for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if f.status <> 'open' then raise exception 'binding' using errcode = 'P0001'; end if;
  back := private.funding_refund(f.id, null, uid);
  if back = 0 then raise exception 'not_found' using errcode = 'P0001'; end if;
  return private.city_remember(uid, p_key, 'funding_withdraw', args, jsonb_build_object('id', f.id, 'returned', back));
end $$;

create function private.landmark_funded() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  update private.city_landmarks set restored_at = now(), ready_at = new.ready_at where place_id = new.place_id;
  perform private.together_event(new.place_id, 'restoring', null);
  perform private.push_city(new.country_code, new.city_id, 'place', new.place_id);
  return new;
end $$;
create trigger landmark_funded after update of status on private.city_funding for each row
  when (new.status = 'funded' and new.place_id is not null and not new.owned) execute function private.landmark_funded();

insert into public.city_rules (key, value) values ('fundingStatePercent', 50) on conflict (key) do nothing;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('funding_read', 30, 2000, false, false), ('funding_pledge', 10, 100, true, true), ('funding_withdraw', 10, 100, true, true)
on conflict (rpc) do nothing;

do $$
declare ops text := pg_get_functiondef('private.money_ops()'::regprocedure); marker text := $a$'wallet_deposit', $a$;
        def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        dmarker text := $a$    else raise exception 'unknown_action' using errcode = 'P0001';
$a$;
        dadded text := $a$    when 'funding_pledge' then r := public.funding_pledge(md5(p_request)::uuid, a ->> 'country', a ->> 'city', a ->> 'kind', (a ->> 'amount')::bigint, (a ->> 'funding')::uuid);
    when 'funding_withdraw' then r := public.funding_withdraw(md5(p_request)::uuid, (a ->> 'funding')::uuid);
$a$;
begin
  if position(marker in ops) = 0 then raise exception 'money_ops has changed'; end if;
  if position(dmarker in def) = 0 then raise exception 'dispatch has changed'; end if;
  execute replace(ops, marker, $a$'funding_pledge', 'funding_withdraw', 'wallet_deposit', $a$);
  execute replace(def, dmarker, dadded || dmarker);
end $$;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'pledges', private.acct_rows('select * from private.city_pledges where funder_id = $1', uid), $a$ || marker);
end $$;

revoke all on function private.funding_raised(uuid), private.funding_terms(text, text, private.funding_kinds), private.funding_refund(uuid, text, uuid),
  private.funding_json(uuid, private.city_funding, private.funding_kinds), private.funding_may_join(uuid, private.city_funding), private.funding_complete(uuid), private.funding_expire(), private.landmark_funded() from public, anon, authenticated;
revoke execute on function public.funding_read(text, text), public.funding_pledge(uuid, text, text, text, bigint, uuid), public.funding_withdraw(uuid, uuid) from public, anon, authenticated;
grant execute on function public.funding_read(text, text), public.funding_pledge(uuid, text, text, text, bigint, uuid), public.funding_withdraw(uuid, uuid) to authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-funding', '*/10 * * * *', 'select private.funding_expire()');
  end if;
end $$;
