alter table public.player_holdings add column trade_id uuid, add column acquired_at timestamptz not null default now();
create index player_holdings_trade on public.player_holdings (trade_id) where trade_id is not null;
alter table public.player_accounts add column grace_changed_at timestamptz not null default now();

create sequence private.holding_ids start 1000000000 maxvalue 999999999999;
revoke all on sequence private.holding_ids from public, anon, authenticated;

create table public.holding_registrations (
  id bigint generated always as identity primary key,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null,
  value_nok numeric(24, 2) not null check (value_nok >= 0),
  created_at timestamptz not null default now()
);
create index holding_registrations_owner on public.holding_registrations (owner_id, created_at desc);
alter table public.holding_registrations enable row level security;
revoke all on public.holding_registrations from anon, authenticated;

create table public.holding_retired (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null,
  item_id bigint not null,
  retired_at timestamptz not null default now(),
  primary key (owner_id, kind, item_id)
);
alter table public.holding_retired enable row level security;
revoke all on public.holding_retired from anon, authenticated;

insert into public.player_market_rules (key, value, minimum, maximum) values
  ('holdings.register_day_nok', 5000000, 0, 100000000000),
  ('holdings.register_day_share', 0.05, 0, 1),
  ('holdings.item_max_nok', 5000000000, 1, 1000000000000),
  ('week.max_jump', 1040, 1, 100000),
  ('grace.exit_hours', 24, 0, 168),
  ('level.xp_trade', 60, 0, 1000),
  ('level.xp_day', 25, 0, 1000),
  ('level.xp_decade', 300, 0, 10000)
on conflict (key) do nothing;

create function private.register_room_nok(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select greatest(0, private.pm_num('holdings.register_day_nok') + private.pm_num('holdings.register_day_share') * greatest(0, private.server_net_worth_nok(uid))
    - coalesce((select sum(r.value_nok) from public.holding_registrations r where r.owner_id = uid and r.created_at > now() - interval '24 hours'), 0));
$$;

create function private.server_trade_count(uid uuid) returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.player_market_trades t
   where (t.seller_id = uid and t.buyer_id is not null and (private.is_computer(t.buyer_id) or not private.linked(uid, t.buyer_id)))
      or (t.buyer_id = uid and t.seller_id is not null and (private.is_computer(t.seller_id) or not private.linked(uid, t.seller_id)));
$$;

create function private.server_level(uid uuid) returns int language plpgsql stable security definer set search_path = '' as $$
declare created timestamptz; days numeric; xp numeric; nw numeric;
begin
  select p.created_at into created from public.profiles p where p.id = uid;
  if created is null then return 1; end if;
  days := least(3650, greatest(0, extract(epoch from now() - created) / 86400));
  nw := greatest(0, private.server_net_worth_nok(uid));
  xp := private.pm_num('level.xp_trade') * private.server_trade_count(uid) + private.pm_num('level.xp_day') * floor(days)
      + private.pm_num('level.xp_decade') * floor(log(1 + nw / 10000));
  return least(100, greatest(1, floor((1 + sqrt(1 + 4 * xp / 25)) / 2)::int));
end $$;

create function private.refresh_level(uid uuid) returns int language plpgsql security definer set search_path = '' as $$
declare lv int := private.server_level(uid);
begin
  update public.profiles set level = lv where id = uid and level is distinct from lv and not is_bot and not private.is_computer(id);
  return lv;
end $$;

create function private.holding_take_stock(uid uuid, g text, qty bigint) returns void language plpgsql security definer set search_path = '' as $$
declare h public.player_holdings; need bigint := qty; take bigint;
begin
  for h in select * from public.player_holdings where owner_id = uid and kind = 'stockLot' and good = g and quantity > 0 order by item_id for update loop
    exit when need <= 0;
    take := least(need, h.quantity);
    if take = h.quantity then delete from public.player_holdings where owner_id = h.owner_id and kind = h.kind and item_id = h.item_id;
    else update public.player_holdings set value = round(value * (quantity - take) / quantity, 2), quantity = quantity - take where owner_id = h.owner_id and kind = h.kind and item_id = h.item_id;
    end if;
    need := need - take;
  end loop;
  if need > 0 then raise exception 'not_held' using errcode = 'P0001'; end if;
end $$;

create function private.holding_give_stock(uid uuid, g text, qty bigint, val numeric, trade uuid) returns bigint language plpgsql security definer set search_path = '' as $$
declare id bigint;
begin
  id := nextval('private.holding_ids');
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value, trade_id)
    values (uid, 'stockLot', id, g, least(qty, 1000000000), least(round(val, 2), 1000000000000), trade);
  return id;
