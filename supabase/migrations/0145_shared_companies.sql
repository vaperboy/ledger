create table public.shared_company_rules (
  key text primary key check (key ~ '^[a-z_.]{2,40}$'),
  value numeric not null,
  minimum numeric not null,
  maximum numeric not null,
  check (value between minimum and maximum)
);
alter table public.shared_company_rules enable row level security;
revoke all on public.shared_company_rules from anon, authenticated;
grant select on public.shared_company_rules to authenticated;
create policy shared_company_rules_read on public.shared_company_rules for select to authenticated using (true);

insert into public.shared_company_rules (key, value, minimum, maximum) values
  ('shares.total', 1000000, 1000, 1000000000),
  ('owners.max', 20, 2, 100),
  ('vote.pass_share', 0.51, 0.5, 1),
  ('board.caller_min_share', 0.25, 0.01, 1),
  ('board.max_motions', 3, 1, 10),
  ('board.window_hours', 1, 0.25, 24),
  ('spend.limit_nok', 25000, 0, 1000000000),
  ('spend.limit_cash_share', 0.1, 0, 1),
  ('loan.max_value_multiple', 1.5, 0.1, 10),
  ('loan.weekly_rate', 0.004, 0, 0.1),
  ('loan.term_weeks', 26, 4, 260),
  ('loan.missed_weeks_close', 4, 1, 52),
  ('payout.reserve_weeks', 1, 0, 8),
  ('distress.weeks_close', 4, 1, 52),
  ('shares.coowner_hours', 24, 1, 168),
  ('shares.band_low', 0.5, 0.1, 1),
  ('shares.band_high', 2, 1, 10),
  ('shares.fee', 0.03, 0, 0.2),
  ('shares.offers_max', 5, 1, 50),
  ('sale.band_low', 0.5, 0.1, 1),
  ('sale.band_high', 3, 1, 10),
  ('manager.wage_max_nok', 4000, 0, 1000000),
  ('decide.per_day', 200, 1, 10000),
  ('price.min_mult', 0.3, 0.05, 1),
  ('price.max_mult', 4, 1, 50),
  ('stock.max_units_per_level', 600, 10, 1000000),
  ('staff.max_per_level', 6, 1, 1000),
  ('machines.max_per_level', 4, 1, 1000),
  ('premises.max_level', 5, 1, 50),
  ('companies.max_per_player', 6, 1, 100);

create function private.sc_num(k text) returns numeric language plpgsql stable security definer set search_path = '' as $$
declare v numeric;
begin
  select value into v from public.shared_company_rules where key = k;
  if v is null then raise exception 'unknown_rule' using errcode = 'P0001'; end if;
  return v;
end $$;

create table private.shared_clock (
  only_row boolean primary key default true check (only_row),
  shift interval not null default interval '0'
);
insert into private.shared_clock default values;

create function private.sc_now() returns timestamptz language sql stable security definer set search_path = '' as $$
  select clock_timestamp() + (select shift from private.shared_clock);
$$;

create function private.sc_week() returns int language sql stable security definer set search_path = '' as $$
  select floor(extract(epoch from private.sc_now()) / 86400)::int;
$$;

create table private.shared_company_trades (
  trade_id text primary key check (trade_id ~ '^[a-z0-9_]{2,32}$'),
  ref_price_nok numeric not null check (ref_price_nok > 0),
  unit_cost_nok numeric not null check (unit_cost_nok > 0),
  demand_week int not null check (demand_week > 0),
  per_staff int not null check (per_staff > 0),
  machine_cap int not null check (machine_cap > 0),
  wage_week_nok numeric not null check (wage_week_nok >= 0),
  rent_week_nok numeric not null check (rent_week_nok >= 0),
  machine_price_nok numeric not null check (machine_price_nok > 0),
  premises_price_nok numeric not null check (premises_price_nok > 0),
  elasticity numeric not null default 1.4 check (elasticity between 0.2 and 4)
);
revoke all on private.shared_company_trades from public, anon, authenticated;

insert into private.shared_company_trades (trade_id, ref_price_nok, unit_cost_nok, demand_week, per_staff, machine_cap, wage_week_nok, rent_week_nok, machine_price_nok, premises_price_nok) values
  ('default', 90, 30, 700, 260, 400, 5200, 2600, 40000, 120000),
  ('cafe', 62, 18, 900, 330, 500, 5000, 2800, 45000, 130000),
  ('restaurant', 240, 85, 420, 160, 240, 5600, 4200, 90000, 260000),
  ('bakery', 48, 14, 1100, 400, 600, 4900, 2400, 60000, 110000),
  ('gym', 180, 12, 520, 200, 320, 5300, 3800, 70000, 240000),
  ('barber', 420, 55, 190, 70, 100, 5600, 2200, 20000, 90000),
  ('kiosk', 36, 17, 1500, 600, 800, 4600, 1500, 18000, 60000),
  ('grocery', 130, 78, 1000, 360, 520, 4900, 4400, 55000, 220000),
  ('boutique', 520, 240, 130, 50, 70, 5100, 3600, 25000, 150000);

