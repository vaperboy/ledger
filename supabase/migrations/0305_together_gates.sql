create function private.together_tick() returns void language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  perform private.centre_bill();
  for r in select id from private.city_ventures where status = 'building' and ready_at <= now() loop
    perform private.venture_finish(r.id);
  end loop;
  for r in select id from private.city_ventures where status = 'open' and created_at < now() - make_interval(days => private.city_num('ventureOfferDays')::int) loop
    perform private.venture_cancel_one(r.id);
  end loop;
  update private.city_popups set done = true where not done and ends_at <= now();
  for r in select id from private.city_rivalries where status = 'running' and ends_at <= now() loop
    perform private.rivalry_close(r.id);
  end loop;
  delete from private.together_events where at < now() - make_interval(days => private.city_num('changesKeepDays')::int);
end $$;
revoke all on function private.together_tick() from public, anon, authenticated;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('city_changes', 30, 2000, false, false), ('city_specials', 30, 2000, false, false),
  ('centre_read', 120, 5000, false, false), ('centre_open', 10, 100, true, true), ('centre_rent', 10, 100, true, true), ('centre_leave', 20, 300, true, true), ('centre_close', 10, 100, true, true),
  ('venture_offer', 10, 100, true, true), ('venture_sign', 10, 100, true, true), ('venture_cancel', 20, 300, true, true), ('venture_sell_city', 10, 100, true, true), ('venture_mine', 30, 2000, false, false),
  ('landmark_restore', 10, 50, true, true), ('use_change', 10, 100, true, true), ('popup_open', 10, 100, true, true), ('popup_close', 20, 300, true, true), ('centre_quote', 60, 2000, false, false), ('popup_quote', 60, 2000, false, false), ('use_quote', 60, 2000, false, false),
  ('party_list', 30, 2000, false, false), ('party_visit', 30, 600, false, false), ('party_gift', 20, 200, true, true),
  ('rivalry_ask', 10, 100, true, true), ('rivalry_answer', 20, 200, true, true), ('rivalry_report', 30, 1000, false, false), ('rivalry_mine', 30, 2000, false, false),
  ('bargain_sell', 20, 300, true, true)
on conflict (rpc) do nothing;

do $$
declare ops text := pg_get_functiondef('private.money_ops()'::regprocedure); marker text := $a$'wallet_deposit', $a$;
        def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        dmarker text := $a$    else raise exception 'unknown_action' using errcode = 'P0001';
$a$;
        dadded text := $a$    when 'centre_rent' then r := public.centre_rent(md5(p_request)::uuid, a ->> 'place', (a ->> 'unit')::int, a ->> 'company', (a ->> 'atMost')::bigint);
    when 'venture_sign' then r := public.venture_sign(md5(p_request)::uuid, (a ->> 'venture')::uuid, (a ->> 'loan')::bigint, (a ->> 'lenderShare')::int);
    when 'venture_sell_city' then r := public.venture_sell_city(md5(p_request)::uuid, (a ->> 'venture')::uuid);
    when 'landmark_restore' then r := public.landmark_restore(md5(p_request)::uuid, a ->> 'place', (a ->> 'atMost')::bigint);
    when 'use_change' then r := public.use_change(md5(p_request)::uuid, a ->> 'place', a ->> 'kind', (a ->> 'atMost')::bigint);
    when 'popup_open' then r := public.popup_open(md5(p_request)::uuid, a ->> 'place', a ->> 'kind', (a ->> 'weeks')::int, a ->> 'company', (a ->> 'atMost')::bigint);
    when 'party_gift' then r := public.party_gift(md5(p_request)::uuid, a ->> 'place', a ->> 'gift');
$a$;
begin
  if position(marker in ops) = 0 then raise exception 'money_ops has changed'; end if;
  if position(dmarker in def) = 0 then raise exception 'dispatch has changed'; end if;
  execute replace(ops, marker, $a$'centre_rent', 'venture_sign', 'venture_sell_city', 'landmark_restore', 'use_change', 'popup_open', 'party_gift', 'wallet_deposit', $a$);
  execute replace(def, dmarker, dadded || dmarker);
end $$;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'together', jsonb_build_object(
      'centreUnits', private.acct_rows('select * from private.city_centre_units where tenant_id = $1', uid),
      'ventures', private.acct_rows('select * from private.city_ventures where $1 in (owner_id, builder_id, lender_id)', uid),
      'popups', private.acct_rows('select * from private.city_popups where owner_id = $1', uid),
      'partyVisits', private.acct_rows('select * from private.city_party where guest_id = $1', uid),
      'rivalries', private.acct_rows('select * from private.city_rivalries where $1 in (a_owner, b_owner)', uid)), $a$ || marker);
end $$;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-together', '*/10 * * * *', 'select private.together_tick()');
  end if;
end $$;
