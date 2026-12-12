create table public.player_accounts (
  owner_id uuid primary key references public.profiles (id) on delete cascade,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  cash numeric(20, 2) not null check (cash between -1000000000000 and 10000000000000),
  net_worth numeric(20, 2) not null check (net_worth between -1000000000000 and 10000000000000),
  loan_total numeric(20, 2) not null default 0 check (loan_total between 0 and 10000000000000),
  loan_count int not null default 0 check (loan_count between 0 and 500),
  tax_owed numeric(20, 2) not null default 0 check (tax_owed between 0 and 10000000000000),
  wage_shortfall numeric(20, 2) not null default 0 check (wage_shortfall between 0 and 10000000000000),
  grace_week int not null default 0 check (grace_week between 0 and 4),
  game_week int not null default 0 check (game_week between 0 and 100000),
  updated_at timestamptz not null default now()
);

create table public.player_holdings (
  owner_id uuid not null references public.profiles (id) on delete cascade,
  kind text not null check (kind in ('plot', 'building', 'equipment', 'vehicle', 'stockLot', 'employmentContract')),
  item_id bigint not null check (item_id between 0 and 999999999999),
  good text check (good is null or good ~ '^[A-Za-z0-9_.:-]{1,64}$'),
  quantity int not null default 1 check (quantity between 0 and 1000000000),
  value numeric(18, 2) not null default 0 check (value between 0 and 1000000000000),
  primary key (owner_id, kind, item_id),
  check ((kind = 'stockLot') = (good is not null))
);
create index player_holdings_stock on public.player_holdings (owner_id, good) where kind = 'stockLot';

alter table public.player_accounts enable row level security;
alter table public.player_holdings enable row level security;
revoke all on public.player_accounts, public.player_holdings from anon, authenticated;
grant select on public.player_accounts, public.player_holdings to authenticated;
create policy player_accounts_own on public.player_accounts for select to authenticated using (owner_id = (select auth.uid()));
create policy player_holdings_own on public.player_holdings for select to authenticated using (owner_id = (select auth.uid()));

create function private.pa_number(j jsonb, k text, lo numeric, hi numeric, dflt numeric default null) returns numeric
language plpgsql immutable set search_path = '' as $$
declare v numeric;
begin
  if not (j ? k) or jsonb_typeof(j -> k) = 'null' then
    if dflt is null then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    return dflt;
  end if;
  if jsonb_typeof(j -> k) <> 'number' then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  v := (j ->> k)::numeric;
  if v < lo or v > hi then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  return v;
end $$;

create function private.pa_replace_holdings(uid uuid, p_holdings jsonb) returns int
language plpgsql security definer set search_path = '' as $$
declare e jsonb; k text; n int := 0; seen text[] := '{}'; key text; g text;
begin
  if p_holdings is null or jsonb_typeof(p_holdings) <> 'array' or jsonb_array_length(p_holdings) > 3000 then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  for e in select * from jsonb_array_elements(p_holdings) loop
    if jsonb_typeof(e) <> 'object' or jsonb_typeof(e -> 'kind') is distinct from 'string' then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    k := e ->> 'kind';
    if k not in ('plot', 'building', 'equipment', 'vehicle', 'stockLot', 'employmentContract') then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    perform private.pa_number(e, 'id', 0, 999999999999);
    key := k || ':' || (e ->> 'id')::numeric::bigint::text;
    if key = any (seen) then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    seen := seen || key;
    g := case when k = 'stockLot' then e ->> 'good' end;
    if (k = 'stockLot') and (g is null or g !~ '^[A-Za-z0-9_.:-]{1,64}$') then raise exception 'invalid_account' using errcode = 'P0001'; end if;
    perform private.pa_number(e, 'value', 0, 1000000000000, 0);
    perform private.pa_number(e, 'quantity', 0, 1000000000, 1);
  end loop;
  delete from public.player_holdings where owner_id = uid;
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value)
    select uid, x ->> 'kind', (x ->> 'id')::numeric::bigint, case when x ->> 'kind' = 'stockLot' then x ->> 'good' end,
           coalesce((x ->> 'quantity')::numeric, 1)::int, coalesce((x ->> 'value')::numeric, 0)
      from jsonb_array_elements(p_holdings) x;
  get diagnostics n = row_count;
  return n;
end $$;

create function public.sync_player_account(p_account jsonb, p_holdings jsonb default '[]'::jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); cur public.player_accounts; wk int; ccy text; n int;
begin
  if p_account is null or jsonb_typeof(p_account) <> 'object' then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  if jsonb_typeof(p_account -> 'currency') is distinct from 'string' or (p_account ->> 'currency') !~ '^[A-Z]{3}$' then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  ccy := p_account ->> 'currency';
  wk := private.pa_number(p_account, 'gameWeek', 0, 100000)::int;
  perform pg_advisory_xact_lock(hashtextextended('sync_player_account:' || uid::text, 0));
  select * into cur from public.player_accounts where owner_id = uid for update;
  if found and wk < cur.game_week then return jsonb_build_object('accepted', false, 'stale', true); end if;
  insert into public.player_accounts (owner_id, currency, cash, net_worth, loan_total, loan_count, tax_owed, wage_shortfall, grace_week, game_week, updated_at)
    values (uid, ccy, round(private.pa_number(p_account, 'cash', -1000000000000, 10000000000000), 2), round(private.pa_number(p_account, 'netWorth', -1000000000000, 10000000000000), 2),
            round(private.pa_number(p_account, 'loanTotal', 0, 10000000000000, 0), 2), private.pa_number(p_account, 'loanCount', 0, 500, 0)::int,
            round(private.pa_number(p_account, 'taxOwed', 0, 10000000000000, 0), 2), round(private.pa_number(p_account, 'wageShortfall', 0, 10000000000000, 0), 2),
            private.pa_number(p_account, 'graceWeek', 0, 4, 0)::int, wk, now())
    on conflict (owner_id) do update set currency = excluded.currency, cash = excluded.cash, net_worth = excluded.net_worth, loan_total = excluded.loan_total,
      loan_count = excluded.loan_count, tax_owed = excluded.tax_owed, wage_shortfall = excluded.wage_shortfall, grace_week = excluded.grace_week,
      game_week = excluded.game_week, updated_at = excluded.updated_at;
  n := private.pa_replace_holdings(uid, coalesce(p_holdings, '[]'::jsonb));
  return jsonb_build_object('accepted', true, 'stale', false, 'holdings', n);
end $$;

revoke all on function private.pa_number(jsonb, text, numeric, numeric, numeric), private.pa_replace_holdings(uuid, jsonb) from public, anon, authenticated;
revoke all on function public.sync_player_account(jsonb, jsonb) from public, anon;
grant execute on function public.sync_player_account(jsonb, jsonb) to authenticated;