create table public.shared_companies (
  id uuid primary key,
  name text not null check (char_length(name) between 2 and 60),
  trade_id text not null check (trade_id ~ '^[a-z0-9_]{2,32}$'),
  city_id text not null check (char_length(city_id) between 1 and 60),
  country_code text not null check (country_code ~ '^[A-Z]{2}$'),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  account_id uuid not null references public.money_accounts (id),
  manager_id uuid references public.profiles (id),
  manager_wage numeric(18, 2) not null default 0 check (manager_wage >= 0),
  status text not null default 'open' check (status in ('open', 'for_sale', 'closed')),
  price numeric(18, 2) not null check (price > 0),
  stock int not null default 0 check (stock >= 0),
  stock_cost numeric(18, 2) not null default 0 check (stock_cost >= 0),
  staff int not null default 1 check (staff >= 0),
  marketing numeric(18, 2) not null default 0 check (marketing >= 0),
  machines int not null default 1 check (machines >= 1),
  premises_level int not null default 1 check (premises_level >= 1),
  reputation numeric(5, 2) not null default 50 check (reputation between 0 and 100),
  last_week int not null,
  distress_weeks int not null default 0,
  sale_price numeric(18, 2),
  closed_reason text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index shared_companies_open on public.shared_companies (status, last_week);

create table public.shared_company_owners (
  company_id uuid not null references public.shared_companies (id) on delete cascade,
  owner_id uuid not null references public.profiles (id) on delete cascade,
  shares int not null check (shares > 0),
  since timestamptz not null default now(),
  primary key (company_id, owner_id)
);
create index shared_company_owners_owner on public.shared_company_owners (owner_id);

create table public.shared_company_books (
  company_id uuid not null references public.shared_companies (id) on delete cascade,
  week int not null,
  demand int not null default 0,
  sales int not null default 0,
  revenue numeric(18, 2) not null default 0,
  cogs numeric(18, 2) not null default 0,
  wages numeric(18, 2) not null default 0,
  rent numeric(18, 2) not null default 0,
  marketing numeric(18, 2) not null default 0,
  interest numeric(18, 2) not null default 0,
  profit numeric(18, 2) not null default 0,
  payout numeric(18, 2) not null default 0,
  cash_after numeric(18, 2) not null default 0,
  created_at timestamptz not null default now(),
  primary key (company_id, week)
);

create table public.shared_company_decisions (
  id bigint generated always as identity primary key,
  company_id uuid not null references public.shared_companies (id) on delete cascade,
  week int not null,
  kind text not null check (kind in ('price', 'stock', 'staff', 'marketing')),
  args jsonb not null,
  by_id uuid not null references public.profiles (id),
  created_at timestamptz not null default now(),
  unique (company_id, week, kind)
);

create table public.shared_company_notices (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.profiles (id) on delete cascade,
  company_id uuid references public.shared_companies (id) on delete cascade,
  kind text not null check (kind in ('meeting_called', 'meeting_open', 'decision', 'payout', 'share_offer', 'closed', 'sold')),
  title text not null check (char_length(title) between 1 and 120),
  body text not null check (char_length(body) between 1 and 240),
  created_at timestamptz not null default now(),
  read_at timestamptz
);
create index shared_company_notices_user on public.shared_company_notices (user_id, id desc);

alter table public.shared_companies enable row level security;
alter table public.shared_company_owners enable row level security;
alter table public.shared_company_books enable row level security;
alter table public.shared_company_decisions enable row level security;
alter table public.shared_company_notices enable row level security;
revoke all on public.shared_companies, public.shared_company_owners, public.shared_company_books, public.shared_company_decisions, public.shared_company_notices from anon, authenticated;
grant select on public.shared_companies, public.shared_company_owners, public.shared_company_books, public.shared_company_decisions, public.shared_company_notices to authenticated;

create function private.sc_is_owner(cid uuid, uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.shared_company_owners where company_id = cid and owner_id = uid);
$$;

create policy shared_companies_owner on public.shared_companies for select to authenticated using (private.sc_is_owner(id, (select auth.uid())));
create policy shared_company_owners_owner on public.shared_company_owners for select to authenticated using (private.sc_is_owner(company_id, (select auth.uid())));
create policy shared_company_books_owner on public.shared_company_books for select to authenticated using (private.sc_is_owner(company_id, (select auth.uid())));
create policy shared_company_decisions_owner on public.shared_company_decisions for select to authenticated using (private.sc_is_owner(company_id, (select auth.uid())));
create policy shared_company_notices_own on public.shared_company_notices for select to authenticated using (user_id = (select auth.uid()));

create function private.sc_trade(tid text) returns private.shared_company_trades language sql stable security definer set search_path = '' as $$
  select t from private.shared_company_trades t where t.trade_id = coalesce((select x.trade_id from private.shared_company_trades x where x.trade_id = tid), 'default');
$$;

create function private.sc_fx(c public.shared_companies) returns numeric language sql immutable set search_path = '' as $$
  select private.market_fx(c.currency);
$$;

create function private.sc_balance(c public.shared_companies) returns numeric language sql stable security definer set search_path = '' as $$
  select balance from public.money_accounts where id = c.account_id;
$$;

create function private.sc_total_shares() returns int language sql stable security definer set search_path = '' as $$
  select private.sc_num('shares.total')::int;
$$;

create function private.sc_runner(cid uuid) returns uuid language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select manager_id from public.shared_companies where id = cid),
    (select owner_id from public.shared_company_owners where company_id = cid order by shares desc, since, owner_id limit 1));
