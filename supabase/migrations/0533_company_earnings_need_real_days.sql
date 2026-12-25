insert into public.player_market_rules (key, value, minimum, maximum) values ('company.min_age_days', 7, 0, 365) on conflict (key) do nothing;

alter table public.company_profit_records add column if not exists first_seen timestamptz;

create or replace function private.company_old_enough(r public.company_profit_records) returns boolean language sql stable security definer set search_path = '' as $$
  select r.first_seen is null or r.first_seen <= now() - make_interval(days => private.pm_num('company.min_age_days')::int);
$$;
revoke all on function private.company_old_enough(public.company_profit_records) from public, anon, authenticated;

create or replace function private.company_records_apply(uid uuid, records jsonb, wk integer, cur text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare e jsonb; ids bigint[] := '{}'; cid bigint;
begin
  if jsonb_array_length(records) > 200 then raise exception 'invalid_account' using errcode = 'P0001'; end if;
  for e in select * from jsonb_array_elements(records) loop
    cid := (e ->> 'id')::numeric::bigint;
    ids := ids || cid;
    insert into public.company_profit_records (owner_id, company_id, first_week, first_seen, yearly_profit_nok, assets, debts, earnings)
      values (uid, cid, wk, now(), round(greatest(0, least(coalesce((e ->> 'value')::numeric, 0), 1000000000000)), 2),
              round(greatest(0, least(coalesce((e ->> 'assets')::numeric, 0), 1000000000000)), 2),
              round(greatest(0, least(coalesce((e ->> 'debts')::numeric, 0), 1000000000000)), 2),
              case when e ? 'earnings' then round(greatest(0, least((e ->> 'earnings')::numeric, 1000000000000)), 2) end)
      on conflict (owner_id, company_id) do update set yearly_profit_nok = excluded.yearly_profit_nok, assets = excluded.assets, debts = excluded.debts, earnings = excluded.earnings, updated_at = now();
  end loop;
  delete from public.company_profit_records where owner_id = uid and not (company_id = any (ids));
end $function$;

create or replace function private.company_profit_value_nok(uid uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select round(private.pm_num('company.profit_multiple') * least(
    coalesce((select sum(r.yearly_profit_nok) from public.company_profit_records r
               where r.owner_id = uid and (select coalesce(a.game_week, 0) from public.player_accounts a where a.owner_id = uid) - r.first_week >= private.pm_num('company.min_age_weeks') and private.company_old_enough(r)), 0),
    52 * (private.pm_num('week.profit_base_nok') + private.pm_num('week.profit_share') * (
      coalesce((select a.balance from public.money_accounts a where a.owner_kind = 'player' and a.owner_id = uid), 0) + private.holdings_value_nok(uid)))), 2);
$function$;

create or replace function private.company_earnings(r public.company_profit_records) returns numeric language sql stable security definer set search_path = '' as $$
  select case when private.company_old_enough(r)
    then least(coalesce(r.earnings, round(r.yearly_profit_nok * private.pm_num('company.profit_multiple'), 2)), round(r.yearly_profit_nok * private.pm_num('company.profit_multiple'), 2))
    else 0 end;
$$;
