alter table public.money_accounts drop constraint money_accounts_owner_kind_check;
alter table public.money_accounts add constraint money_accounts_owner_kind_check check (owner_kind in ('player', 'company', 'pitch'));

create table private.start_cash (
  country_code text primary key,
  amount numeric(20,2) not null check (amount >= 0),
  currency text not null check (currency ~ '^[A-Z]{3}$')
);
insert into private.start_cash (country_code, amount, currency) values
  ('NO', 190000.00, 'NOK'),
  ('SE', 163047.62, 'SEK'),
  ('PL', 133750.00, 'PLN'),
  ('LT', 139565.22, 'EUR'),
  ('DE', 453586.96, 'EUR'),
  ('UK', 148987.34, 'GBP'),
  ('FR', 151195.65, 'EUR'),
  ('ES', 139565.22, 'EUR'),
  ('NL', 151195.65, 'EUR'),
  ('US', 171200.00, 'USD'),
  ('CA', 160500.00, 'CAD'),
  ('AU', 164066.67, 'AUD'),
  ('JP', 156933.26, 'JPY'),
  ('KR', 145215.10, 'KRW'),
  ('BR', 129137.93, 'BRL'),
  ('CH', 482400.00, 'CHF'),
  ('MX', 144500.00, 'MXN'),
  ('AE', 203945.00, 'AED'),
  ('IT', 290760.87, 'EUR'),
  ('DK', 218680.00, 'DKK'),
  ('FI', 162826.09, 'EUR'),
  ('IE', 162826.09, 'EUR'),
  ('SG', 165800.00, 'SGD');

alter table public.player_accounts add column base_cash numeric not null default 0;
alter table public.player_accounts add column based boolean not null default false;

insert into public.player_market_rules (key, value, minimum, maximum) values
  ('wallet.start_nok', 100000, 0, 1000000000),
  ('week.profit_base_nok', 20000, 0, 1000000000),
  ('week.profit_share', 0.015, 0, 1)
on conflict (key) do nothing;

CREATE OR REPLACE FUNCTION public.sync_player_account(p_account jsonb, p_holdings jsonb DEFAULT '[]'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); cur public.player_accounts; wk int; w uuid; wa public.money_accounts; claimed_grace int; new_grace int; reg jsonb; nw numeric; lv int; claim numeric; delta numeric; cap numeric; weeks int; grant_kind text; applied numeric := 0; limited boolean := false; fx numeric;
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
  fx := private.market_fx(wa.currency);
  claim := round(private.pa_number(p_account, 'cash', -1000000000000, 10000000000000) * private.market_fx(p_account ->> 'currency') / fx, 2);
  weeks := greatest(1, wk - cur.game_week);
  if not cur.based then
    select round(c.amount * private.market_fx(c.currency) / fx, 2) into cur.base_cash from private.start_cash c where c.country_code = (select p.country_code from public.profiles p where p.id = uid);
    cur.base_cash := coalesce(cur.base_cash, round(private.pm_num('wallet.start_nok') / fx, 2));
    if not exists (select 1 from public.money_entries e where e.account_id = w and e.kind = 'start_cash') and cur.base_cash > 0 then
      perform private.money_post(w, cur.base_cash, 'start_cash', 'start');
      select * into wa from public.money_accounts where id = w;
    end if;
  end if;
  nw := (wa.balance * fx + private.holdings_value_nok(uid)) / fx;
  delta := claim - cur.base_cash;
  cap := weeks * (private.pm_num('week.profit_base_nok') + private.pm_num('week.profit_share') * greatest(0, nw * fx)) / fx;
  grant_kind := 'week_result';
  if delta > 0 then
    applied := least(delta, round(cap, 2));
    limited := applied < delta;
  elsif delta < 0 then
    applied := -least(-delta, wa.balance);
  end if;
  applied := round(applied, 2);
  if applied <> 0 then
    perform private.money_post(w, applied, grant_kind, gen_random_uuid()::text);
  end if;
  select * into wa from public.money_accounts where id = w;
  nw := (wa.balance * fx + private.holdings_value_nok(uid)) / fx;
  update public.player_accounts set currency = wa.currency, cash = wa.balance, net_worth = round(nw, 2),
      loan_total = round(private.pa_number(p_account, 'loanTotal', 0, 10000000000000, 0), 2), loan_count = private.pa_number(p_account, 'loanCount', 0, 500, 0)::int,
      tax_owed = round(private.pa_number(p_account, 'taxOwed', 0, 10000000000000, 0), 2), wage_shortfall = round(private.pa_number(p_account, 'wageShortfall', 0, 10000000000000, 0), 2),
      grace_week = new_grace, game_week = wk, base_cash = wa.balance, based = true,
      grace_changed_at = case when new_grace <> cur.grace_week then now() else cur.grace_changed_at end,
      updated_at = now()
   where owner_id = uid;
  lv := private.refresh_level(uid);
  return jsonb_build_object('accepted', true, 'stale', false, 'limited', limited, 'cash', wa.balance, 'currency', wa.currency, 'netWorth', round(nw, 2), 'level', lv, 'holdings', reg);
end $function$;