$$;

create function private.sc_cp_currency(uid uuid) returns text language sql stable security definer set search_path = '' as $$
  select m.currency from private.computer_players c join public.player_market_countries m on m.code = c.country_code where c.user_id = uid;
$$;

create function private.sc_give(uid uuid, amount numeric, cur text, kind text, ref text, label text, meta jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare cc text;
begin
  if amount <= 0 then return; end if;
  if private.is_computer(uid) then
    cc := private.sc_cp_currency(uid);
    update private.computer_players set cash = cash + floor(private.fx_convert(amount, cur, cc) * 100) / 100 where user_id = uid;
  else
    perform private.settle(uid, amount, cur, kind, left(ref, 80), left(label, 200), meta);
  end if;
end $$;

create function private.sc_take(uid uuid, amount numeric, cur text, kind text, ref text, label text, meta jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare cc text; need numeric;
begin
  if amount <= 0 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  if private.is_computer(uid) then
    cc := private.sc_cp_currency(uid);
    need := ceil(private.fx_convert(amount, cur, cc) * 100) / 100;
    update private.computer_players set cash = cash - need where user_id = uid and cash >= need;
    if not found then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  else
    perform private.settle(uid, -amount, cur, kind, left(ref, 80), left(label, 200), meta);
  end if;
end $$;

create function private.sc_notice(uid uuid, cid uuid, k text, title text, body text, push boolean default true) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if private.is_computer(uid) then return; end if;
  insert into public.shared_company_notices (user_id, company_id, kind, title, body) values (uid, cid, k, left(title, 120), left(body, 240));
  if push then perform private.queue_push(uid, 'board', left(title, 120), left(body, 240)); end if;
end $$;

create function private.sc_notice_owners(cid uuid, k text, title text, body text, push boolean default true) returns void
language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select owner_id from public.shared_company_owners where company_id = cid loop
    perform private.sc_notice(r.owner_id, cid, k, title, body, push);
  end loop;
end $$;

create table public.shared_company_loans (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.shared_companies (id) on delete cascade,
  principal numeric(18, 2) not null check (principal > 0),
  remaining numeric(18, 2) not null check (remaining >= 0),
  weeks_left int not null check (weeks_left >= 0),
  missed int not null default 0,
  created_at timestamptz not null default now()
);
create index shared_company_loans_company on public.shared_company_loans (company_id);
alter table public.shared_company_loans enable row level security;
revoke all on public.shared_company_loans from anon, authenticated;
grant select on public.shared_company_loans to authenticated;
create policy shared_company_loans_owner on public.shared_company_loans for select to authenticated using (private.sc_is_owner(company_id, (select auth.uid())));

create function private.sc_loans_left(cid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select sum(remaining) from public.shared_company_loans where company_id = cid and remaining > 0), 0);
$$;

create function private.sc_value(c public.shared_companies) returns numeric language plpgsql stable security definer set search_path = '' as $$
declare t private.shared_company_trades := private.sc_trade(c.trade_id); f numeric := private.market_fx(c.currency);
begin
  return greatest(0, private.sc_balance(c) + c.stock_cost + 0.7 * (c.machines * t.machine_price_nok + c.premises_level * t.premises_price_nok) / f - private.sc_loans_left(c.id));
end $$;

create function private.sc_spend_limit(c public.shared_companies) returns numeric language sql stable security definer set search_path = '' as $$
  select greatest(private.sc_num('spend.limit_nok') / private.market_fx(c.currency), private.sc_num('spend.limit_cash_share') * private.sc_balance(c));
$$;

create function private.sc_unit_cost(c public.shared_companies) returns numeric language sql stable security definer set search_path = '' as $$
  select (private.sc_trade(c.trade_id)).unit_cost_nok / private.market_fx(c.currency);
$$;

create function private.sc_ref_price(c public.shared_companies) returns numeric language sql stable security definer set search_path = '' as $$
  select (private.sc_trade(c.trade_id)).ref_price_nok / private.market_fx(c.currency);
$$;

create function private.sc_storage(c public.shared_companies) returns int language sql stable security definer set search_path = '' as $$
  select (private.sc_num('stock.max_units_per_level') * c.premises_level)::int;
$$;

create function private.sc_demand(c public.shared_companies) returns int language plpgsql stable security definer set search_path = '' as $$
declare t private.shared_company_trades := private.sc_trade(c.trade_id); f numeric := private.market_fx(c.currency);
        city numeric := 0.9 + (abs(hashtext(c.city_id)) % 21) / 100.0; ref numeric := t.ref_price_nok / f;
        mref numeric := greatest(0.01, t.rent_week_nok / f); d numeric;
begin
  d := t.demand_week * city * (0.6 + 0.8 * c.reputation / 100) * (0.8 + 0.2 * c.premises_level)
       * power(ref / c.price, t.elasticity) * (1 + 0.3 * c.marketing / (c.marketing + mref));
  return greatest(0, floor(d))::int;
end $$;

create function private.sc_capacity(c public.shared_companies) returns int language sql stable security definer set search_path = '' as $$
  select least(c.staff * t.per_staff, c.machines * t.machine_cap) from private.shared_company_trades t where t.trade_id = (private.sc_trade(c.trade_id)).trade_id;
$$;

create function private.sc_apply_decisions(c public.shared_companies, w int) returns public.shared_companies language plpgsql security definer set search_path = '' as $$
declare d public.shared_company_decisions; units int; cost numeric; room int; afford int; uc numeric := private.sc_unit_cost(c); bal numeric := private.sc_balance(c);
begin
  for d in select * from public.shared_company_decisions where company_id = c.id and week = w order by id loop
    if d.kind = 'price' then c.price := (d.args ->> 'price')::numeric;
    elsif d.kind = 'staff' then c.staff := (d.args ->> 'staff')::int;
    elsif d.kind = 'marketing' then c.marketing := (d.args ->> 'amount')::numeric;
    elsif d.kind = 'stock' then
      units := (d.args ->> 'units')::int;
      room := greatest(0, private.sc_storage(c) - c.stock);
      units := least(units, room);
      afford := floor(bal / uc)::int;
      units := least(units, afford);
      if units > 0 then
        cost := round(units * uc, 2);
        perform private.money_post(c.account_id, -cost, 'sc_stock', 'w' || w, null, jsonb_build_object('units', units));
        bal := bal - cost;
        c.stock := c.stock + units;
        c.stock_cost := c.stock_cost + cost;
      end if;
    end if;
  end loop;
  return c;
end $$;

create function private.sc_pay_cost(c public.shared_companies, amount numeric, k text, w int) returns numeric language plpgsql security definer set search_path = '' as $$
declare bal numeric := private.sc_balance(c); pay numeric := least(round(amount, 2), bal);
begin
  if pay <= 0 then return 0; end if;
  perform private.money_post(c.account_id, -pay, k, 'w' || w);
  return pay;
end $$;

create function private.sc_close(cid uuid, why text) returns void language plpgsql security definer set search_path = '' as $$
declare c public.shared_companies; bal numeric; left_over numeric; r record; tot int; amt numeric; paid numeric := 0; lo record;
begin
  select * into c from public.shared_companies where id = cid for update;
  if c.status = 'closed' then return; end if;
  for lo in select * from public.shared_company_loans where company_id = cid and remaining > 0 loop
    bal := private.sc_balance(c);
    amt := least(lo.remaining, bal);
    if amt > 0 then perform private.money_post(c.account_id, -amt, 'sc_loan_close', lo.id::text); end if;
    update public.shared_company_loans set remaining = 0, weeks_left = 0 where id = lo.id;
  end loop;
  bal := private.sc_balance(c);
  select sum(shares) into tot from public.shared_company_owners where company_id = cid;
  for r in select owner_id, shares from public.shared_company_owners where company_id = cid order by shares desc, owner_id loop
    amt := floor(bal * r.shares / tot * 100) / 100;
    if amt > 0 then
      perform private.money_post(c.account_id, -amt, 'sc_close_' || left(r.owner_id::text, 8), 'close');
      perform private.sc_give(r.owner_id, amt, c.currency, 'shared_company_closed', cid::text, 'Closing payout: ' || c.name, jsonb_build_object('companyID', cid));
      paid := paid + amt;
    end if;
  end loop;
  update public.shared_companies set status = 'closed', closed_reason = left(why, 80), staff = 0, stock = 0, stock_cost = 0, updated_at = now() where id = cid;
  perform private.sc_notice_owners(cid, 'closed', c.name || ' closed', left(why, 200));
end $$;

create function private.sc_run_loans(c public.shared_companies, w int) returns numeric language plpgsql security definer set search_path = '' as $$
declare lo public.shared_company_loans; interest numeric; principal numeric; due numeric; paid numeric; total_interest numeric := 0; rate numeric := private.sc_num('loan.weekly_rate');
begin
  for lo in select * from public.shared_company_loans where company_id = c.id and remaining > 0 order by created_at, id loop
    interest := round(lo.remaining * rate, 2);
    principal := case when lo.weeks_left <= 1 then lo.remaining else round(lo.remaining / lo.weeks_left, 2) end;
    due := interest + principal;
    paid := least(due, private.sc_balance(c));
    if paid > 0 then perform private.money_post(c.account_id, -paid, 'sc_loan_' || left(lo.id::text, 8), 'w' || w); end if;
    if paid >= due then
      update public.shared_company_loans set remaining = remaining - principal, weeks_left = greatest(0, weeks_left - 1), missed = 0 where id = lo.id;
      total_interest := total_interest + interest;
    else
      update public.shared_company_loans set missed = missed + 1 where id = lo.id;
      total_interest := total_interest + least(paid, interest);
    end if;
  end loop;
  return total_interest;
end $$;

create function private.sc_pay_out(c public.shared_companies, w int, profit numeric) returns numeric language plpgsql security definer set search_path = '' as $$
declare t private.shared_company_trades := private.sc_trade(c.trade_id); f numeric := private.market_fx(c.currency); reserve numeric; room numeric; pay numeric;
        r record; tot int; amt numeric; sent numeric := 0;
begin
  if profit <= 0 then return 0; end if;
  reserve := private.sc_num('payout.reserve_weeks') * (c.staff * t.wage_week_nok / f + c.manager_wage + c.premises_level * t.rent_week_nok / f);
  room := private.sc_balance(c) - reserve;
  pay := floor(least(profit, room) * 100) / 100;
  if pay <= 0 then return 0; end if;
  select sum(shares) into tot from public.shared_company_owners where company_id = c.id;
  for r in select owner_id, shares from public.shared_company_owners where company_id = c.id order by shares desc, owner_id loop
    amt := floor(pay * r.shares / tot * 100) / 100;
    continue when amt <= 0;
    perform private.money_post(c.account_id, -amt, 'sc_payout_' || left(r.owner_id::text, 8), 'w' || w, null, jsonb_build_object('companyID', c.id));
    perform private.sc_give(r.owner_id, amt, c.currency, 'shared_company_profit', c.id::text || ':' || w, 'Profit share: ' || c.name, jsonb_build_object('companyID', c.id, 'week', w));
    sent := sent + amt;
  end loop;
  return sent;
end $$;

create function private.sc_auto_run(c public.shared_companies, w int) returns void language plpgsql security definer set search_path = '' as $$
declare t private.shared_company_trades := private.sc_trade(c.trade_id); want int; uc numeric := private.sc_unit_cost(c); ref numeric := private.sc_ref_price(c); units int;
begin
  if not exists (select 1 from public.shared_company_decisions where company_id = c.id and week = w and kind = 'price') then
    insert into public.shared_company_decisions (company_id, week, kind, args, by_id) values (c.id, w, 'price', jsonb_build_object('price', round(ref * 1.05, 2)), private.sc_runner(c.id));
  end if;
  want := least(private.sc_capacity(c), private.sc_demand(c)) * 2;
  units := greatest(0, want - c.stock);
  units := least(units, floor(greatest(0, private.sc_balance(c) * 0.5) / uc)::int);
  if units > 0 and units * uc <= private.sc_spend_limit(c) and not exists (select 1 from public.shared_company_decisions where company_id = c.id and week = w and kind = 'stock') then
    insert into public.shared_company_decisions (company_id, week, kind, args, by_id) values (c.id, w, 'stock', jsonb_build_object('units', units), private.sc_runner(c.id));
  end if;
end $$;

create function private.sc_tick_company(cid uuid, w int) returns void language plpgsql security definer set search_path = '' as $$
declare c public.shared_companies; t private.shared_company_trades; f numeric; demand int; cap int; sales int; revenue numeric; avg_cost numeric; cogs numeric; wages numeric := 0; rent numeric := 0; mkt numeric := 0;
        interest numeric; profit numeric; payout numeric; mgr numeric := 0; bal numeric; want_wages numeric; short boolean := false; runner uuid; stocked_out boolean;
begin
  select * into c from public.shared_companies where id = cid for update;
  if c.status = 'closed' or c.last_week >= w then return; end if;
  runner := private.sc_runner(cid);
  if private.is_computer(runner) then perform private.sc_auto_run(c, w); end if;
  c := private.sc_apply_decisions(c, w);
  t := private.sc_trade(c.trade_id);
  f := private.market_fx(c.currency);
  demand := private.sc_demand(c);
  cap := private.sc_capacity(c);
  sales := least(demand, cap, c.stock);
  revenue := round(sales * c.price, 2);
  avg_cost := case when c.stock > 0 then c.stock_cost / c.stock else 0 end;
  cogs := round(least(c.stock_cost, sales * avg_cost), 2);
  if revenue > 0 then perform private.money_post(c.account_id, revenue, 'sc_sales', 'w' || w); end if;
  want_wages := round(c.staff * t.wage_week_nok / f, 2);
  wages := private.sc_pay_cost(c, want_wages, 'sc_wages', w);
  if c.manager_id is not null and c.manager_wage > 0 then
    mgr := private.sc_pay_cost(c, c.manager_wage, 'sc_manager', w);
    if mgr > 0 then perform private.sc_give(c.manager_id, mgr, c.currency, 'shared_company_wage', c.id::text || ':' || w, 'Manager pay: ' || c.name, jsonb_build_object('companyID', c.id)); end if;
    wages := wages + mgr;
  end if;
  rent := private.sc_pay_cost(c, round(c.premises_level * t.rent_week_nok / f, 2), 'sc_rent', w);
  interest := private.sc_run_loans(c, w);
  mkt := case when c.marketing > 0 and private.sc_balance(c) >= c.marketing then private.sc_pay_cost(c, c.marketing, 'sc_marketing', w) else 0 end;
  short := wages < want_wages + case when c.manager_id is not null then c.manager_wage else 0 end or rent < round(c.premises_level * t.rent_week_nok / f, 2);
  profit := revenue - cogs - wages - rent - mkt - interest;
  stocked_out := sales < demand and sales >= c.stock;
  c.stock := c.stock - sales;
  c.stock_cost := greatest(0, c.stock_cost - cogs);
  if c.stock = 0 then c.stock_cost := 0; end if;
  if stocked_out then c.reputation := greatest(0, c.reputation - 2);
  elsif sales >= demand then c.reputation := least(100, c.reputation + 1);
  end if;
  if short then
    c.distress_weeks := c.distress_weeks + 1;
    c.staff := greatest(0, c.staff - 1);
    c.reputation := greatest(0, c.reputation - 4);
  else
    c.distress_weeks := 0;
  end if;
  payout := private.sc_pay_out(c, w, profit);
  bal := private.sc_balance(c);
  update public.shared_companies set stock = c.stock, stock_cost = c.stock_cost, staff = c.staff, price = c.price, marketing = c.marketing, reputation = c.reputation,
    distress_weeks = c.distress_weeks, last_week = w, updated_at = now() where id = cid;
  insert into public.shared_company_books (company_id, week, demand, sales, revenue, cogs, wages, rent, marketing, interest, profit, payout, cash_after)
    values (cid, w, demand, sales, revenue, cogs, wages, rent, mkt, interest, profit, payout, bal);
  delete from public.shared_company_decisions where company_id = cid and week <= w - 8;
  delete from public.shared_company_books where company_id = cid and week <= w - 200;
  if payout > 0 then perform private.sc_notice_owners(cid, 'payout', c.name || ': profit paid out', 'Your share of this week''s profit has been paid to your account.', false); end if;
  if c.distress_weeks >= private.sc_num('distress.weeks_close') then perform private.sc_close(cid, 'The company could not pay its running costs for weeks and was closed.');
  elsif exists (select 1 from public.shared_company_loans where company_id = cid and missed >= private.sc_num('loan.missed_weeks_close')) then perform private.sc_close(cid, 'The bank closed the company after missed loan payments.');
  end if;
end $$;

create function private.sc_tick() returns integer language plpgsql security definer set search_path = '' as $$
declare w int := private.sc_week(); r record; n int := 0;
begin
  for r in select id, last_week from public.shared_companies where status <> 'closed' and last_week < w order by last_week, id loop
    begin
      perform private.sc_tick_company(r.id, r.last_week + 1);
      n := n + 1;
    exception when others then
      raise warning 'shared company % tick failed: %', r.id, sqlerrm;
    end;
  end loop;
  return n;
end $$;

create function private.sc_validate_decision(c public.shared_companies, p_kind text, p_args jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare ref numeric := private.sc_ref_price(c); v numeric; n int; uc numeric := private.sc_unit_cost(c); cap_marketing numeric := ref * 400;
begin
  if p_args is null or jsonb_typeof(p_args) <> 'object' then raise exception 'invalid_decision' using errcode = 'P0001'; end if;
  if p_kind = 'price' then
    if jsonb_typeof(p_args -> 'price') <> 'number' then raise exception 'invalid_decision' using errcode = 'P0001'; end if;
    v := round((p_args ->> 'price')::numeric, 2);
    if v < ref * private.sc_num('price.min_mult') or v > ref * private.sc_num('price.max_mult') then raise exception 'price_out_of_band' using errcode = 'P0001'; end if;
    return jsonb_build_object('price', v);
  elsif p_kind = 'staff' then
    if jsonb_typeof(p_args -> 'staff') <> 'number' then raise exception 'invalid_decision' using errcode = 'P0001'; end if;
    n := (p_args ->> 'staff')::numeric::int;
    if n < 0 or n > private.sc_num('staff.max_per_level') * c.premises_level then raise exception 'staff_out_of_range' using errcode = 'P0001'; end if;
    return jsonb_build_object('staff', n);
  elsif p_kind = 'marketing' then
    if jsonb_typeof(p_args -> 'amount') <> 'number' then raise exception 'invalid_decision' using errcode = 'P0001'; end if;
    v := round((p_args ->> 'amount')::numeric, 2);
    if v < 0 or v > cap_marketing then raise exception 'marketing_out_of_range' using errcode = 'P0001'; end if;
    if v > private.sc_spend_limit(c) then raise exception 'needs_vote' using errcode = 'P0001'; end if;
    return jsonb_build_object('amount', v);
  elsif p_kind = 'stock' then
    if jsonb_typeof(p_args -> 'units') <> 'number' then raise exception 'invalid_decision' using errcode = 'P0001'; end if;
    n := (p_args ->> 'units')::numeric::int;
    if n < 0 or n > private.sc_storage(c) then raise exception 'stock_out_of_range' using errcode = 'P0001'; end if;
    if n * uc > private.sc_spend_limit(c) then raise exception 'needs_vote' using errcode = 'P0001'; end if;
    return jsonb_build_object('units', n);
  end if;
  raise exception 'unknown_decision' using errcode = 'P0001';
end $$;

create function public.shared_decide(p_company uuid, p_kind text, p_args jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); c public.shared_companies; clean jsonb; w int := private.sc_week() + 1;
begin
  perform private.require_free(uid, 'trade');
  select * into c from public.shared_companies where id = p_company for share;
  if not found or c.status = 'closed' then raise exception 'unknown_company' using errcode = 'P0001'; end if;
  if private.sc_runner(p_company) is distinct from uid then raise exception 'not_runner' using errcode = 'P0001'; end if;
  perform private.supply_limit(uid, 'sc_decide', private.sc_num('decide.per_day')::int);
  clean := private.sc_validate_decision(c, p_kind, p_args);
  insert into public.shared_company_decisions (company_id, week, kind, args, by_id) values (p_company, w, p_kind, clean, uid)
    on conflict (company_id, week, kind) do update set args = excluded.args, by_id = excluded.by_id, created_at = now();
  return jsonb_build_object('week', w, 'kind', p_kind, 'args', clean);
end $$;

create function private.sc_owner_json(cid uuid) returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('ownerID', o.owner_id, 'name', private.display_name(o.owner_id), 'shares', o.shares,
    'percent', round(o.shares::numeric * 100 / private.sc_total_shares(), 2)) order by o.shares desc, o.owner_id), '[]'::jsonb)
    from public.shared_company_owners o where o.company_id = cid;
