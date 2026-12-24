insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('helpful_ranking', 30, 1000, false, false), ('sponsor_company', 6, 60, true, true), ('my_sponsorships', 30, 1000, false, false),
  ('landmark_start', 5, 20, true, true), ('landmark_pay', 10, 60, true, true), ('landmark_takeover', 5, 20, true, true),
  ('landmark_supply', 20, 300, true, true), ('landmark_upkeep', 10, 60, true, true), ('city_landmarks', 60, 3000, false, false),
  ('event_create', 5, 10, true, true), ('event_take_stand', 20, 100, true, true), ('event_visit', 60, 1000, false, false), ('city_events', 60, 3000, false, false)
on conflict (rpc) do nothing;

do $$
declare ops text := pg_get_functiondef('private.money_ops()'::regprocedure); marker text := $a$'wallet_deposit', $a$;
        def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        dmarker text := $a$    else raise exception 'unknown_action' using errcode = 'P0001';
$a$;
        dadded text := $a$    when 'sponsor_company' then r := public.sponsor_company(md5(p_request)::uuid, (a ->> 'owner')::uuid, a ->> 'company', (a ->> 'amount')::bigint);
    when 'landmark_start' then r := public.landmark_start(md5(p_request)::uuid, a ->> 'country', a ->> 'city', a ->> 'kind');
    when 'landmark_pay' then r := public.landmark_pay(md5(p_request)::uuid, (a ->> 'id')::uuid);
    when 'landmark_takeover' then r := public.landmark_takeover(md5(p_request)::uuid, (a ->> 'id')::uuid);
    when 'landmark_supply' then r := public.landmark_supply(md5(p_request)::uuid, (a ->> 'id')::uuid, a ->> 'company', (a ->> 'value')::bigint);
    when 'landmark_upkeep' then r := public.landmark_upkeep(md5(p_request)::uuid, (a ->> 'id')::uuid);
    when 'event_create' then r := public.event_create(md5(p_request)::uuid, a ->> 'country', a ->> 'city', a ->> 'kind', (a ->> 'colour')::int, a ->> 'place', (a ->> 'day')::date, (a ->> 'stands')::int);
    when 'event_take_stand' then r := public.event_take_stand(md5(p_request)::uuid, (a ->> 'event')::uuid, a ->> 'company');
$a$;
begin
  if position(marker in ops) = 0 then raise exception 'money_ops has changed'; end if;
  if position(dmarker in def) = 0 then raise exception 'dispatch has changed'; end if;
  execute replace(ops, marker, $a$'sponsor_company', 'landmark_start', 'landmark_pay', 'landmark_takeover', 'landmark_supply', 'landmark_upkeep', 'event_create', 'event_take_stand', 'wallet_deposit', $a$);
  execute replace(def, dmarker, dadded || dmarker);
end $$;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'sponsorships', private.acct_rows('select * from public.sponsorships where sponsor_id = $1 or recipient_id = $1', uid),
    'helpPoints', private.acct_rows('select * from public.help_points where helper_id = $1', uid),
    'landmarks', private.acct_rows('select * from public.landmarks where owner_id = $1', uid),
    'hostedEvents', private.acct_rows('select * from public.hosted_events where host_id = $1', uid),
    'eventStands', private.acct_rows('select * from public.event_stands where owner_id = $1', uid), $a$ || marker);
end $$;
