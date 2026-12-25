insert into public.player_market_rules (key, value, minimum, maximum) values
  ('week.per_day', 1040, 1, 100000),
  ('money.game_per_gold', 1000, 1, 100000),
  ('money.prize_factor', 2, 1, 10)
on conflict (key) do nothing;

alter table public.player_accounts add column week_room numeric(20, 2), add column week_day date, add column week_count int not null default 0;
alter table public.money_claims add column wallet_left numeric(20, 2);
update public.money_claims set wallet_left = 0 where paid_at is not null;

create function private.claim_value(c public.money_claims) returns numeric language sql stable security definer set search_path = '' as $$
  select case when c.kind = 'prize' then round(c.amount * private.pm_num('money.prize_factor'), 2)
    else coalesce((select round(p.gold * private.pm_num('money.game_per_gold') * (100 + p.bonus_percent) / 100) from private.store_money_packs p where p.id = c.pack_id), 0)
  end;
$$;
revoke execute on function private.claim_value(public.money_claims) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.sync_player_account(p_account jsonb, p_holdings jsonb DEFAULT '[]'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare records jsonb; uid uuid := private.require_player(); cur public.player_accounts; wk int; w uuid; wa public.money_accounts; claimed_grace int; new_grace int; reg jsonb; nw numeric; lv int; claim numeric; delta numeric; cap numeric; weeks int; grant_kind text; applied numeric := 0; limited boolean := false; tracked boolean; base numeric; today date; used int; paid_weeks int; one numeric; room numeric; need numeric; take numeric; claimed record;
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
  if cur.based and wk - cur.game_week > private.pm_num('week.max_jump') then raise exception 'implausible_week' using errcode = 'P0001'; end if;
  new_grace := case
    when claimed_grace >= cur.grace_week then claimed_grace
    when now() - cur.grace_changed_at >= make_interval(hours => private.pm_num('grace.exit_hours')::int) then greatest(claimed_grace, cur.grace_week - 1)
    else cur.grace_week end;
  reg := private.holdings_reconcile(uid, p_holdings);
  perform private.company_records_apply(uid, records, wk, p_account ->> 'currency');
  claim := round(private.pa_number(p_account, 'cash', -1000000000000, 10000000000000), 2);
  tracked := coalesce(jsonb_typeof(p_account -> 'ack') = 'number', false);
  today := (now() at time zone 'utc')::date;
  used := case when cur.week_day = today then cur.week_count else 0 end;
  paid_weeks := least(wk - cur.game_week, greatest(0, private.pm_num('week.per_day')::int - used));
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
  one := round(private.pm_num('week.profit_base_nok') + private.pm_num('week.profit_share') * greatest(0, nw), 2);
  if cur.week_room is null then room := greatest(1, paid_weeks) * one;
  elsif paid_weeks > 0 then room := paid_weeks * one;
  else room := cur.week_room;
  end if;
  grant_kind := 'week_result';
  if delta > 0 then
    applied := least(delta, greatest(0, room));
    need := delta - applied;
    for claimed in
      select c.id, coalesce(c.wallet_left, private.claim_value(c)) as left_over from public.money_claims c
       where c.user_id = uid and c.created_at > now() - interval '14 days' and coalesce(c.wallet_left, private.claim_value(c)) > 0
       order by c.created_at, c.id for update
    loop
      exit when need <= 0;
      take := least(need, claimed.left_over);
      update public.money_claims set wallet_left = claimed.left_over - take where user_id = uid and id = claimed.id;
      need := need - take;
      applied := applied + take;
      room := room + take;
    end loop;
    limited := applied < delta;
  elsif delta < 0 then
    applied := -least(-delta, wa.balance);
  end if;
  applied := round(applied, 2);
  room := room - applied;
  if applied <> 0 then
    perform private.money_post(w, applied, grant_kind, gen_random_uuid()::text);
  end if;
  select * into wa from public.money_accounts where id = w;
  nw := private.server_net_worth_nok(uid);
  update public.player_accounts set currency = wa.currency, cash = wa.balance, net_worth = round(nw, 2),
      loan_total = round(private.pa_number(p_account, 'loanTotal', 0, 10000000000000, 0), 2), loan_count = private.pa_number(p_account, 'loanCount', 0, 500, 0)::int,
      tax_owed = round(private.pa_number(p_account, 'taxOwed', 0, 10000000000000, 0), 2), wage_shortfall = round(private.pa_number(p_account, 'wageShortfall', 0, 10000000000000, 0), 2),
      grace_week = new_grace, game_week = wk, base_cash = wa.balance, based = true, sync_seq = cur.sync_seq + 1, claim_cash = claim, claim_tracked = tracked,
      week_room = round(room, 2), week_day = today, week_count = used + paid_weeks,
      grace_changed_at = case when new_grace <> cur.grace_week then now() else cur.grace_changed_at end,
      updated_at = now()
   where owner_id = uid;
  lv := private.refresh_level(uid);
  return jsonb_build_object('accepted', true, 'stale', false, 'limited', limited, 'cash', wa.balance, 'currency', wa.currency, 'netWorth', round(nw, 2), 'level', lv, 'holdings', reg, 'sync', cur.sync_seq + 1);
end $function$;
