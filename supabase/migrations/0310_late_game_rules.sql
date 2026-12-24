create table private.late_rules (key text primary key, value bigint not null);
insert into private.late_rules (key, value) values
  ('new.days', 60), ('new.level', 10), ('new.resaleDays', 90), ('new.places', 1),
  ('lm.stageDays', 7), ('lm.windowDays', 14), ('lm.freezeDays', 7), ('lm.takeoverDays', 60), ('lm.largeCompanies', 10),
  ('lm.materialPercent', 50), ('lm.largePercent', 60), ('lm.newPercent', 10), ('lm.onePercent', 50),
  ('lm.stadium.price', 12500000000), ('lm.stadium.stages', 6), ('lm.stadium.upkeep', 8000000),
  ('lm.bridge.price', 18000000000), ('lm.bridge.stages', 8), ('lm.bridge.upkeep', 10000000),
  ('lm.airport.price', 90000000000), ('lm.airport.stages', 12), ('lm.airport.upkeep', 45000000),
  ('ev.hostDays', 28), ('ev.cityWeek', 3), ('ev.openDays', 2), ('ev.stadiumAbove', 20), ('ev.minDays', 3), ('ev.maxDays', 28),
  ('ev.tradeFair.cost', 2000000), ('ev.tradeFair.stands', 40), ('ev.raceDay.cost', 5000000), ('ev.raceDay.stands', 30), ('ev.gala.cost', 3000000), ('ev.gala.stands', 20),
  ('sp.min', 10000), ('sp.max', 5000000), ('sp.pairMonth', 5000000), ('sp.receiveMonth', 20000000), ('sp.newReceiveMonth', 2000000), ('sp.returnDays', 30),
  ('help.sponsor', 10), ('help.stand', 15), ('help.buy', 5), ('help.buyMin', 1000), ('help.pairMonth', 30), ('help.windowDays', 30);

create table private.late_requests (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  key uuid not null,
  action text not null,
  args jsonb not null,
  result jsonb not null,
  created_at timestamptz not null default now(),
  primary key (owner_id, key)
);
alter table private.late_rules enable row level security;
alter table private.late_requests enable row level security;

create function private.late_num(k text) returns bigint language sql stable security definer set search_path = '' as $$
  select value from private.late_rules where key = k;
$$;

create function private.late_fake(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_computer(uid) or coalesce((select p.is_bot from public.profiles p where p.id = uid), false);
$$;

create function private.is_new_player(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select p.level < private.late_num('new.level') and p.game_week * 7 < private.late_num('new.days')
      and p.created_at > now() - make_interval(days => private.late_num('new.days')::int)
    from public.profiles p where p.id = uid and not private.late_fake(uid)), false);
$$;

create function private.late_replay(uid uuid, p_key uuid, p_action text, p_args jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r private.late_requests;
begin
  if p_key is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('late:' || uid::text, 0));
  select * into r from private.late_requests where owner_id = uid and key = p_key;
  if not found then return null; end if;
  if r.action <> p_action or r.args <> p_args then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  return r.result || jsonb_build_object('duplicate', true);
end $$;

create function private.late_remember(uid uuid, p_key uuid, p_action text, p_args jsonb, p_result jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  insert into private.late_requests (owner_id, key, action, args, result) values (uid, p_key, p_action, p_args, p_result);
  return p_result || jsonb_build_object('duplicate', false);
end $$;

create function private.late_money(uid uuid, amount bigint, kind text, ref text, label text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if amount = 0 or private.late_fake(uid) then return; end if;
  if amount < 0 and not private.wallet_can_pay(uid, -amount, 'NOK') then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.settle(uid, amount, private.wallet_currency(uid), kind, ref, label, jsonb_build_object('gameMoney', amount));
end $$;

create function private.late_starter_guard() returns trigger language plpgsql security definer set search_path = '' as $$
declare moved boolean := tg_op = 'INSERT';
begin
  if not exists (select 1 from public.city_places p where p.id = new.place_id and p.starter) then return new; end if;
  if tg_op = 'UPDATE' then
    moved := new.owner_id <> old.owner_id;
    if old.source <> 'saved' and old.since > now() - make_interval(days => private.late_num('new.resaleDays')::int)
       and (moved or (new.ask_price is not null and old.ask_price is null)) then
      raise exception 'starter_locked' using errcode = 'P0001';
    end if;
  end if;
  if not moved or new.source = 'saved' or private.late_fake(new.owner_id) then return new; end if;
  perform pg_advisory_xact_lock(hashtextextended('late-starter:' || new.owner_id::text, 0));
  if not private.is_new_player(new.owner_id) then raise exception 'starter_only' using errcode = 'P0001'; end if;
  if (select count(*) from public.city_holds h join public.city_places p on p.id = h.place_id
       where h.owner_id = new.owner_id and p.starter and h.source <> 'saved' and h.place_id <> new.place_id) >= private.late_num('new.places') then
    raise exception 'starter_limit' using errcode = 'P0001';
  end if;
  return new;
end $$;

create trigger city_holds_starter before insert or update of owner_id, ask_price on public.city_holds
  for each row execute function private.late_starter_guard();

revoke all on function private.late_num(text), private.late_fake(uuid), private.is_new_player(uuid), private.late_replay(uuid, uuid, text, jsonb),
  private.late_remember(uuid, uuid, text, jsonb, jsonb), private.late_money(uuid, bigint, text, text, text), private.late_starter_guard() from public, anon, authenticated;
