insert into public.player_market_rules (key, value, minimum, maximum) values
  ('company.profit_multiple', 2.5, 0, 20),
  ('company.min_age_weeks', 26, 0, 520)
on conflict (key) do nothing;

create table public.company_profit_records (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  company_id bigint not null,
  first_week int not null,
  yearly_profit_nok numeric(20,2) not null default 0 check (yearly_profit_nok >= 0),
  updated_at timestamptz not null default now(),
  primary key (owner_id, company_id)
);
alter table public.company_profit_records enable row level security;
revoke all on public.company_profit_records from anon, authenticated;

create function private.company_records_apply(uid uuid, records jsonb, wk int, cur text) returns void language plpgsql security definer set search_path = '' as $$
declare e jsonb; fx numeric := private.market_fx(coalesce(cur, 'NOK')); ids bigint[] := '{}'; cid bigint; prof numeric;
begin
  if jsonb_array_length(records) > 200 then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  for e in select * from jsonb_array_elements(records) loop
    cid := (e ->> 'id')::numeric::bigint;
    prof := round(greatest(0, least(coalesce((e ->> 'value')::numeric, 0), 1000000000000)) * fx, 2);
    ids := ids || cid;
    insert into public.company_profit_records (owner_id, company_id, first_week, yearly_profit_nok) values (uid, cid, wk, prof)
      on conflict (owner_id, company_id) do update set yearly_profit_nok = excluded.yearly_profit_nok, updated_at = now();
  end loop;
  delete from public.company_profit_records where owner_id = uid and not (company_id = any (ids));
end $$;

create function private.company_profit_value_nok(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select round(private.pm_num('company.profit_multiple') * least(
    coalesce((select sum(r.yearly_profit_nok) from public.company_profit_records r
               where r.owner_id = uid and (select coalesce(a.game_week, 0) from public.player_accounts a where a.owner_id = uid) - r.first_week >= private.pm_num('company.min_age_weeks')), 0),
    52 * (private.pm_num('week.profit_base_nok') + private.pm_num('week.profit_share') * (
      coalesce((select a.balance * private.market_fx(a.currency) from public.money_accounts a where a.owner_kind = 'player' and a.owner_id = uid), 0) + private.holdings_value_nok(uid)))), 2);
$$;

create or replace function private.server_net_worth_nok(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select a.balance * private.market_fx(a.currency) from public.money_accounts a where a.owner_kind = 'player' and a.owner_id = uid), 0)
       + private.holdings_value_nok(uid) + private.company_profit_value_nok(uid);
$$;

revoke all on function private.company_records_apply(uuid, jsonb, int, text), private.company_profit_value_nok(uuid) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION private.pa_validate_holdings(p_holdings jsonb)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare e jsonb; k text; seen text[] := '{}'; key text; g text;
begin
  for e in select * from jsonb_array_elements(p_holdings) loop
    if jsonb_typeof(e) <> 'object' or jsonb_typeof(e -> 'kind') is distinct from 'string' then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    k := e ->> 'kind';
    if k not in ('plot', 'building', 'equipment', 'vehicle', 'stockLot', 'employmentContract', 'companyRecord') then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    perform private.pa_number(e, 'id', 0, 999999999999);
    key := k || ':' || (e ->> 'id')::numeric::bigint::text;
    if key = any (seen) then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    seen := seen || key;
    g := case when k = 'stockLot' then e ->> 'good' end;
    if k = 'stockLot' and (g is null or g !~ '^[A-Za-z0-9_.:-]{1,64}$') then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    perform private.pa_number(e, 'value', 0, 1000000000000, 0);
    perform private.pa_number(e, 'quantity', 0, 1000000000, 1);
  end loop;
end $function$;

CREATE OR REPLACE FUNCTION public.sync_player_account(p_account jsonb, p_holdings jsonb DEFAULT '[]'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare records jsonb; uid uuid := private.require_player(); cur public.player_accounts; wk int; w uuid; wa public.money_accounts; claimed_grace int; new_grace int; reg jsonb; nw numeric; lv int; claim numeric; delta numeric; cap numeric; weeks int; grant_kind text; applied numeric := 0; limited boolean := false; fx numeric;
begin
  if p_account is null or jsonb_typeof(p_account) <> 'object' then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  if jsonb_typeof(p_account -> 'currency') is distinct from 'string' or (p_account ->> 'currency') !~ '^[A-Z]{3}$' then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  if p_holdings is null or jsonb_typeof(p_holdings) <> 'array' or jsonb_array_length(p_holdings) > 3000 then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  perform private.pa_validate_holdings(p_holdings);
  records := coalesce((select jsonb_agg(e) from jsonb_array_elements(p_holdings) e where e ->> 'kind' = 'companyRecord'), '[]'::jsonb);
  p_holdings := coalesce((select jsonb_agg(e) from jsonb_array_elements(p_holdings) e where e ->> 'kind' <> 'companyRecord'), '[]'::jsonb);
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
  perform private.company_records_apply(uid, records, wk, p_account ->> 'currency');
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
  nw := private.server_net_worth_nok(uid) / fx;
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
  nw := private.server_net_worth_nok(uid) / fx;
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
