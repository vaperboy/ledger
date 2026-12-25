\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, lvl int default 20, wk int default 40, age interval default '100 days') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, level, game_week, created_at, last_seen_at) values (u, nm, true, 'NO', lvl, wk, now() - age, now());
  perform pg_temp.fund(u, 1000000000000);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'own.1', left(nm || ' Works', 40), 'Builder', 'Oslo', 'NO');
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Late'); ben uuid := pg_temp.mk('Ben Late'); cat uuid := pg_temp.mk('Cat Late'); dan uuid := pg_temp.mk('Dan Late');
  kid uuid := pg_temp.mk('Kid Late', 2, 1, '1 day'); tot uuid := pg_temp.mk('Tot Late', 2, 1, '1 day'); alt uuid := pg_temp.mk('Alt Late');
  r jsonb; r2 jsonb; k uuid := gen_random_uuid(); klm uuid := gen_random_uuid(); ksup uuid := gen_random_uuid(); kev uuid := gen_random_uuid(); bal numeric; kidbal numeric; lm uuid; ev uuid; need bigint; unit numeric; qty bigint; first bigint; s1 text; s2 text; before int;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  update public.profiles set link_key = 'same' where id in (ann, alt);
  if not private.is_new_player(kid) or private.is_new_player(ann) then raise exception 'new player rule'; end if;
  update public.profiles set level = 10 where id = tot;
  if private.is_new_player(tot) then raise exception 'level 10 ends protection'; end if;
  update public.profiles set level = 2, game_week = 9 where id = tot;
  if private.is_new_player(tot) then raise exception 'day 60 ends protection'; end if;
  update public.profiles set game_week = 1 where id = tot;

  perform pg_temp.as_user(null);
  perform pg_temp.fails(format('select public.sponsor_company(%L, %L, ''own.1'', 20000)', k, kid), 'not_signed_in');

  perform pg_temp.as_user(kid);
  r := public.city_browse('NO', 'oslo');
  perform private.city_open('NO', 'oslo', 0);
  select id into s1 from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.starter order by p.id limit 1;
  select id into s2 from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.starter order by p.id offset 1 limit 1;
  if s1 is null or s2 is null then raise exception 'no starter places'; end if;
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.city_lease(%L, %L)', gen_random_uuid(), s1), 'starter_only');
  perform pg_temp.as_user(kid);
  perform public.city_lease(gen_random_uuid(), s1);
  perform pg_temp.fails(format('select public.city_lease(%L, %L)', gen_random_uuid(), s2), 'starter_used');
  perform pg_temp.fails(format('update public.city_holds set owner_id = %L where place_id = %L', ann, s1), 'starter_locked');

  perform pg_temp.as_user(ann);
  bal := private.money_balance(ann); kidbal := private.money_balance(kid);
  perform pg_temp.fails(format('select public.sponsor_company(%L, %L, ''own.1'', 20000)', gen_random_uuid(), ann), 'own_company');
  perform pg_temp.fails(format('select public.sponsor_company(%L, %L, ''own.1'', 20000)', gen_random_uuid(), alt), 'linked_account');
  perform pg_temp.fails(format('select public.sponsor_company(%L, %L, ''own.1'', 100)', gen_random_uuid(), kid), 'bad_amount');
  perform pg_temp.fails(format('select public.sponsor_company(%L, %L, ''own.1'', 2500000)', gen_random_uuid(), kid), 'recipient_limit');
  r := public.sponsor_company(k, kid, 'own.1', 1000000);
  r2 := public.sponsor_company(k, kid, 'own.1', 1000000);
  if (r ->> 'points')::int <> 10 or (r2 ->> 'duplicate')::boolean is not true or private.money_balance(ann) <> bal - 1000000 or private.money_balance(kid) <> kidbal + 1000000 then
    raise exception 'sponsor wrong % % % %', r, r2, private.money_balance(ann) - bal, private.money_balance(kid) - kidbal; end if;
  perform pg_temp.fails(format('select public.sponsor_company(%L, %L, ''own.1'', 2000000)', k, kid), 'invalid_request');
  if (public.helpful_ranking() -> 'mine' ->> 'points')::int <> 10 then raise exception 'ranking %', public.helpful_ranking(); end if;
  perform pg_temp.as_user(kid);
  perform pg_temp.fails(format('select public.sponsor_company(%L, %L, ''own.1'', 20000)', gen_random_uuid(), ann), 'money_back');
  insert into public.sponsorships (sponsor_id, recipient_id, company_key, company_name, amount) values (kid, ann, 'own.1', 'x', 20000);
  perform pg_temp.as_user(ann);
  if public.helpful_ranking() -> 'mine' <> 'null'::jsonb then raise exception 'returned money still counts %', public.helpful_ranking(); end if;
  delete from public.sponsorships where sponsor_id = kid;

  perform pg_temp.as_user(ann);
  r := public.funding_read('NO', 'oslo');
  if (select (f ->> 'target')::bigint from jsonb_array_elements(r) f where f ->> 'kind' = 'stadium') <> 12500000000 then raise exception 'stadium not offered %', r; end if;
  perform public.funding_pledge(klm, 'NO', 'oslo', 'stadium', 5000000000);
  if jsonb_array_length(public.landmarks_read('NO', 'oslo')) <> 0 then raise exception 'built before the target'; end if;
  perform pg_temp.as_user(dan);
  perform public.funding_pledge(gen_random_uuid(), 'NO', 'oslo', 'stadium', 1250000000);
  r := public.landmarks_read('NO', 'oslo') -> 0; lm := (r ->> 'id')::uuid;
  if r ->> 'status' <> 'building' or r -> 'funders' -> 0 ->> 'state' <> 'true' or r -> 'funders' -> 1 ->> 'name' <> 'Ann Late' or jsonb_array_length(r -> 'funders') <> 3 or (r ->> 'maySupply')::boolean then raise exception 'funded wrong %', r; end if;
  need := private.landmark_material('stadium', 0);
  perform pg_temp.as_user(ben);
  bal := private.money_balance(ben);
  begin
    execute format('select public.landmark_supply(%L, %L, ''own.1'', %s::bigint)', gen_random_uuid(), lm, need / 2);
  exception when others then null;
  end;
  if private.money_balance(ben) <> bal then raise exception 'an invented value was paid out'; end if;
  perform pg_temp.fails(format('select public.landmark_supply(%L, %L, ''own.1'', ''steel'', 10)', gen_random_uuid(), lm), 'not_held');
  if private.money_balance(ben) <> bal then raise exception 'paid without stock'; end if;
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (ben, 'stockLot', nextval('private.holding_ids'), 'steel', 10, 1000);
  unit := private.landmark_quote('NO', 'steel');
  perform public.landmark_supply(gen_random_uuid(), lm, 'own.1', 'steel', 10);
  first := floor(10 * unit);
  perform private.holdings_reconcile(ben, '[{"kind": "stockLot", "id": 910001, "good": "steel", "quantity": 10, "value": 1000}]');
  perform pg_temp.fails(format('select public.landmark_supply(%L, %L, ''own.1'', ''steel'', 10)', gen_random_uuid(), lm), 'not_held');
  if private.money_balance(ben) <> bal + first then raise exception 'the same goods were paid twice'; end if;
  perform private.holdings_reconcile(ben, '[]');
  if exists (select 1 from private.delivered_out where owner_id = ben) then raise exception 'tally kept after the app removed the goods'; end if;
  perform private.holdings_reconcile(ben, '[{"kind": "stockLot", "id": 910002, "good": "steel", "quantity": 5, "value": 1000}]');
  if (select coalesce(sum(quantity), 0) from public.player_holdings where owner_id = ben and good = 'steel') <> 5 then raise exception 'new goods not registered'; end if;
  delete from public.player_holdings where owner_id = ben and good = 'steel';
  bal := private.money_balance(ben);
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value)
    select u, 'stockLot', nextval('private.holding_ids'), g, 100000, 1000 from unnest(array[ann, alt, ben, cat]) u cross join unnest(array['steel', 'bread']) g;
  unit := private.landmark_quote('NO', 'steel');
  if unit is null or unit <= 0 then raise exception 'no quote'; end if;
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.landmark_supply(%L, %L, ''own.1'', ''steel'', 10)', gen_random_uuid(), lm), 'own_landmark');
  perform pg_temp.as_user(alt);
  perform pg_temp.fails(format('select public.landmark_supply(%L, %L, ''own.1'', ''steel'', 10)', gen_random_uuid(), lm), 'linked_account');
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.landmark_supply(%L, %L, ''own.1'', ''bread'', 10)', gen_random_uuid(), lm), 'not_needed');
  qty := floor((need / 2 - first) / unit)::bigint;
  perform pg_temp.fails(format('select public.landmark_supply(%L, %L, ''own.1'', ''steel'', %s)', gen_random_uuid(), lm, qty + 1), 'no_room');
  perform public.landmark_supply(ksup, lm, 'own.1', 'steel', qty);
  perform public.landmark_supply(ksup, lm, 'own.1', 'steel', qty);
  if private.money_balance(ben) <> bal + floor(qty * unit) then raise exception 'supplier paid wrong'; end if;
  if (select sum(quantity) from public.player_holdings where owner_id = ben and good = 'steel') <> 100000 - qty then raise exception 'stock not taken once'; end if;
  perform pg_temp.as_user(cat);
  perform public.landmark_supply(gen_random_uuid(), lm, 'own.1', 'steel', floor((need / 2 - need / 10 - 1) / unit)::bigint);
  perform pg_temp.as_user(tot);
  if (public.landmarks_read('NO', 'oslo') -> 0 ->> 'stagesDone')::int <> 0 then raise exception 'advanced without materials'; end if;
  update public.landmarks set stage_started_at = now() - private.game_days(15) where id = lm;
  update public.landmark_supplies set created_at = now() - private.game_days(14) where landmark_id = lm;
  r := public.landmarks_read('NO', 'oslo') -> 0;
  if (r ->> 'stagesDone')::int <> 1 or (select sum(value) from public.landmark_supplies where landmark_id = lm and stage = 0) <> need
     or (select count(*) from public.landmark_supplies where landmark_id = lm and imported) <> 1 then raise exception 'import desk wrong %', r; end if;
  update public.landmarks set stage_started_at = now() - private.game_days(200) where id = lm;
  bal := private.money_balance(ann);
  r := public.landmarks_read('NO', 'oslo') -> 0;
  if r ->> 'status' <> 'open' or (r ->> 'stagesDone')::int <> 6 or private.money_balance(ann) <> bal then raise exception 'opening pays a funder %', r; end if;
  perform pg_temp.as_user(dan);
  bal := private.money_balance(dan);
  perform public.landmark_upkeep(gen_random_uuid(), lm);
  if private.money_balance(dan) <> bal - 8000000 then raise exception 'upkeep wrong'; end if;
  if (public.landmarks_read('NO', 'oslo') -> 0 ->> 'paidUntil')::numeric is distinct from (select extract(epoch from upkeep_until) from public.landmarks where id = lm) then raise exception 'paid until missing'; end if;

  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.event_create(%L, ''NO'', ''oslo'', ''tradeFair'', 1, ''square'', current_date + 1, 4)', gen_random_uuid()), 'bad_day');
  bal := private.money_balance(ann);
  r := public.event_create(kev, 'NO', 'oslo', 'tradeFair', 1, 'square', (now() at time zone 'utc')::date + 10, 2); ev := (r ->> 'id')::uuid;
  r2 := public.event_create(kev, 'NO', 'oslo', 'tradeFair', 1, 'square', (now() at time zone 'utc')::date + 10, 2);
  if private.money_balance(ann) <> bal - 2000000 or (r2 ->> 'duplicate')::boolean is not true then raise exception 'event cost wrong'; end if;
  perform pg_temp.fails(format('select public.event_create(%L, ''NO'', ''oslo'', ''gala'', 1, ''square'', current_date + 10, 2)', gen_random_uuid()), 'too_soon');
  perform pg_temp.fails(format('select public.event_take_stand(%L, %L, ''own.1'')', gen_random_uuid(), ev), 'own_event');
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.event_take_stand(%L, %L, ''own.1'')', gen_random_uuid(), ev), 'new_first');
  perform pg_temp.as_user(kid);
  r := public.event_take_stand(gen_random_uuid(), ev, 'own.1');
  if (r ->> 'charged')::int <> 0 or (r ->> 'hostPoints')::int <> 15 then raise exception 'new stand wrong %', r; end if;
  update public.hosted_events set held_on = (now() at time zone 'utc')::date where id = ev;
  perform pg_temp.as_user(ben);
  bal := private.money_balance(ann);
  r := public.event_take_stand(gen_random_uuid(), ev, 'own.1');
  if (r ->> 'charged')::int <> 1000000 or private.money_balance(ann) <> bal + 1000000 then raise exception 'fee wrong %', r; end if;
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.event_take_stand(%L, %L, ''own.1'')', gen_random_uuid(), ev), 'full');
  perform public.event_visit(ev, kid);
  r := public.event_visit(ev, kid);
  r2 := public.city_events('NO', 'oslo');
  if (r ->> 'counted')::boolean or (select (s ->> 'visitors')::int from jsonb_array_elements(r2 -> 0 -> 'taken') s where s ->> 'owner' = kid::text) <> 1 then raise exception 'visit twice % %', r, r2; end if;

  insert into public.player_market_trades (seller_id, buyer_id, kind, country_code, subject, quantity, unit_price, total, fee)
    values (tot, cat, 'goods', 'NO', 'good:flour', 100, 20, 2000, 0);
  if (select points from public.help_points where kind = 'buy' and helper_id = cat) <> 5 then raise exception 'buying gives no points'; end if;
  insert into public.friendships (requester_id, addressee_id, status) values (ben, tot, 'accepted');
  if private.help_award(ben, tot, 'buy', 'x1') <> 0 then raise exception 'friends earn points'; end if;
  if private.help_award(cat, tot, 'stand', 'x2') <> 15 or private.help_award(cat, tot, 'stand', 'x3') <> 10 or private.help_award(cat, tot, 'stand', 'x4') <> 0 then raise exception 'pair cap'; end if;

  perform pg_temp.as_user(ann);
  perform public.home_share('b1', '{"title": "Ann Collection", "countryCode": "NO", "museum": true}'::jsonb);
  perform public.home_share('b2', '{"title": "Private", "countryCode": "NO"}'::jsonb);
  perform public.museum_visit(ann);
  perform pg_temp.as_user(ben);
  if jsonb_array_length(public.museum_browse('NO')) <> 1 or jsonb_array_length(public.museum_browse('SE')) <> 0 then raise exception 'museum list %', public.museum_browse(); end if;
  perform public.museum_visit(ann);
  r := public.museum_visit(ann);
  if (r ->> 'visits')::int <> 1 or r ->> 'key' <> 'b1' then raise exception 'museum visits %', r; end if;
  perform pg_temp.fails(format('select public.museum_visit(%L)', cat), 'not_found');
  perform pg_temp.as_user(ann);

  if not (public.export_my_data() ? 'sponsorships') then raise exception 'export missing'; end if;
  if has_function_privilege('authenticated', 'private.late_money(uuid, bigint, text, text, text)', 'execute') then raise exception 'private reachable'; end if;
end $$;