$$;

create function private.sc_json(c public.shared_companies, viewer uuid) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare mine int := coalesce((select shares from public.shared_company_owners where company_id = c.id and owner_id = viewer), 0); w int := private.sc_week(); b public.shared_company_books;
begin
  select * into b from public.shared_company_books where company_id = c.id order by week desc limit 1;
  return jsonb_build_object('id', c.id, 'name', c.name, 'tradeID', c.trade_id, 'cityID', c.city_id, 'countryCode', c.country_code, 'currency', c.currency, 'status', c.status,
    'cash', private.sc_balance(c), 'value', round(private.sc_value(c), 2), 'loans', private.sc_loans_left(c.id), 'price', c.price, 'refPrice', round(private.sc_ref_price(c), 2),
    'unitCost', round(private.sc_unit_cost(c), 2), 'stock', c.stock, 'storage', private.sc_storage(c), 'staff', c.staff, 'marketing', c.marketing, 'machines', c.machines,
    'premisesLevel', c.premises_level, 'reputation', c.reputation, 'runnerID', private.sc_runner(c.id), 'runnerName', private.display_name(private.sc_runner(c.id)),
    'managerID', c.manager_id, 'managerWage', c.manager_wage, 'myShares', mine, 'myPercent', round(mine::numeric * 100 / private.sc_total_shares(), 2),
    'totalShares', private.sc_total_shares(), 'spendLimit', round(private.sc_spend_limit(c), 2), 'salePrice', c.sale_price, 'serverWeek', w, 'lastWeek', c.last_week,
    'nextTickAt', (floor(extract(epoch from private.sc_now()) / 86400) + 1) * 86400,
    'owners', private.sc_owner_json(c.id),
    'lastBooks', case when b.week is null then null else jsonb_build_object('week', b.week, 'sales', b.sales, 'demand', b.demand, 'revenue', b.revenue, 'cogs', b.cogs, 'wages', b.wages,
      'rent', b.rent, 'marketing', b.marketing, 'interest', b.interest, 'profit', b.profit, 'payout', b.payout) end,
    'queued', coalesce((select jsonb_object_agg(d.kind, d.args) from public.shared_company_decisions d where d.company_id = c.id and d.week = w + 1), '{}'::jsonb));
