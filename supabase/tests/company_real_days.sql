create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

do $$
declare u uuid := gen_random_uuid(); r public.company_profit_records; records jsonb := '[{"id":1,"value":100000}]';
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code) values (u, 'New Trader', true, now() - interval '40 days', 'NO');
  insert into public.player_accounts (owner_id, currency, cash, net_worth, grace_week, game_week, updated_at) values (u, 'NOK', 0, 0, 0, 1, now());
  perform private.company_records_apply(u, records, 1, 'NOK');
  update public.player_accounts set game_week = 40 where owner_id = u;
  select * into r from public.company_profit_records where owner_id = u and company_id = 1;
  if private.company_earnings(r) <> 0 then raise exception 'earnings counted on the first real day: %', private.company_earnings(r); end if;
  if private.company_profit_value_nok(u) <> 0 then raise exception 'worth counted on the first real day'; end if;
  update public.company_profit_records set first_seen = now() - interval '8 days' where owner_id = u;
  perform private.company_records_apply(u, records, 40, 'NOK');
  select * into r from public.company_profit_records where owner_id = u and company_id = 1;
  if private.company_earnings(r) <> 250000 then raise exception 'earnings after 7 real days: %', private.company_earnings(r); end if;
  if private.company_profit_value_nok(u) <= 0 then raise exception 'worth after 7 real days'; end if;
  update public.company_profit_records set first_seen = null where owner_id = u;
  select * into r from public.company_profit_records where owner_id = u and company_id = 1;
  if private.company_earnings(r) <> 250000 then raise exception 'records from before keep counting'; end if;
end $$;
