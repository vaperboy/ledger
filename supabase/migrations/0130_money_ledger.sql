create table public.money_accounts (
  id uuid primary key default gen_random_uuid(),
  owner_kind text not null check (owner_kind in ('player', 'company')),
  owner_id uuid not null,
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  balance numeric(20, 2) not null default 0 check (balance >= 0 and balance <= 100000000000000),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (owner_kind, owner_id)
);

create table public.money_entries (
  id bigint generated always as identity primary key,
  account_id uuid not null references public.money_accounts (id) on delete cascade,
  delta numeric(20, 2) not null check (delta <> 0),
  balance_after numeric(20, 2) not null check (balance_after >= 0),
  kind text not null check (char_length(kind) between 1 and 40),
  ref text not null check (char_length(ref) between 1 and 120),
  counter_account uuid,
  meta jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (account_id, kind, ref)
);
create index money_entries_account on public.money_entries (account_id, id desc);
create index money_entries_kind on public.money_entries (account_id, kind, created_at desc);

alter table public.money_accounts enable row level security;
alter table public.money_entries enable row level security;
revoke all on public.money_accounts, public.money_entries from anon, authenticated;
grant select on public.money_accounts, public.money_entries to authenticated;
create policy money_accounts_own on public.money_accounts for select to authenticated
  using (owner_kind = 'player' and owner_id = (select auth.uid()));
create policy money_entries_own on public.money_entries for select to authenticated
  using (exists (select 1 from public.money_accounts a where a.id = account_id and a.owner_kind = 'player' and a.owner_id = (select auth.uid())));

insert into public.player_market_rules (key, value, minimum, maximum) values
  ('wallet.deposit_day_nok', 250000, 0, 1000000000),
  ('wallet.deposit_day_share', 0.02, 0, 1),
  ('wallet.withdraw_hold_hours', 0, 0, 168),
  ('wallet.max_balance_nok', 100000000000, 1000, 100000000000000)
on conflict (key) do nothing;

create function private.settle_raw(uid uuid, amount numeric, currency text, kind text, ref text, label text, meta jsonb default '{}'::jsonb) returns void
language sql security definer set search_path = '' as $$
  insert into public.settlements (recipient_id, amount, currency, kind, ref, label, meta)
  select uid, round(amount, 2), currency, kind, coalesce(ref, ''), coalesce(label, ''), coalesce(meta, '{}'::jsonb)
   where not exists (select 1 from public.profiles where id = uid and is_bot);
$$;

create function private.is_computer(uid uuid) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (select 1 from private.computer_players where user_id = uid);
$$;

create function private.fx_convert(amount numeric, from_cur text, to_cur text) returns numeric language sql immutable set search_path = '' as $$
  select amount * private.market_fx(from_cur) / private.market_fx(to_cur);
$$;

create function private.wallet_currency(uid uuid) returns text language sql stable security definer set search_path = '' as $$
  select coalesce(
    (select a.currency from public.money_accounts a where a.owner_kind = 'player' and a.owner_id = uid),
    (select p.currency from public.player_accounts p where p.owner_id = uid),
    (select private.country_currency(f.country_code) from public.profiles f where f.id = uid),
    'NOK');
$$;

create function private.money_account_for(p_kind text, p_owner uuid, p_currency text) returns uuid language plpgsql security definer set search_path = '' as $$
declare id uuid;
begin
  select a.id into id from public.money_accounts a where a.owner_kind = p_kind and a.owner_id = p_owner;
  if id is not null then return id; end if;
  insert into public.money_accounts (owner_kind, owner_id, currency) values (p_kind, p_owner, p_currency)
    on conflict (owner_kind, owner_id) do nothing returning public.money_accounts.id into id;
  if id is null then select a.id into id from public.money_accounts a where a.owner_kind = p_kind and a.owner_id = p_owner; end if;
  return id;
end $$;

create function private.money_wallet(uid uuid) returns uuid language plpgsql security definer set search_path = '' as $$
begin
  return private.money_account_for('player', uid, private.wallet_currency(uid));
end $$;

create function private.money_post(p_account uuid, p_delta numeric, p_kind text, p_ref text, p_counter uuid default null, p_meta jsonb default '{}'::jsonb) returns numeric
language plpgsql security definer set search_path = '' as $$
declare a public.money_accounts; nb numeric; got int;
begin
  if p_delta is null or p_delta = 0 or p_delta <> round(p_delta, 2) then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  select * into a from public.money_accounts where id = p_account for update;
  if not found then raise exception 'unknown_account' using errcode = 'P0001'; end if;
  nb := a.balance + p_delta;
  if nb < 0 then raise exception 'insufficient_funds' using errcode = 'P0001', detail = a.balance::text; end if;
  if nb > 100000000000000 then raise exception 'balance_limit' using errcode = 'P0001'; end if;
  insert into public.money_entries (account_id, delta, balance_after, kind, ref, counter_account, meta)
    values (p_account, p_delta, nb, p_kind, p_ref, p_counter, coalesce(p_meta, '{}'::jsonb)) on conflict (account_id, kind, ref) do nothing;
  get diagnostics got = row_count;
  if got = 0 then raise exception 'duplicate_entry' using errcode = 'P0001'; end if;
  update public.money_accounts set balance = nb, updated_at = now() where id = p_account;
  if a.owner_kind = 'player' then
    update public.player_accounts set cash = nb, updated_at = now() where owner_id = a.owner_id;
  end if;
  return nb;