end $$;

create function public.shared_my_companies() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(private.sc_json(c, uid) order by c.created_at desc) from public.shared_companies c
                    where private.sc_is_owner(c.id, uid) and c.status <> 'closed'), '[]'::jsonb);
end $$;

create function public.shared_company_books(p_company uuid, p_limit int default 12) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if not private.sc_is_owner(p_company, uid) then raise exception 'not_owner' using errcode = 'P0001'; end if;
  return coalesce((select jsonb_agg(to_jsonb(b) - 'company_id' - 'created_at' order by b.week desc) from (select * from public.shared_company_books
    where company_id = p_company order by week desc limit least(52, greatest(1, coalesce(p_limit, 12)))) b), '[]'::jsonb);
end $$;

create function public.shared_notices(p_limit int default 30) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  return coalesce((select jsonb_agg(jsonb_build_object('id', n.id, 'companyID', n.company_id, 'kind', n.kind, 'title', n.title, 'body', n.body,
    'at', extract(epoch from n.created_at), 'read', n.read_at is not null) order by n.id desc)
    from (select * from public.shared_company_notices where user_id = uid order by id desc limit least(100, greatest(1, coalesce(p_limit, 30)))) n), '[]'::jsonb);
end $$;

create function public.shared_notices_read(p_up_to bigint) returns void language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  update public.shared_company_notices set read_at = now() where user_id = uid and id <= p_up_to and read_at is null;
end $$;