create or replace function public.wallet_deposit(p_amount numeric, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  raise exception 'online_only' using errcode = 'P0001';
end $$;

create or replace function public.wallet_withdraw(p_amount numeric, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  raise exception 'online_only' using errcode = 'P0001';
end $$;

create table public.pitch_escrow (
  pitch_id uuid not null,
  backer_id uuid not null references public.profiles (id) on delete cascade,
  amount numeric(20,2) not null check (amount > 0),
  state text not null default 'held' check (state in ('held', 'converted', 'refunded')),
  created_at timestamptz not null default now(),
  primary key (pitch_id, backer_id, created_at)
);
create index pitch_escrow_backer on public.pitch_escrow (backer_id);
alter table public.pitch_escrow enable row level security;
revoke all on public.pitch_escrow from anon, authenticated;

create table public.pitches (
  id uuid primary key,
  founder_id uuid not null references public.profiles (id) on delete cascade,
  goal numeric(20,2) not null check (goal > 0),
  deadline_week int not null,
  state text not null default 'open' check (state in ('open', 'converted', 'refunded')),
  created_at timestamptz not null default now()
);
create index pitches_founder on public.pitches (founder_id);
alter table public.pitches enable row level security;
revoke all on public.pitches from anon, authenticated;

insert into public.player_market_rules (key, value, minimum, maximum) values ('pitch.convert_share', 0.8, 0.5, 1) on conflict (key) do nothing;

create function public.pitch_open(p_pitch uuid, p_goal numeric, p_deadline_week int) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.require_free(uid, 'trade');
  if p_pitch is null or p_goal is null or p_goal < 1000 or p_goal > 10000000000 or p_deadline_week is null or p_deadline_week < 1 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  insert into public.pitches (id, founder_id, goal, deadline_week) values (p_pitch, uid, round(p_goal, 2), p_deadline_week) on conflict do nothing;
  if not exists (select 1 from public.pitches where id = p_pitch and founder_id = uid) then raise exception 'not_found' using errcode = 'P0001'; end if;
  return jsonb_build_object('id', p_pitch);
end $$;

create function public.pitch_back(p_pitch uuid, p_amount numeric, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); pt public.pitches; held numeric; w uuid; esc uuid; wk int;
begin
  perform private.require_free(uid, 'trade');
  if p_amount is null or p_amount <= 0 or p_request is null then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  select * into pt from public.pitches where id = p_pitch for update;
  if not found or pt.state <> 'open' then raise exception 'not_open' using errcode = 'P0001'; end if;
  select game_week into wk from public.profiles where id = pt.founder_id;
  select coalesce(sum(amount), 0) into held from public.pitch_escrow where pitch_id = pt.id and state = 'held';
  if held + p_amount > pt.goal then raise exception 'over_goal' using errcode = 'P0001'; end if;
  w := private.money_wallet(uid);
  esc := private.money_account_for('pitch', pt.id, (select currency from public.money_accounts where id = w));
  perform private.money_transfer(w, esc, round(p_amount, 2), 'pitch_hold', p_request::text);
  insert into public.pitch_escrow (pitch_id, backer_id, amount) values (pt.id, uid, round(p_amount, 2));
  return jsonb_build_object('held', held + round(p_amount, 2));
end $$;

create function public.pitch_convert(p_pitch uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); pt public.pitches; held numeric; esc uuid; co uuid;
begin
  select * into pt from public.pitches where id = p_pitch and founder_id = uid for update;
  if not found or pt.state <> 'open' then raise exception 'not_open' using errcode = 'P0001'; end if;
  select coalesce(sum(amount), 0) into held from public.pitch_escrow where pitch_id = pt.id and state = 'held';
  if held < pt.goal * private.pm_num('pitch.convert_share') then raise exception 'below_convert_line' using errcode = 'P0001'; end if;
  esc := private.money_account_for('pitch', pt.id, (select currency from public.money_accounts where owner_kind = 'pitch' and owner_id = pt.id));
  co := private.money_account_for('company', pt.id, (select currency from public.money_accounts where id = esc));
  perform private.money_transfer(esc, co, held, 'pitch_convert', pt.id::text);
  update public.pitch_escrow set state = 'converted' where pitch_id = pt.id and state = 'held';
  update public.pitches set state = 'converted' where id = pt.id;
  return jsonb_build_object('company', pt.id, 'funded', held);
end $$;

create function public.pitch_refund(p_pitch uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); pt public.pitches; r record; esc uuid; n int := 0; wk int;
begin
  select * into pt from public.pitches where id = p_pitch for update;
  if not found or pt.state <> 'open' then raise exception 'not_open' using errcode = 'P0001'; end if;
  select game_week into wk from public.profiles where id = pt.founder_id;
  if uid <> pt.founder_id and wk < pt.deadline_week and pt.created_at > now() - interval '30 days' then raise exception 'not_yet' using errcode = 'P0001'; end if;
  if uid <> pt.founder_id and not exists (select 1 from public.pitch_escrow e where e.pitch_id = pt.id and e.backer_id = uid and e.state = 'held') then raise exception 'not_found' using errcode = 'P0001'; end if;
  esc := (select id from public.money_accounts where owner_kind = 'pitch' and owner_id = pt.id);
  for r in select backer_id, sum(amount) as total from public.pitch_escrow where pitch_id = pt.id and state = 'held' group by backer_id loop
    perform private.money_transfer(esc, private.money_wallet(r.backer_id), r.total, 'pitch_refund', pt.id::text || ':' || r.backer_id::text);
    n := n + 1;
  end loop;
  update public.pitch_escrow set state = 'refunded' where pitch_id = pt.id and state = 'held';
  update public.pitches set state = 'refunded' where id = pt.id;
  return jsonb_build_object('refunded', n);
end $$;

revoke all on function public.pitch_open(uuid, numeric, int), public.pitch_back(uuid, numeric, uuid), public.pitch_convert(uuid), public.pitch_refund(uuid) from public, anon;
grant execute on function public.pitch_open(uuid, numeric, int), public.pitch_back(uuid, numeric, uuid), public.pitch_convert(uuid), public.pitch_refund(uuid) to authenticated;