end $$;

create function private.money_transfer(p_from uuid, p_to uuid, p_amount numeric, p_kind text, p_ref text, p_meta jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_from = p_to then raise exception 'invalid_transfer' using errcode = 'P0001'; end if;
  if p_amount is null or p_amount <= 0 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  perform 1 from public.money_accounts where id in (p_from, p_to) order by id for update;
  perform private.money_post(p_from, -p_amount, p_kind, p_ref, p_to, p_meta);
  perform private.money_post(p_to, p_amount, p_kind, p_ref, p_from, p_meta);
end $$;

create function private.money_balance(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select a.balance from public.money_accounts a where a.owner_kind = 'player' and a.owner_id = uid), 0);
$$;

create function private.pay_player(p_payer uuid, p_payee uuid, p_amount numeric, p_cur text, p_kind text, p_ref text, p_meta jsonb default '{}'::jsonb) returns numeric
language plpgsql security definer set search_path = '' as $$
declare pa uuid; pb uuid; ca text; cb text; debit numeric; credit numeric;
begin
  if p_amount is null or p_amount <= 0 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  if p_payer = p_payee then raise exception 'invalid_transfer' using errcode = 'P0001'; end if;
  pa := private.money_wallet(p_payer);
  pb := private.money_wallet(p_payee);
  select currency into ca from public.money_accounts where id = pa;
  select currency into cb from public.money_accounts where id = pb;
  debit := ceil(private.fx_convert(p_amount, p_cur, ca) * 100) / 100;
  credit := floor(private.fx_convert(p_amount, p_cur, cb) * 100) / 100;
  if debit <= 0 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  perform 1 from public.money_accounts where id in (pa, pb) order by id for update;
  perform private.money_post(pa, -debit, p_kind, p_ref, pb, p_meta || jsonb_build_object('currency', p_cur, 'amount', p_amount));
  if credit > 0 then perform private.money_post(pb, credit, p_kind, p_ref, pa, p_meta || jsonb_build_object('currency', p_cur, 'amount', p_amount)); end if;
  return debit;
end $$;

create function private.credit_player(p_payee uuid, p_amount numeric, p_cur text, p_kind text, p_ref text, p_source uuid default null, p_meta jsonb default '{}'::jsonb) returns numeric
language plpgsql security definer set search_path = '' as $$
declare pb uuid; cb text; credit numeric;
begin
  pb := private.money_wallet(p_payee);
  select currency into cb from public.money_accounts where id = pb;
  credit := floor(private.fx_convert(p_amount, p_cur, cb) * 100) / 100;
  if credit <= 0 then return 0; end if;
  perform private.money_post(pb, credit, p_kind, p_ref, p_source, p_meta || jsonb_build_object('currency', p_cur, 'amount', p_amount));
  return credit;
end $$;

create function private.debit_player(p_payer uuid, p_amount numeric, p_cur text, p_kind text, p_ref text, p_meta jsonb default '{}'::jsonb) returns numeric
language plpgsql security definer set search_path = '' as $$
declare pa uuid; ca text; debit numeric;
begin
  pa := private.money_wallet(p_payer);
  select currency into ca from public.money_accounts where id = pa;
  debit := ceil(private.fx_convert(p_amount, p_cur, ca) * 100) / 100;
  if debit <= 0 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  perform private.money_post(pa, -debit, p_kind, p_ref, null, p_meta || jsonb_build_object('currency', p_cur, 'amount', p_amount));
  return debit;
end $$;

create function private.holdings_value_nok(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(h.value), 0) * private.market_fx(coalesce((select p.currency from public.player_accounts p where p.owner_id = uid), private.wallet_currency(uid)))
    from public.player_holdings h where h.owner_id = uid;
$$;

create function private.server_net_worth_nok(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select a.balance * private.market_fx(a.currency) from public.money_accounts a where a.owner_kind = 'player' and a.owner_id = uid), 0)
       + private.holdings_value_nok(uid);
$$;

create function private.deposit_room_nok(uid uuid) returns numeric language plpgsql stable security definer set search_path = '' as $$
declare cap numeric; used numeric; a uuid;
begin
  cap := private.pm_num('wallet.deposit_day_nok') + private.pm_num('wallet.deposit_day_share') * greatest(0, private.server_net_worth_nok(uid));
  select a2.id into a from public.money_accounts a2 where a2.owner_kind = 'player' and a2.owner_id = uid;
  select coalesce(sum(e.delta * private.market_fx(m.currency)), 0) into used
    from public.money_entries e join public.money_accounts m on m.id = e.account_id
   where e.account_id = a and e.kind = 'wallet_deposit' and e.created_at > now() - interval '24 hours';
  return greatest(0, cap - used);
end $$;

