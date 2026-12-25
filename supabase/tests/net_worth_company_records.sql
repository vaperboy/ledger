create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, nm, true, now() - interval '40 days', 'NO', now());
  return u;
end $$;

do $$
declare a uuid := pg_temp.mk('Rec Owner'); r jsonb; base numeric; v numeric;
begin
  perform pg_temp.as_user(a);
  r := public.sync_player_account('{"currency":"NOK","cash":190000,"netWorth":1,"gameWeek":0,"graceWeek":0}'::jsonb,
    '[{"kind":"companyRecord","id":1,"value":100000},{"kind":"companyRecord","id":2,"value":50000}]'::jsonb);
  base := private.server_net_worth_nok(a);
  if private.company_profit_value_nok(a) <> 0 then raise exception 'a young company must add nothing: %', private.company_profit_value_nok(a); end if;
  update public.company_profit_records set first_seen = now() - interval '8 days' where owner_id = a;
  r := public.sync_player_account('{"currency":"NOK","cash":190000,"netWorth":1,"gameWeek":30,"graceWeek":0}'::jsonb,
    '[{"kind":"companyRecord","id":1,"value":100000},{"kind":"companyRecord","id":2,"value":50000}]'::jsonb);
  v := private.company_profit_value_nok(a);
  if v <> 375000 then raise exception 'two companies of 26 weeks or more are worth 2.5 times their profit: %', v; end if;
  if private.server_net_worth_nok(a) <> base + 375000 then raise exception 'net worth must include the profit record'; end if;
  r := public.sync_player_account('{"currency":"NOK","cash":190000,"netWorth":1,"gameWeek":31,"graceWeek":0}'::jsonb,
    '[{"kind":"companyRecord","id":1,"value":900000000000},{"kind":"companyRecord","id":3,"value":10000}]'::jsonb);
  v := private.company_profit_value_nok(a);
  if v > 2.5 * 52 * (20000 + 0.015 * (private.server_net_worth_nok(a))) + 1 then raise exception 'an invented profit must be capped: %', v; end if;
  if exists (select 1 from public.company_profit_records where owner_id = a and company_id = 2) then raise exception 'a closed company keeps no record'; end if;
  if (select first_week from public.company_profit_records where owner_id = a and company_id = 3) <> 31 then raise exception 'a new company starts its age on the server'; end if;
  if (select count(*) from public.player_holdings where owner_id = a and kind = 'companyRecord') <> 0 then raise exception 'records are not holdings'; end if;
end $$;
