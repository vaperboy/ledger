create table private.town_ledger (
  id bigint generated always as identity primary key,
  user_id uuid not null references private.computer_players (user_id) on delete cascade,
  other_id uuid references public.profiles (id) on delete set null,
  kind text not null check (kind in ('allowance', 'paid', 'earned', 'rent')),
  nok numeric(18, 2) not null,
  week date not null default date_trunc('week', now() at time zone 'utc')::date,
  at timestamptz not null default now()
);
create unique index town_ledger_allowance on private.town_ledger (user_id, week) where kind = 'allowance';
create index town_ledger_other on private.town_ledger (other_id, week) where other_id is not null;
alter table private.town_ledger enable row level security;
revoke all on private.town_ledger from public, anon, authenticated;

create function private.town_fx(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select private.market_fx(m.currency) from private.computer_players c join public.player_market_countries m on m.code = c.country_code where c.user_id = uid;
$$;

create function private.town_cash(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select round(cash * private.town_fx(uid), 2) from private.computer_players where user_id = uid;
$$;

create function private.town_board(uid uuid) returns void language plpgsql security definer set search_path = '' as $$
declare c private.computer_players; worth numeric; trading numeric; weeks int; cur text;
begin
  select * into c from private.computer_players where user_id = uid and resident;
  if not found then return; end if;
  select currency into cur from public.player_market_countries where code = c.country_code;
  worth := least(private.town_cash(uid), 10000000000000);
  select coalesce(sum(nok), 0) into trading from private.town_ledger where user_id = uid and kind <> 'allowance';
  weeks := least(100000, (extract(epoch from now() - (select created_at from public.profiles where id = uid)) / 604800)::int);
  insert into public.player_accounts (owner_id, currency, cash, net_worth, game_week, updated_at)
    values (uid, cur, c.cash, c.cash, weeks, clock_timestamp())
    on conflict (owner_id) do update set cash = excluded.cash, net_worth = excluded.net_worth, game_week = excluded.game_week, updated_at = excluded.updated_at;
  insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week)
    values (uid, worth, trading, weeks)
    on conflict (user_id) do update set net_worth = excluded.net_worth, trading_result = excluded.trading_result, game_week = excluded.game_week, updated_at = now();
end $$;

create function private.town_grant(uid uuid) returns numeric language plpgsql security definer set search_path = '' as $$
declare give numeric; fx numeric := private.town_fx(uid);
begin
  perform 1 from private.computer_players where user_id = uid and resident and not paused for update;
  if not found then return 0; end if;
  if exists (select 1 from private.town_ledger where user_id = uid and kind = 'allowance' and week = date_trunc('week', now() at time zone 'utc')::date) then return 0; end if;
  give := greatest(0, least(private.city_num('townWeeklyAllowance'), private.city_num('townCashCeiling') - private.town_cash(uid)));
  insert into private.town_ledger (user_id, kind, nok) values (uid, 'allowance', give);
  update private.computer_players set cash = cash + round(give / fx, 2) where user_id = uid;
  perform private.town_board(uid);
  return give;
end $$;

create function private.town_week() returns int language plpgsql security definer set search_path = '' as $$
declare c record; n int := 0;
begin
  for c in select user_id from private.computer_players where resident and not paused order by cp_key loop
    if private.town_grant(c.user_id) > 0 then n := n + 1; end if;
  end loop;
  return n;
end $$;

create function private.town_pay(uid uuid, amount numeric, p_kind text, p_other uuid) returns boolean language plpgsql security definer set search_path = '' as $$
declare c private.computer_players; fx numeric := private.town_fx(uid);
begin
  select * into c from private.computer_players where user_id = uid for update;
  if not found or c.paused or amount <= 0 or round(amount / fx, 2) > c.cash then return false; end if;
  if p_other is not null and not private.is_computer(p_other)
     and (select coalesce(sum(-nok), 0) from private.town_ledger where other_id = p_other and nok < 0 and week = date_trunc('week', now() at time zone 'utc')::date) + amount
         > private.city_num('townPlayerWeekCap') then
    return false;
  end if;
  update private.computer_players set cash = cash - round(amount / fx, 2) where user_id = uid;
  insert into private.town_ledger (user_id, other_id, kind, nok) values (uid, p_other, p_kind, -amount);
  perform private.town_board(uid);
  return true;
end $$;

create function private.town_earn(uid uuid, amount numeric, p_other uuid) returns void language plpgsql security definer set search_path = '' as $$
begin
  if amount <= 0 or not private.is_computer(uid) then return; end if;
  update private.computer_players set cash = cash + round(amount / private.town_fx(uid), 2) where user_id = uid;
  insert into private.town_ledger (user_id, other_id, kind, nok) values (uid, p_other, 'earned', amount);
  perform private.town_board(uid);
end $$;

revoke all on function private.town_fx(uuid), private.town_cash(uuid), private.town_board(uuid), private.town_grant(uuid), private.town_week(),
  private.town_pay(uuid, numeric, text, uuid), private.town_earn(uuid, numeric, uuid) from public, anon, authenticated;