end $$;

create function private.holding_move_asset(from_uid uuid, to_uid uuid, k text, old_id bigint, trade uuid) returns bigint language plpgsql security definer set search_path = '' as $$
declare h public.player_holdings; id bigint;
begin
  delete from public.player_holdings where owner_id = from_uid and kind = k and item_id = old_id returning * into h;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  insert into public.holding_retired (owner_id, kind, item_id) values (from_uid, k, old_id) on conflict do nothing;
  if to_uid is null then return null; end if;
  id := nextval('private.holding_ids');
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value, trade_id) values (to_uid, k, id, 1, h.value, trade);
  return id;
end $$;

create function private.holdings_register(uid uuid, items jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare e jsonb; k text; iid bigint; g text; qty numeric; val numeric; cur text; fx numeric; room numeric; vnok numeric; floor_nok numeric; accepted int := 0; rejected int := 0;
        item_cap numeric := private.pm_num('holdings.item_max_nok');
begin
  cur := coalesce((select p.currency from public.player_accounts p where p.owner_id = uid), private.wallet_currency(uid));
  fx := private.market_fx(cur);
  room := private.register_room_nok(uid);
  for e in select * from jsonb_array_elements(items) loop
    k := e ->> 'kind';
    iid := (e ->> 'id')::numeric::bigint;
    g := case when k = 'stockLot' then e ->> 'good' end;
    qty := coalesce((e ->> 'quantity')::numeric, 1);
    val := coalesce((e ->> 'value')::numeric, 0);
    vnok := val * fx;
    if k = 'stockLot' then
      floor_nok := (select min(b.price) from public.player_market_base_prices b where b.subject = 'good:' || g);
      if floor_nok is null then rejected := rejected + 1; continue; end if;
      vnok := greatest(vnok, floor_nok * qty);
    end if;
    if vnok > item_cap or vnok > room or qty < 1 or exists (select 1 from public.player_holdings h where h.owner_id = uid and h.kind = k and h.item_id = iid)
       or exists (select 1 from public.holding_retired r where r.owner_id = uid and r.kind = k and r.item_id = iid) then
      rejected := rejected + 1;
      continue;
    end if;
    insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (uid, k, iid, g, qty::int, round(val, 2));
    insert into public.holding_registrations (owner_id, kind, value_nok) values (uid, k, vnok);
    room := room - vnok;
    accepted := accepted + 1;
  end loop;
  return jsonb_build_object('accepted', accepted, 'rejected', rejected);
end $$;

create function private.holdings_reconcile(uid uuid, items jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare e jsonb; k text; iid bigint; g text; val numeric; h public.player_holdings; fresh jsonb := '[]'::jsonb; n_removed int := 0;
        phone_total numeric; server_total numeric; listed numeric; pending numeric; allowed numeric; goods text[]; reg jsonb;
begin
  update public.player_holdings x set trade_id = null
   where x.owner_id = uid and x.trade_id is not null
     and exists (select 1 from public.settlements s where s.recipient_id = uid and s.ref = x.trade_id::text || ':buy' and s.claimed_at is not null);
  for e in select * from jsonb_array_elements(items) loop
    k := e ->> 'kind';
    continue when k = 'stockLot';
    iid := (e ->> 'id')::numeric::bigint;
    val := coalesce((e ->> 'value')::numeric, 0);
    select * into h from public.player_holdings where owner_id = uid and kind = k and item_id = iid;
    if found then
      if val < h.value then update public.player_holdings set value = round(val, 2) where owner_id = uid and kind = k and item_id = iid; end if;
    else
      fresh := fresh || jsonb_build_array(e);
    end if;
  end loop;
  for h in select * from public.player_holdings x where x.owner_id = uid and x.kind <> 'stockLot' and x.trade_id is null loop
    continue when exists (select 1 from jsonb_array_elements(items) y where y ->> 'kind' = h.kind and (y ->> 'id')::numeric::bigint = h.item_id);
    continue when exists (select 1 from public.player_market_listings l where l.seller_id = uid and l.status = 'live' and l.asset_keys && array[h.kind || ':' || h.item_id]);
    delete from public.player_holdings where owner_id = uid and kind = h.kind and item_id = h.item_id;
    insert into public.holding_retired (owner_id, kind, item_id) values (uid, h.kind, h.item_id) on conflict do nothing;
    n_removed := n_removed + 1;
  end loop;
  select coalesce(array_agg(distinct x.g), '{}') into goods from (
    select e2 ->> 'good' as g from jsonb_array_elements(items) e2 where e2 ->> 'kind' = 'stockLot'
    union select h2.good from public.player_holdings h2 where h2.owner_id = uid and h2.kind = 'stockLot') x where x.g is not null;
  foreach g in array goods loop
    select coalesce(sum((y ->> 'quantity')::numeric), 0) into phone_total from jsonb_array_elements(items) y where y ->> 'kind' = 'stockLot' and y ->> 'good' = g;
    select coalesce(sum(quantity), 0) into server_total from public.player_holdings where owner_id = uid and kind = 'stockLot' and good = g;
    select coalesce(sum(quantity), 0) into pending from public.player_holdings where owner_id = uid and kind = 'stockLot' and good = g and trade_id is not null;
    select coalesce(sum(l.quantity), 0) into listed from public.player_market_listings l where l.seller_id = uid and l.status = 'live' and l.kind = 'goods' and l.good = g;
    allowed := phone_total + listed + pending;
    if allowed < server_total then
      perform private.holding_take_stock(uid, g, (server_total - allowed)::bigint);
    elsif allowed > server_total then
      val := coalesce((select sum((y ->> 'value')::numeric) / nullif(sum((y ->> 'quantity')::numeric), 0) from jsonb_array_elements(items) y where y ->> 'kind' = 'stockLot' and y ->> 'good' = g), 0);
      fresh := fresh || jsonb_build_array(jsonb_build_object('kind', 'stockLot', 'id', nextval('private.holding_ids'), 'good', g, 'quantity', allowed - server_total, 'value', round(val * (allowed - server_total), 2)));
    end if;
  end loop;
  reg := case when jsonb_array_length(fresh) > 0 then private.holdings_register(uid, fresh) else jsonb_build_object('accepted', 0, 'rejected', 0) end;
  return reg || jsonb_build_object('removed', n_removed);
end $$;

create function private.pa_validate_holdings(p_holdings jsonb) returns void language plpgsql immutable set search_path = '' as $$
declare e jsonb; k text; seen text[] := '{}'; key text; g text;
begin
  for e in select * from jsonb_array_elements(p_holdings) loop
    if jsonb_typeof(e) <> 'object' or jsonb_typeof(e -> 'kind') is distinct from 'string' then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    k := e ->> 'kind';
    if k not in ('plot', 'building', 'equipment', 'vehicle', 'stockLot', 'employmentContract') then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    perform private.pa_number(e, 'id', 0, 999999999999);
    key := k || ':' || (e ->> 'id')::numeric::bigint::text;
    if key = any (seen) then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    seen := seen || key;
    g := case when k = 'stockLot' then e ->> 'good' end;
    if k = 'stockLot' and (g is null or g !~ '^[A-Za-z0-9_.:-]{1,64}$') then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    perform private.pa_number(e, 'value', 0, 1000000000000, 0);
    perform private.pa_number(e, 'quantity', 0, 1000000000, 1);
  end loop;
end $$;

create or replace function public.sync_player_account(p_account jsonb, p_holdings jsonb default '[]'::jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cur public.player_accounts; wk int; w uuid; wa public.money_accounts; claimed_grace int; new_grace int; reg jsonb; nw numeric; lv int;
begin
  if p_account is null or jsonb_typeof(p_account) <> 'object' then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  if jsonb_typeof(p_account -> 'currency') is distinct from 'string' or (p_account ->> 'currency') !~ '^[A-Z]{3}$' then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  if p_holdings is null or jsonb_typeof(p_holdings) <> 'array' or jsonb_array_length(p_holdings) > 3000 then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  perform private.pa_validate_holdings(p_holdings);
  wk := private.pa_number(p_account, 'gameWeek', 0, 100000)::int;
  claimed_grace := private.pa_number(p_account, 'graceWeek', 0, 4, 0)::int;
  perform private.pa_number(p_account, 'cash', -1000000000000, 10000000000000);
  perform private.pa_number(p_account, 'netWorth', -1000000000000, 10000000000000);
  perform pg_advisory_xact_lock(hashtextextended('sync_player_account:' || uid::text, 0));
  w := private.money_wallet(uid);
  select * into wa from public.money_accounts where id = w;
  select * into cur from public.player_accounts where owner_id = uid for update;
  if not found then
    insert into public.player_accounts (owner_id, currency, cash, net_worth, grace_week, game_week, updated_at) values (uid, wa.currency, wa.balance, wa.balance, claimed_grace, 0, now()) returning * into cur;
  end if;
  if wk < cur.game_week then return jsonb_build_object('accepted', false, 'stale', true); end if;
  if wk - cur.game_week > private.pm_num('week.max_jump') then raise exception 'implausible_week' using errcode = 'P0001'; end if;
  new_grace := case
    when claimed_grace >= cur.grace_week then claimed_grace
    when now() - cur.grace_changed_at >= make_interval(hours => private.pm_num('grace.exit_hours')::int) then greatest(claimed_grace, cur.grace_week - 1)
    else cur.grace_week end;
  reg := private.holdings_reconcile(uid, p_holdings);
  nw := (wa.balance * private.market_fx(wa.currency) + private.holdings_value_nok(uid)) / private.market_fx(wa.currency);
  update public.player_accounts set currency = wa.currency, cash = wa.balance, net_worth = round(nw, 2),
      loan_total = round(private.pa_number(p_account, 'loanTotal', 0, 10000000000000, 0), 2), loan_count = private.pa_number(p_account, 'loanCount', 0, 500, 0)::int,
      tax_owed = round(private.pa_number(p_account, 'taxOwed', 0, 10000000000000, 0), 2), wage_shortfall = round(private.pa_number(p_account, 'wageShortfall', 0, 10000000000000, 0), 2),
      grace_week = new_grace, game_week = wk,
      grace_changed_at = case when new_grace <> cur.grace_week then now() else cur.grace_changed_at end,
      updated_at = now()
   where owner_id = uid;
  lv := private.refresh_level(uid);
  return jsonb_build_object('accepted', true, 'stale', false, 'cash', wa.balance, 'currency', wa.currency, 'netWorth', round(nw, 2), 'level', lv, 'holdings', reg);
end $$;

revoke all on function private.pa_validate_holdings(jsonb), private.register_room_nok(uuid), private.server_trade_count(uuid), private.server_level(uuid), private.refresh_level(uuid),
  private.holding_take_stock(uuid, text, bigint), private.holding_give_stock(uuid, text, bigint, numeric, uuid), private.holding_move_asset(uuid, uuid, text, bigint, uuid),
  private.holdings_register(uuid, jsonb), private.holdings_reconcile(uuid, jsonb) from public, anon, authenticated;
