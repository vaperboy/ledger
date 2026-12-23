alter table public.player_accounts add column sync_seq bigint not null default 0, add column claim_cash numeric(20, 2), add column claim_tracked boolean not null default false;

create function private.rewrite(fn text, pairs text[]) returns void language plpgsql set search_path = '' as $$
declare def text; i int := 1;
begin
  select pg_get_functiondef(p.oid) into strict def from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname || '.' || p.proname = fn;
  while i < array_length(pairs, 1) loop
    if position(pairs[i] in def) = 0 then raise exception '% has changed: %', fn, pairs[i]; end if;
    def := replace(def, pairs[i], pairs[i + 1]);
    i := i + 2;
  end loop;
  execute def;
end $$;

create function private.settle_local(uid uuid, amount numeric, currency text, kind text, ref text, label text, meta jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if amount = 0 or private.is_computer(uid) or exists (select 1 from public.profiles p where p.id = uid and p.is_bot) then
    perform private.settle(uid, amount, currency, kind, ref, label, meta);
    return;
  end if;
  perform private.settle(uid, round(private.fx_convert(amount, currency, 'NOK'), 2), private.wallet_currency(uid), kind, ref, label, meta);
end $$;

create function private.settle_company(uid uuid, amount numeric, currency text, kind text, ref text, label text, meta jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if amount < 0 and not private.wallet_can_pay(uid, -amount, currency) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.settle_raw(uid, round(amount, 2), currency, kind, ref, label, meta);
end $$;

revoke all on function private.settle_local(uuid, numeric, text, text, text, text, jsonb), private.settle_company(uuid, numeric, text, text, text, text, jsonb) from public, anon, authenticated;

create or replace function private.wallet_in(uid uuid, cur text) returns numeric language sql stable security definer set search_path = '' as $$
  select greatest(0, floor(private.money_balance(uid) / private.market_fx(cur) * 100) / 100);
$$;

create or replace function private.pm_rent_cash(tenant uuid, cur text) returns numeric language sql stable security definer set search_path = '' as $$
  select case when private.is_computer(tenant) then null else greatest(0, private.money_balance(tenant)) end;
$$;

create or replace function private.holdings_value_nok(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce(sum(h.value), 0) from public.player_holdings h where h.owner_id = uid;
$$;

create or replace function private.server_net_worth_nok(uid uuid) returns numeric language sql stable security definer set search_path = '' as $$
  select coalesce((select a.balance from public.money_accounts a where a.owner_kind = 'player' and a.owner_id = uid), 0)
       + private.holdings_value_nok(uid) + private.company_profit_value_nok(uid);
$$;

select private.rewrite('private.company_profit_value_nok', array['a.balance * private.market_fx(a.currency)', 'a.balance']);

select private.rewrite('private.company_records_apply', array['private.market_fx(coalesce(cur, ''NOK''))', '1']);

select private.rewrite('private.holdings_register', array['fx := private.market_fx(cur);', 'fx := 1;']);

select private.rewrite('private.deposit_room_nok', array['sum(e.delta * private.market_fx(m.currency))', 'sum(e.delta)']);

select private.rewrite('public.wallet_state', array['round(private.deposit_room_nok(uid) / private.market_fx(coalesce(a.currency, private.wallet_currency(uid))), 2)', 'round(private.deposit_room_nok(uid), 2)', 'round(private.server_net_worth_nok(uid) / private.market_fx(coalesce(a.currency, private.wallet_currency(uid))), 2)', 'round(private.server_net_worth_nok(uid), 2)']);

select private.rewrite('public.publish_leaderboard', array['round(private.server_net_worth_nok(uid) / private.market_fx(cur), 2)', 'round(private.server_net_worth_nok(uid), 2)', 'sum(e.delta * private.market_fx(m.currency))', 'sum(e.delta)', 'nw - funding / private.market_fx(cur)', 'nw - funding']);

select private.rewrite('public.publish_company_listing', array['private.server_nw_in(uid, p_currency)', 'private.server_nw_in(uid, ''NOK'')']);

select private.rewrite('public.report_company_cash', array['private.wallet_in(uid, l.currency)', 'private.wallet_in(uid, ''NOK'')']);

select private.rewrite('private.bound_offer_cash', array['(select l.currency from public.company_listings l where l.id = new.listing_id)', '''NOK''']);

select private.rewrite('private.auction_finish', array['private.wallet_can_pay(lead.bidder_id, lead.amount, a.currency)', 'private.wallet_can_pay(lead.bidder_id, lead.amount, ''NOK'')']);

select private.rewrite('public.buy_company_listing', array['private.wallet_can_pay(uid, l.ask + tax, bc)', 'private.wallet_can_pay(uid, l.ask + tax, ''NOK'')']);

CREATE OR REPLACE FUNCTION public.sync_player_account(p_account jsonb, p_holdings jsonb DEFAULT '[]'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare records jsonb; uid uuid := private.require_player(); cur public.player_accounts; wk int; w uuid; wa public.money_accounts; claimed_grace int; new_grace int; reg jsonb; nw numeric; lv int; claim numeric; delta numeric; cap numeric; weeks int; grant_kind text; applied numeric := 0; limited boolean := false; tracked boolean; base numeric;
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
  claim := round(private.pa_number(p_account, 'cash', -1000000000000, 10000000000000), 2);
  tracked := coalesce(jsonb_typeof(p_account -> 'ack') = 'number', false);
  weeks := greatest(1, wk - cur.game_week);
  if not cur.based then
    select c.amount into cur.base_cash from private.start_cash c where c.country_code = (select p.country_code from public.profiles p where p.id = uid);
    cur.base_cash := coalesce(cur.base_cash, private.pm_num('wallet.start_nok'));
    if not exists (select 1 from public.money_entries e where e.account_id = w and e.kind = 'start_cash') and cur.base_cash > 0 then
      perform private.money_post(w, cur.base_cash, 'start_cash', 'start');
      select * into wa from public.money_accounts where id = w;
    end if;
  end if;
  nw := private.server_net_worth_nok(uid);
  base := cur.base_cash;
  if tracked and cur.claim_tracked and (p_account ->> 'ack')::numeric <> cur.sync_seq then base := cur.claim_cash; end if;
  delta := claim - base;
  cap := weeks * (private.pm_num('week.profit_base_nok') + private.pm_num('week.profit_share') * greatest(0, nw));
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
  nw := private.server_net_worth_nok(uid);
  update public.player_accounts set currency = wa.currency, cash = wa.balance, net_worth = round(nw, 2),
      loan_total = round(private.pa_number(p_account, 'loanTotal', 0, 10000000000000, 0), 2), loan_count = private.pa_number(p_account, 'loanCount', 0, 500, 0)::int,
      tax_owed = round(private.pa_number(p_account, 'taxOwed', 0, 10000000000000, 0), 2), wage_shortfall = round(private.pa_number(p_account, 'wageShortfall', 0, 10000000000000, 0), 2),
      grace_week = new_grace, game_week = wk, base_cash = wa.balance, based = true, sync_seq = cur.sync_seq + 1, claim_cash = claim, claim_tracked = tracked,
      grace_changed_at = case when new_grace <> cur.grace_week then now() else cur.grace_changed_at end,
      updated_at = now()
   where owner_id = uid;
  lv := private.refresh_level(uid);
  return jsonb_build_object('accepted', true, 'stale', false, 'limited', limited, 'cash', wa.balance, 'currency', wa.currency, 'netWorth', round(nw, 2), 'level', lv, 'holdings', reg, 'sync', cur.sync_seq + 1);
end $function$;

select private.rewrite('private.jv_join', array['private.settle(invitee,', 'private.settle_local(invitee,', 'private.settle(v.chair_id,', 'private.settle_company(v.chair_id,']);

select private.rewrite('private.jv_apply', array['private.settle(r.member_id,', 'private.settle_local(r.member_id,', 'private.settle(v.chair_id,', 'private.settle_company(v.chair_id,']);

select private.rewrite('public.pay_venture_dividend', array['private.settle(r.member_id,', 'private.settle_local(r.member_id,', 'private.settle(v.chair_id,', 'private.settle_company(v.chair_id,']);

select private.rewrite('public.leave_venture', array['private.settle(uid,', 'private.settle_local(uid,', 'private.settle(v.chair_id,', 'private.settle_company(v.chair_id,']);

select private.rewrite('private.jv_buyback_settle', array['private.settle(o.seller_id,', 'private.settle_local(o.seller_id,', 'private.settle(o.buyer_id,', 'private.settle_company(o.buyer_id,']);

select private.rewrite('private.acct_settle', array['private.settle(r.member_id,', 'private.settle_local(r.member_id,']);

select private.rewrite('public.place_exchange_order', array['private.settle(', 'private.settle_local(']);

select private.rewrite('private.exchange_match', array['private.settle(', 'private.settle_local(']);

select private.rewrite('private.acct_exchange_buyout', array['private.settle(', 'private.settle_local(']);

select private.rewrite('public.list_on_exchange', array['private.settle(', 'private.settle_local(']);

select private.rewrite('private.run_supply_week', array['private.settle(', 'private.settle_local(']);

select private.rewrite('public.end_supply_contract', array['private.settle(', 'private.settle_local(']);

select private.rewrite('public.end_supply_as_supplier', array['private.settle(', 'private.settle_local(']);

select private.rewrite('private.pm_settle_period', array['pm_note(r.landlord_id, paid, r.currency,', 'pm_note(r.landlord_id, paid, private.wallet_currency(r.landlord_id),', 'pm_note(r.tenant_id, -paid, r.currency,', 'pm_note(r.tenant_id, -paid, private.wallet_currency(r.tenant_id),']);

select private.rewrite('public.player_market_start_lease', array['pm_note(l.seller_id, l.unit_price, l.currency,', 'pm_note(l.seller_id, l.unit_price, private.wallet_currency(l.seller_id),', 'pm_note(uid, -l.unit_price, l.currency,', 'pm_note(uid, -l.unit_price, private.wallet_currency(uid),']);

select private.rewrite('private.pm_collect_arrears', array['pm_note(l.landlord_id, pay, l.currency,', 'pm_note(l.landlord_id, pay, private.wallet_currency(l.landlord_id),', 'pm_note(l.tenant_id, -pay, l.currency,', 'pm_note(l.tenant_id, -pay, private.wallet_currency(l.tenant_id),']);

drop function private.rewrite(text, text[]);