create function public.wallet_state() returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player(); a public.money_accounts;
begin
  select * into a from public.money_accounts where owner_kind = 'player' and owner_id = uid;
  return jsonb_build_object('currency', coalesce(a.currency, private.wallet_currency(uid)), 'balance', coalesce(a.balance, 0),
    'depositRoom', round(private.deposit_room_nok(uid) / private.market_fx(coalesce(a.currency, private.wallet_currency(uid))), 2),
    'netWorth', round(private.server_net_worth_nok(uid) / private.market_fx(coalesce(a.currency, private.wallet_currency(uid))), 2));
end $$;

create function public.wallet_deposit(p_amount numeric, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); w uuid; a public.money_accounts; room numeric; nb numeric; prior public.money_entries; amt numeric;
begin
  perform private.require_free(uid, 'trade');
  if p_request is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_amount is null or p_amount <= 0 or p_amount > 100000000000000 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  amt := round(p_amount, 2);
  if amt <= 0 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('wallet:' || uid::text, 0));
  w := private.money_wallet(uid);
  select * into prior from public.money_entries where account_id = w and kind = 'wallet_deposit' and ref = p_request::text;
  if found then
    return jsonb_build_object('balance', prior.balance_after, 'deposited', prior.delta, 'duplicate', true);
  end if;
  select * into a from public.money_accounts where id = w;
  room := private.deposit_room_nok(uid);
  if amt * private.market_fx(a.currency) > room + 0.005 then raise exception 'deposit_limit' using errcode = 'P0001', detail = round(room / private.market_fx(a.currency), 2)::text; end if;
  if (a.balance + amt) * private.market_fx(a.currency) > private.pm_num('wallet.max_balance_nok') then raise exception 'balance_limit' using errcode = 'P0001'; end if;
  nb := private.money_post(w, amt, 'wallet_deposit', p_request::text);
  return jsonb_build_object('balance', nb, 'deposited', amt, 'duplicate', false);
end $$;

create function public.wallet_withdraw(p_amount numeric, p_request uuid) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); w uuid; a public.money_accounts; nb numeric; prior public.money_entries; amt numeric;
begin
  perform private.require_free(uid, 'trade');
  if p_request is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if p_amount is null or p_amount <= 0 or p_amount > 100000000000000 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  amt := round(p_amount, 2);
  if amt <= 0 then raise exception 'invalid_amount' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('wallet:' || uid::text, 0));
  w := private.money_wallet(uid);
  select * into prior from public.money_entries where account_id = w and kind = 'wallet_withdraw' and ref = p_request::text;
  if found then
    return jsonb_build_object('balance', prior.balance_after, 'withdrawn', -prior.delta, 'duplicate', true);
  end if;
  select * into a from public.money_accounts where id = w;
  nb := private.money_post(w, -amt, 'wallet_withdraw', p_request::text);
  perform private.settle_raw(uid, amt, a.currency, 'wallet_withdraw', p_request::text, 'Moved from your online account.',
    jsonb_build_object('title', 'Online account', 'tone', 'n', 'requestID', p_request));
  return jsonb_build_object('balance', nb, 'withdrawn', amt, 'duplicate', false);
end $$;

revoke all on function private.settle_raw(uuid, numeric, text, text, text, text, jsonb), private.is_computer(uuid), private.fx_convert(numeric, text, text), private.wallet_currency(uuid), private.money_account_for(text, uuid, text),
  private.money_wallet(uuid), private.money_post(uuid, numeric, text, text, uuid, jsonb), private.money_transfer(uuid, uuid, numeric, text, text, jsonb),
  private.money_balance(uuid), private.pay_player(uuid, uuid, numeric, text, text, text, jsonb), private.credit_player(uuid, numeric, text, text, text, uuid, jsonb),
  private.debit_player(uuid, numeric, text, text, text, jsonb), private.holdings_value_nok(uuid), private.server_net_worth_nok(uuid), private.deposit_room_nok(uuid)
  from public, anon, authenticated;
revoke all on function public.wallet_state(), public.wallet_deposit(numeric, uuid), public.wallet_withdraw(numeric, uuid) from public, anon;
grant execute on function public.wallet_state(), public.wallet_deposit(numeric, uuid), public.wallet_withdraw(numeric, uuid) to authenticated;

do $$
declare ops text := pg_get_functiondef('private.money_ops()'::regprocedure); marker text := $a$array['market_buy',$a$;
        def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        dmarker text := $a$    else raise exception 'unknown_action' using errcode = 'P0001';
$a$;
        dadded text := $a$    when 'wallet_deposit' then r := public.wallet_deposit((a ->> 'amount')::numeric, md5(p_request)::uuid);
    when 'wallet_withdraw' then r := public.wallet_withdraw((a ->> 'amount')::numeric, md5(p_request)::uuid);
$a$;
begin
  if position(marker in ops) = 0 then raise exception 'money_ops has changed'; end if;
  if position(dmarker in def) = 0 then raise exception 'dispatch has changed'; end if;
  execute replace(ops, marker, $a$array['wallet_deposit', 'wallet_withdraw', 'market_buy',$a$);
  execute replace(def, dmarker, dadded || dmarker);
end $$;