revoke all on function public.shared_decide(uuid, text, jsonb), public.shared_my_companies(), public.shared_company_books(uuid, int), public.shared_notices(int), public.shared_notices_read(bigint) from public, anon;
grant execute on function public.shared_decide(uuid, text, jsonb), public.shared_my_companies(), public.shared_company_books(uuid, int), public.shared_notices(int), public.shared_notices_read(bigint) to authenticated;
revoke all on function private.sc_num(text), private.sc_now(), private.sc_week(), private.sc_trade(text), private.sc_balance(public.shared_companies), private.sc_runner(uuid), private.sc_give(uuid, numeric, text, text, text, text, jsonb),
  private.sc_take(uuid, numeric, text, text, text, text, jsonb), private.sc_notice(uuid, uuid, text, text, text, boolean), private.sc_notice_owners(uuid, text, text, text, boolean),
  private.sc_value(public.shared_companies), private.sc_close(uuid, text), private.sc_tick_company(uuid, int), private.sc_tick(), private.sc_json(public.shared_companies, uuid),
  private.sc_pay_out(public.shared_companies, int, numeric), private.sc_validate_decision(public.shared_companies, text, jsonb) from public, anon, authenticated;

insert into public.job_runs (name, every) values ('shared_companies', interval '5 minutes') on conflict (name) do nothing;

create function private.sc_run() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.sc_tick();
end $$;
revoke all on function private.sc_run() from public, anon, authenticated;

do $$
declare def text := pg_get_functiondef('private.run_due_jobs()'::regprocedure);
        marker text := $a$      elsif j.name = 'computer_players' then perform private.cp_run_all();
$a$;
begin
  if position(marker in def) = 0 then raise exception 'run_due_jobs has changed'; end if;
  execute replace(def, marker, marker || $a$      elsif j.name = 'shared_companies' then perform private.sc_run();
$a$);
end $$;
