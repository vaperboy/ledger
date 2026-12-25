\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, 'NO', now() - interval '40 days', now());
  perform pg_temp.fund(u, 100000000000);
  return u;
end $$;
create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;
create function pg_temp.spot(p_area int, p_kind text default 'emptyPlot') returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = p_area and p.kind = p_kind and p.role not in ('home', 'public') and not p.starter
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) and not exists (select 1 from private.city_popups x where x.place_id = p.id and not x.done)
     and not exists (select 1 from public.city_places q where q.country_code = p.country_code and q.city_id = p.city_id and q.area = p.area and q.block = p.block and q.kind = 'house' and p_kind = 'noiseless')
   order by p.block, p.lot limit 1;
$$;
create function pg_temp.own(u uuid, p_place text, p_company text default null, p_floors int default null) returns text language plpgsql as $$
begin
  insert into public.city_holds (place_id, owner_id, tenure, source, company_key, billed_until, built_kind, built_floors, built_ready_at)
    values (p_place, u, 'own', 'city', p_company, now() + interval '4 days', case when p_floors is not null then 'shop' end, p_floors, case when p_floors is not null then now() - interval '1 minute' end);
  return p_place;
end $$;
create function pg_temp.firm(u uuid, k text, p_trade text) returns text language sql as $$
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, k, initcap(k), p_trade, 'oslo', 'NO') returning k;
$$;
create function pg_temp.bal(u uuid) returns numeric language sql as $$ select private.money_balance(u); $$;

create function pg_temp.pay_month(u uuid) returns jsonb language plpgsql as $$
declare was text := current_setting('request.jwt.claim.sub', true); r jsonb; m int; w int;
begin
  select month, week into m, w from private.rent_months where owner_id = u order by month desc limit 1;
  perform set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
  r := public.rent_month(coalesce(m + 1, 24321), coalesce(w + 5, 5));
  perform set_config('request.jwt.claim.sub', coalesce(was, ''), true);
  return r;
end $$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Together'); ben uuid := pg_temp.mk('Ben Together'); cat uuid := pg_temp.mk('Cat Together'); dan uuid := pg_temp.mk('Dan Together');
  r jsonb; r2 jsonb; ask bigint; k uuid; mall text; plot text; corner text; shop text; a text; b text; vid uuid; loan bigint; before numeric; n bigint; w jsonb; g text; ref numeric; lot uuid;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(ann);
  perform public.city_browse('NO', 'oslo');
  perform pg_temp.firm(ben, 'benmart', 'grocery'), pg_temp.firm(cat, 'catcafe', 'cafe'), pg_temp.firm(ann, 'anncafe', 'cafe'), pg_temp.firm(dan, 'danplant', 'furniture');

  mall := pg_temp.own(ann, pg_temp.spot(4), null, 8);
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.centre_open(%L, ''Mall'', 5, 100, 100)', mall), 'not_held');
  perform pg_temp.as_user(ann);
  select private.together_floor(p, h) / 2 into n from public.city_places p join public.city_holds h on h.place_id = p.id where p.id = mall;
  select jsonb_build_object('u', private.together_rent(p, (n * 2 - n * 2 * 40 / 100) / 4, 'shop'), 'x', private.together_rent(p, n * 2 * 40 / 100, 'shop')) into w from public.city_places p where p.id = mall;
  perform pg_temp.fails(format('select public.centre_open(%L, ''Mall'', 5, %s, %s)', mall, (w ->> 'u')::bigint * 3, w ->> 'x'), 'outside_band');
  r := public.centre_quote(mall, 5);
  if r ->> 'unitRent' <> w ->> 'u' or r ->> 'anchorRent' <> w ->> 'x' then raise exception 'quote differs %', r; end if;
  r := public.centre_open(mall, 'North Mall', 5, (w ->> 'u')::bigint, (w ->> 'x')::bigint);
  if jsonb_array_length(r -> 'units') <> 5 or (r ->> 'anchored')::boolean then raise exception 'centre wrong %', r; end if;
  perform pg_temp.fails(format('select public.centre_rent(gen_random_uuid(), %L, 1, ''anncafe'')', mall), 'own_listing');
  ask := (r -> 'units' -> 2 ->> 'suggested')::bigint;
  if ask is null or ask <> (w ->> 'u')::bigint then raise exception 'no suggested rent %', r; end if;
  perform pg_temp.fails(format('select public.centre_set_rent(%L, 2, %s)', mall, ask * 3), 'outside_band');
  r := public.centre_set_rent(mall, 2, ask * 3 / 2);
  if (r -> 'units' -> 2 ->> 'rent')::bigint <> ask * 3 / 2 or (r -> 'units' -> 3 ->> 'rent')::bigint <> ask then raise exception 'rent per shop %', r; end if;
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.centre_set_rent(%L, 2, %s)', mall, ask), 'not_held');
  perform pg_temp.as_user(ann);
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.centre_rent(gen_random_uuid(), %L, 0, ''catcafe'')', mall), 'unsuitable_place');
  k := gen_random_uuid(); before := pg_temp.bal(cat);
  r := public.centre_rent(k, mall, 1, 'catcafe');
  if before - pg_temp.bal(cat) <> (r ->> 'charged')::numeric then raise exception 'rent charge %', r; end if;
  if not (public.centre_rent(k, mall, 1, 'catcafe') ->> 'duplicate')::boolean or before - pg_temp.bal(cat) <> (r ->> 'charged')::numeric then raise exception 'rent charged twice'; end if;
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.centre_rent(gen_random_uuid(), %L, 1, ''benmart'')', mall), 'place_taken');
  r := public.centre_rent(gen_random_uuid(), mall, 0, 'benmart');
  if not (r ->> 'anchored')::boolean then raise exception 'anchor missing %', r; end if;
  perform pg_temp.pay_month(cat);
  before := pg_temp.bal(ann);
  perform pg_temp.pay_month(cat);
  if pg_temp.bal(ann) <= before then raise exception 'rent not billed'; end if;
  delete from public.companies_public where owner_id = cat and company_key = 'catcafe';
  before := pg_temp.bal(cat);
  perform private.together_tick();
  if exists (select 1 from private.city_centre_units where tenant_id = cat) or pg_temp.bal(cat) <= before then raise exception 'closed tenant kept'; end if;
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.centre_close(%L)', mall), 'has_tenants');
  before := pg_temp.bal(ben);
  delete from public.city_holds where place_id = mall;
  if pg_temp.bal(ben) <= before or exists (select 1 from private.city_centres) then raise exception 'deposit not back when the centre closed'; end if;

  plot := pg_temp.own(ann, pg_temp.spot(4));
  perform pg_temp.fails(format('select public.venture_offer(%L, ''house'', 1, %L, %L)', plot, ben, ben), 'not_found');
  perform pg_temp.fails(format('select public.venture_offer(%L, ''factory'', 1, %L, %L)', plot, ben, cat), 'zone_refused');
  r := public.venture_offer(plot, 'house', 1, ben, cat);
  if (select built_kind from public.city_holds where place_id = plot) is not null then raise exception 'the check built something'; end if;
  vid := (r ->> 'id')::uuid; loan := (r ->> 'loan')::bigint;
  perform pg_temp.fails(format('select public.venture_sign(gen_random_uuid(), %L, %s)', vid, loan), 'not_found');
  perform pg_temp.fails(format('select public.city_give_up(gen_random_uuid(), %L)', plot), 'venture_open');
  perform pg_temp.fails(format('select public.city_ask(%L, 1000000)', plot), 'venture_open');
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.venture_sign(gen_random_uuid(), %L, %s)', vid, loan - 1), 'price_changed');
  k := gen_random_uuid(); before := pg_temp.bal(cat);
  perform public.venture_sign(k, vid, loan);
  perform public.venture_sign(k, vid, loan);
  if before - pg_temp.bal(cat) <> loan then raise exception 'loan not held once'; end if;
  perform pg_temp.as_user(ben);
  r := public.venture_sign(gen_random_uuid(), vid, loan);
  if r ->> 'status' <> 'building' then raise exception 'not started %', r; end if;
  perform pg_temp.fails(format('select public.venture_cancel(%L)', vid), 'binding');
  update private.city_ventures set ready_at = now() - interval '1 second' where id = vid;
  before := pg_temp.bal(ben);
  r := public.venture_mine() -> 0;
  if r ->> 'status' <> 'built' or pg_temp.bal(ben) - before <> (r ->> 'builderFee')::numeric then raise exception 'builder not paid %', r; end if;
  perform pg_temp.as_user(ann);
  perform pg_temp.fails(format('select public.city_ask(%L, %s)', plot, loan), 'below_contract');
  select base_price into n from public.city_places where id = plot;
  update public.city_holds set built_ready_at = now() - interval '1 minute' where place_id = plot;
  perform public.city_ask(plot, n * 18 / 10);
  before := pg_temp.bal(cat);
  perform pg_temp.as_user(dan);
  perform public.city_buy(gen_random_uuid(), plot);
  select jsonb_build_object('net', sale_net, 'o', owner_got, 'b', builder_got, 'l', lender_got, 's', status) into r from private.city_ventures where id = vid;
  if r ->> 's' <> 'sold' or (r ->> 'o')::bigint + (r ->> 'b')::bigint + (r ->> 'l')::bigint <> (r ->> 'net')::bigint then raise exception 'split does not add up %', r; end if;
  select jsonb_build_object('rest', sale_net - (cost + builder_fee) - least(sale_net - (cost + builder_fee), land_value),
      'put', land_value + cost + cost + builder_fee, 'cost', cost, 'loan', cost + builder_fee, 'land', least(sale_net - (cost + builder_fee), land_value))
    into w from private.city_ventures where id = vid;
  if (w ->> 'rest')::bigint <= 0 then raise exception 'no profit to split %', w; end if;
  if (r ->> 'b')::bigint <> floor((w ->> 'rest')::numeric * (w ->> 'cost')::numeric / (w ->> 'put')::numeric)
     or (r ->> 'l')::bigint <> loan + floor((w ->> 'rest')::numeric * (w ->> 'loan')::numeric / (w ->> 'put')::numeric) then
    raise exception 'profit not split by what each put in % %', r, w;
  end if;
  if (r ->> 'l')::bigint < loan or pg_temp.bal(cat) - before <> (r ->> 'l')::numeric then raise exception 'lender not repaid %', r; end if;

  perform pg_temp.as_user(ann);
  r := public.city_specials('NO', 'oslo');
  if jsonb_array_length(r -> 'landmarks') < 2 or jsonb_array_length(r -> 'rare') < 2 then raise exception 'specials missing %', r; end if;
  r2 := public.city_specials('NO', 'oslo');
  if r2 -> 'landmarks' <> r -> 'landmarks' or r2 -> 'rare' <> r -> 'rare' then raise exception 'specials move'; end if;
  a := r -> 'landmarks' -> 0 ->> 'placeID';
  perform pg_temp.fails(format('select public.city_lease(gen_random_uuid(), %L)', a), 'state_place');
  perform pg_temp.fails(format('select public.city_buy(gen_random_uuid(), %L)', a), 'state_place');

  update public.profiles set country_code = 'US' where id = ben;
  select q into r from jsonb_array_elements(public.funding_read('NO', 'oslo')) q where q ->> 'kind' = 'mill';
  if r ->> 'status' <> 'none' or (r ->> 'target')::bigint <= 12000000 then raise exception 'funding terms %', r; end if;
  n := (r ->> 'target')::bigint; g := r ->> 'placeID';
  perform pg_temp.fails(format('select public.funding_pledge(gen_random_uuid(), ''NO'', ''oslo'', ''mill'', 9999)'), 'pledge_too_small');
  perform pg_temp.fails(format('select public.funding_pledge(gen_random_uuid(), ''NO'', ''oslo'', ''mill'', %s)', n + 1), 'over_target');
  k := gen_random_uuid(); before := pg_temp.bal(ann);
  r := public.funding_pledge(k, 'NO', 'oslo', 'mill', 20000);
  perform public.funding_pledge(k, 'NO', 'oslo', 'mill', 20000);
  if before - pg_temp.bal(ann) <> 20000 or (r ->> 'raised')::bigint <> n / 2 + 20000 then raise exception 'pledge not held once %', r; end if;
  vid := (r ->> 'id')::uuid;
  perform pg_temp.as_user(ben);
  before := pg_temp.bal(ben);
  perform public.funding_pledge(gen_random_uuid(), 'NO', 'oslo', 'mill', 30000);
  k := gen_random_uuid();
  perform public.funding_withdraw(k, vid);
  perform public.funding_withdraw(k, vid);
  if pg_temp.bal(ben) <> before or private.funding_raised(vid) <> n / 2 + 20000 then raise exception 'withdraw wrong'; end if;
  perform pg_temp.fails(format('select public.funding_withdraw(gen_random_uuid(), %L)', vid), 'not_found');
  insert into public.leaderboard_flags (user_id, net_worth, trading_result, game_week, reason, accepted) values (ben, 0, 0, 1, 'test', false);
  perform pg_temp.fails(format('select public.funding_pledge(gen_random_uuid(), ''NO'', ''oslo'', ''mill'', 30000)'), 'account_flagged');
  delete from public.leaderboard_flags where user_id = ben;
  before := pg_temp.bal(ben);
  r := public.funding_pledge(gen_random_uuid(), 'NO', 'oslo', 'mill', n - n / 2 - 20000);
  if r ->> 'status' <> 'funded' or jsonb_array_length(r -> 'funders') <> 3 or before - pg_temp.bal(ben) <> n - n / 2 - 20000 then raise exception 'not funded %', r; end if;
  if not exists (select 1 from private.city_landmarks where place_id = g and restored_at is not null and ready_at > now()) then raise exception 'work not started'; end if;
  perform pg_temp.fails(format('select public.funding_withdraw(gen_random_uuid(), %L)', vid), 'binding');
  perform pg_temp.fails(format('select public.funding_pledge(gen_random_uuid(), ''NO'', ''oslo'', ''mill'', 30000)'), 'closed');
  if exists (select 1 from public.city_holds where place_id = g) then raise exception 'a landmark has an owner'; end if;
  select sum(q.footfall) into ref from public.city_places q join public.city_places m on m.id = g and q.country_code = m.country_code and q.city_id = m.city_id and q.area = m.area and q.block = m.block where q.id <> g;
  update private.city_landmarks set ready_at = now() where place_id = g;
  perform private.funding_expire();
  perform private.funding_expire();
  select sum(q.footfall) into w from public.city_places q join public.city_places m on m.id = g and q.country_code = m.country_code and q.city_id = m.city_id and q.area = m.area and q.block = m.block where q.id <> g;
  if ref > 0 and ((w #>> '{}')::numeric <= ref or (w #>> '{}')::numeric > ref * 1.1) then raise exception 'footfall wrong % %', ref, w; end if;

  before := pg_temp.bal(ben);
  r := public.funding_pledge(gen_random_uuid(), 'NO', 'oslo', 'station', 50000);
  update private.city_funding set expires_at = now() - interval '1 second' where id = (r ->> 'id')::uuid;
  perform private.funding_expire();
  if pg_temp.bal(ben) <> before or (select status from private.city_funding where id = (r ->> 'id')::uuid) <> 'expired' then raise exception 'expiry not refunded'; end if;
  perform pg_temp.as_user(ann);
  r := public.funding_pledge(gen_random_uuid(), 'NO', 'oslo', 'station', 50000);
  before := pg_temp.bal(ann);
  n := private.funding_refund((r ->> 'id')::uuid, 'cancelled');
  if n <> (r ->> 'stateShare')::bigint + 50000 or pg_temp.bal(ann) - before <> 50000 then raise exception 'cancel not refunded % %', n, pg_temp.bal(ann) - before; end if;

  r := public.city_specials('NO', 'oslo');
  select q ->> 'placeID' into g from jsonb_array_elements(r -> 'rare') q where q ->> 'kind' = 'corner';
  perform pg_temp.own(ann, pg_temp.spot(5));
  r := public.sealed_read('NO');
  if not exists (select 1 from jsonb_array_elements(r) x where x ->> 'placeID' = g) then raise exception 'rare place not offered for sealed bids %', r; end if;
  perform public.sealed_bid(g, (select (x ->> 'minimum')::bigint from jsonb_array_elements(r) x where x ->> 'placeID' = g), gen_random_uuid());
  perform pg_temp.fails(format('select public.city_lease(gen_random_uuid(), %L)', g), 'state_place');
  update private.sealed_lots set closes_at = now() - interval '1 second' where place_id = g;
  perform public.sealed_read('NO');
  if not exists (select 1 from public.city_holds where place_id = g and owner_id = ann) or (select role from public.city_places where id = g) <> 'plot' then raise exception 'sealed winner did not get the rare place'; end if;
  delete from public.city_holds where place_id = g;
  if (select role from public.city_places where id = g) <> 'public' then raise exception 'a freed rare place can be taken without bids'; end if;

  shop := pg_temp.own(ann, pg_temp.spot(0), null, 2);
  perform pg_temp.fails(format('select public.use_change(gen_random_uuid(), %L, ''shop'', 100000000000)', shop), 'invalid_request');
  perform pg_temp.fails(format('select public.use_change(gen_random_uuid(), %L, ''factory'', 100000000000)', shop), 'zone_refused');
  select (q ->> 'cost')::bigint into n from jsonb_array_elements(public.use_quote(shop)) q where q ->> 'kind' = 'restaurant' and q ->> 'refusal' is null;
  k := gen_random_uuid(); before := pg_temp.bal(ann);
  r := public.use_change(k, shop, 'restaurant', 100000000000);
  perform public.use_change(k, shop, 'restaurant', 100000000000);
  if before - pg_temp.bal(ann) <> (r ->> 'charged')::numeric or (r ->> 'charged')::bigint <> n then raise exception 'use change charged wrong %', r; end if;
  if not (select 'kitchen' = any (uses) from public.city_places where id = shop) then raise exception 'uses not changed'; end if;
  perform pg_temp.fails(format('select public.city_use(%L, ''anncafe'')', shop), 'still_building');
  update private.use_changes set ready_at = now() where place_id = shop;
  perform public.city_use(shop, 'anncafe');

  corner := pg_temp.spot(4);
  update private.popup_kinds set from_month = extract(month from now())::int % 12 + 1, to_month = extract(month from now())::int % 12 + 1 where kind = 'christmas';
  perform pg_temp.fails(format('select public.popup_open(gen_random_uuid(), %L, ''christmas'', 2)', corner), 'not_in_season');
  perform pg_temp.fails(format('select public.popup_open(gen_random_uuid(), %L, ''stall'', 9)', corner), 'invalid_request');
  select (q ->> 'weekly')::bigint * 3 into n from jsonb_array_elements(public.popup_quote(corner)) q where q ->> 'kind' = 'stall' and q ->> 'refusal' is null;
  k := gen_random_uuid(); before := pg_temp.bal(ann);
  r := public.popup_open(k, corner, 'stall', 3);
  perform public.popup_open(k, corner, 'stall', 3);
  if before - pg_temp.bal(ann) <> (r ->> 'charged')::numeric or (r ->> 'charged')::bigint <> n then raise exception 'popup charged wrong %', r; end if;
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.popup_open(gen_random_uuid(), %L, ''stall'', 1)', corner), 'place_taken');
  before := pg_temp.bal(ann);
  perform pg_temp.own(cat, corner);
  if pg_temp.bal(ann) <= before or exists (select 1 from private.city_popups where not done) then raise exception 'popup not refunded'; end if;

  perform pg_temp.firm(cat, 'catcafe', 'cafe');
  a := pg_temp.own(cat, pg_temp.spot(0, 'shopBuilding'), 'catcafe');
  perform pg_temp.as_user(ann);
  r := public.party_list('NO', 'oslo');
  if not exists (select 1 from jsonb_array_elements(r -> 'near') x where x ->> 'placeID' = a) then raise exception 'opening not seen %', r; end if;
  perform public.party_visit(a);
  if (public.party_visit(a) ->> 'visits')::int <> 1 then raise exception 'visit counted twice'; end if;
  k := gen_random_uuid(); before := pg_temp.bal(ann);
  perform public.party_gift(k, a, 'cake');
  perform public.party_gift(k, a, 'cake');
  if before - pg_temp.bal(ann) <> 1200 then raise exception 'gift charged wrong'; end if;
  perform pg_temp.fails(format('select public.party_gift(gen_random_uuid(), %L, ''flowers'')', a), 'already_sent');
  perform pg_temp.as_user(cat);
  perform pg_temp.fails(format('select public.party_visit(%L)', a), 'own_listing');

  perform pg_temp.fails(format('select public.rivalry_ask(%L, %L)', a, mall), 'not_same_trade');
  r := public.rivalry_ask(a, shop);
  vid := (r ->> 'id')::uuid;
  perform pg_temp.fails(format('select public.rivalry_answer(%L, true)', vid), 'not_found');
  perform pg_temp.as_user(ann);
  perform public.rivalry_answer(vid, true);
  update private.city_rivalries set ends_at = now() + private.game_days(4) - interval '1 second' where id = vid;
  r := public.rivalry_mine() -> 0;
  if (select counted from private.city_rivalries where id = vid) <> 3 or (r ->> 'myGuests')::bigint <= 0 or (r ->> 'theirGuests')::bigint <= 0 then raise exception 'server did not count %', r; end if;
  update private.city_rivalries set ends_at = now() - interval '1 second' where id = vid;
  r := public.rivalry_mine() -> 0;
  if r ->> 'status' <> 'done' or (r ->> 'won')::boolean is distinct from ((r ->> 'myGuests')::bigint > (r ->> 'theirGuests')::bigint) then raise exception 'winner wrong %', r; end if;
  if (r ->> 'myGuests')::bigint <> (select sum(private.rivalry_guests(x.id, x.b_place, x.b_owner, x.trade, d)) from private.city_rivalries x, generate_series(1, 7) d where x.id = vid) then
    raise exception 'count differs %', r;
  end if;
  if to_regprocedure('public.rivalry_report(uuid, bigint)') is not null then raise exception 'phone count still accepted'; end if;

  r := public.city_changes('NO', 'oslo');
  if jsonb_array_length(r -> 'changes') = 0 then raise exception 'no changes %', r; end if;
  if jsonb_array_length(public.city_changes('NO', 'oslo') -> 'changes') <> 0 then raise exception 'changes not marked seen'; end if;

  select substr(subject, 6) into g from public.player_market_base_prices where country_code = 'NO' and subject like 'good:%' order by subject limit 1;
  ref := private.pm_reference_server('NO', 'good:' || g, 0);
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (dan, 'stockLot', nextval('private.holding_ids'), g, 10, ref * 10);
  perform pg_temp.as_user(dan);
  k := gen_random_uuid();
  perform pg_temp.fails(format('select public.bargain_sell(%L, ''danplant'', ''goods'', ''NO'', %L, null, 10, %s)', k, g, round(ref * 0.6, 2)), 'company_open');
  delete from public.companies_public where owner_id = dan;
  perform pg_temp.fails(format('select public.bargain_sell(%L, ''danplant'', ''goods'', ''NO'', %L, null, 10, %s)', k, g, ref), 'not_a_bargain');
  perform pg_temp.fails(format('select public.bargain_sell(%L, ''danplant'', ''goods'', ''NO'', %L, null, 10, %s)', k, g, round(ref * 0.2, 2)), 'outside_band');
  r := public.bargain_sell(k, 'danplant', 'goods', 'NO', g, null, 10, round(ref * 0.6, 2));
  if not (r ->> 'bargain')::boolean or not (public.bargain_sell(k, 'danplant', 'goods', 'NO', g, null, 10, round(ref * 0.6, 2)) ->> 'duplicate')::boolean then raise exception 'bargain wrong %', r; end if;

  perform pg_temp.fails(format('select private.dispatch(''party_gift'', %L::jsonb, ''x'')', jsonb_build_object('place', a, 'gift', 'cake')), 'not_found');
  if not array['centre_rent', 'venture_sign', 'venture_sell_city', 'venture_buy_out', 'funding_pledge', 'funding_withdraw', 'use_change', 'popup_open', 'party_gift'] <@ private.money_ops() then raise exception 'money ops'; end if;
  perform public.export_my_data();

  dan := pg_temp.mk('Eve Together');
  plot := pg_temp.own(dan, pg_temp.spot(4));
  perform pg_temp.as_user(dan);
  r := public.venture_offer(plot, 'house', 1, ben, cat);
  perform pg_temp.as_user(cat);
  before := pg_temp.bal(cat);
  perform public.venture_sign(gen_random_uuid(), (r ->> 'id')::uuid, (r ->> 'loan')::bigint);
  delete from auth.users where id = dan;
  if pg_temp.bal(cat) <> before then raise exception 'loan lost when the owner deleted the account'; end if;
end $$;

do $$
declare
  own uuid := pg_temp.mk('Owen Round'); pal uuid := pg_temp.mk('Pia Round'); far uuid := pg_temp.mk('Far Round'); bld uuid := pg_temp.mk('Bo Round'); alt uuid := pg_temp.mk('Alt Round');
  r jsonb; q jsonb; plot text; second text; vid uuid; fid uuid; cost bigint; fee bigint; total bigint; before numeric; far_before numeric; pal_before numeric; own_before numeric; cp uuid; n bigint; k uuid; price numeric; want bigint;
begin
  perform pg_temp.as_user(own);
  perform public.city_browse('NO', 'oslo');
  select sum(ceil(g.value::numeric * 3) * coalesce(private.goods_price('NO', g.key), b.price)) into price
    from private.build_specs s, jsonb_each_text(s.materials) g join public.player_market_base_prices b on b.country_code = 'NO' and b.subject = 'good:' || g.key where s.kind = 'shop';
  want := round(price + 5 * 34 * 18000 + 60000);
  if private.construction_cost('NO', 'shop', 3) <> want then raise exception 'build cost % expected %', private.construction_cost('NO', 'shop', 3), want; end if;
  if (select count(*) from private.build_specs s, jsonb_each_text(s.materials) g where not exists (select 1 from public.player_market_base_prices b where b.country_code = 'NO' and b.subject = 'good:' || g.key)) > 0 then
    raise exception 'a material has no market price';
  end if;
  if private.construction_cost('NO', 'office', 6) <= private.construction_cost('NO', 'office', 4) then raise exception 'height not charged'; end if;

  plot := pg_temp.own(own, pg_temp.spot(4));
  perform pg_temp.fails(format('select public.venture_fund(%L, ''house'', 1, null, ''everyone'')', plot), 'invalid_request');
  r := public.venture_fund(plot, 'house', 2, null, 'friends');
  if public.venture_fund(plot, 'house', 2, null, 'friends') ->> 'id' <> r ->> 'id' then raise exception 'two rounds'; end if;
  vid := (r ->> 'id')::uuid; fid := (r ->> 'fundingID')::uuid; total := (r ->> 'loan')::bigint;
  if total <> private.construction_cost('NO', 'house', 2) or (r ->> 'builderFee')::bigint <> 0 or (select target from private.city_funding where id = fid) <> total then raise exception 'round not at real cost %', r; end if;
  perform pg_temp.as_user(far);
  perform pg_temp.fails(format('select public.funding_pledge(gen_random_uuid(), null, null, null, 20000, %L)', fid), 'not_found');
  insert into public.friendships (requester_id, addressee_id, status) values (own, pal, 'accepted');
  perform pg_temp.fails(format('select public.funding_invite(%L, %L)', fid, pal), 'not_found');
  perform pg_temp.as_user(own);
  perform pg_temp.fails(format('select public.funding_invite(%L, %L)', fid, far), 'friends_only');
  perform public.funding_invite(fid, pal);
  insert into public.friendships (requester_id, addressee_id, status) values (own, alt, 'accepted');
  update public.profiles set link_key = 'same-person' where id in (own, alt);
  perform pg_temp.as_user(alt);
  perform pg_temp.fails(format('select public.funding_pledge(gen_random_uuid(), null, null, null, 20000, %L)', fid), 'own_listing');
  perform pg_temp.as_user(pal);
  if not exists (select 1 from jsonb_array_elements(public.funding_read('NO', 'oslo')) x where x ->> 'id' = fid::text and (x ->> 'owned')::boolean) then raise exception 'friend does not see the round'; end if;
  perform pg_temp.fails(format('select public.funding_pledge(gen_random_uuid(), null, null, null, %s, %L)', total + 1, fid), 'over_target');
  before := pg_temp.bal(pal);
  perform public.funding_pledge(gen_random_uuid(), null, null, null, 30000, fid);
  update private.city_ventures set created_at = now() - interval '40 days' where id = vid;
  perform private.together_tick();
  if (select status from private.city_ventures where id = vid) <> 'open' then raise exception 'a funding round expired with the loan offer'; end if;
  update private.city_funding set expires_at = now() - interval '1 second' where id = fid;
  perform private.funding_expire();
  if pg_temp.bal(pal) <> before or (select status from private.city_ventures where id = vid) <> 'cancelled' then raise exception 'expired round not refunded'; end if;

  perform pg_temp.as_user(own);
  r := public.venture_fund(plot, 'house', 2, null, 'open');
  vid := (r ->> 'id')::uuid; fid := (r ->> 'fundingID')::uuid; total := (r ->> 'loan')::bigint;
  perform pg_temp.as_user(pal);
  before := pg_temp.bal(pal);
  perform public.funding_pledge(gen_random_uuid(), null, null, null, 40000, fid);
  perform pg_temp.as_user(own);
  perform public.venture_cancel(vid);
  if pg_temp.bal(pal) <> before or (select status from private.city_funding where id = fid) <> 'cancelled' then raise exception 'cancel not refunded'; end if;

  r := public.venture_fund(plot, 'house', 2, null, 'open');
  vid := (r ->> 'id')::uuid; fid := (r ->> 'fundingID')::uuid; total := (r ->> 'loan')::bigint;
  perform pg_temp.as_user(pal);
  pal_before := pg_temp.bal(pal);
  perform public.funding_pledge(gen_random_uuid(), null, null, null, total / 4, fid);

  insert into auth.users (id, aud, role) values (gen_random_uuid(), 'authenticated', 'authenticated') returning id into cp;
  insert into public.profiles (id, display_name, adult_confirmed, country_code) values (cp, 'Computer Co', true, 'NO');
  delete from private.computer_players where country_code = 'NO' and slot = 1;
  insert into private.computer_players (user_id, cp_key, country_code, slot, boldness, cash) values (cp, 'cp-NO-2', 'NO', 1, 0.5, 0);
  delete from private.computer_players where country_code = 'NO' and slot = 0;
  perform private.funding_computers();
  perform private.funding_computers();
  select coalesce(sum(amount), 0) into n from private.city_pledges where funding_id = fid and funder_id = cp;
  if n <> greatest(10000, total * 2 / 100) then raise exception 'computer pledge % of %', n, total; end if;
  update public.city_rules set value = 100 where key = 'fundingComputerMaxPercent';
  update public.city_rules set value = 40 where key = 'fundingComputerStepPercent';
  update private.city_pledges set at = now() - interval '400 days' where funding_id = fid and funder_id = cp;
  perform private.funding_computers();
  update private.city_pledges set at = now() - interval '400 days' where funding_id = fid and funder_id = cp;
  perform private.funding_computers();
  select sum(amount) into n from private.city_pledges where funding_id = fid and funder_id = cp;
  if n > total / 2 or n < total * 45 / 100 then raise exception 'computers hold % of %', n, total; end if;
  if (select status from private.city_funding where id = fid) <> 'open' then raise exception 'computers closed a round'; end if;
  update public.city_rules set value = 50 where key = 'fundingComputerMaxPercent';
  update public.city_rules set value = 2 where key = 'fundingComputerStepPercent';

  perform pg_temp.as_user(far);
  far_before := pg_temp.bal(far);
  n := total - private.funding_raised(fid);
  r := public.funding_pledge(gen_random_uuid(), null, null, null, n, fid);
  if r ->> 'status' <> 'funded' or (select status from private.city_ventures where id = vid) <> 'building' then raise exception 'not started %', r; end if;
  if (select built_kind from public.city_holds where place_id = plot) <> 'house' then raise exception 'nothing built'; end if;
  perform pg_temp.fails(format('select public.funding_withdraw(gen_random_uuid(), %L)', fid), 'binding');
  update private.city_ventures set ready_at = now() - interval '1 second' where id = vid;
  update public.city_holds set built_ready_at = now() - interval '1 second' where place_id = plot;
  perform pg_temp.fails(format('select public.venture_buy_out(gen_random_uuid(), %L)', vid), 'not_found');
  perform pg_temp.as_user(own);
  select x into r from jsonb_array_elements(public.venture_mine()) x where x ->> 'id' = vid::text;
  if r ->> 'status' <> 'built' or (r ->> 'buyOut')::bigint < total then raise exception 'buy out price %', r; end if;
  pal_before := pg_temp.bal(pal); far_before := pg_temp.bal(far); own_before := pg_temp.bal(own);
  k := gen_random_uuid();
  r := public.venture_buy_out(k, vid);
  perform public.venture_buy_out(k, vid);
  if own_before - pg_temp.bal(own) <> (r ->> 'lenderGot')::numeric then raise exception 'owner paid % for %', own_before - pg_temp.bal(own), r; end if;
  select amount into n from private.city_pledges where funding_id = fid and funder_id = pal and refunded_at is null;
  if pg_temp.bal(pal) - pal_before < n or abs((pg_temp.bal(pal) - pal_before) - floor((r ->> 'lenderGot')::numeric * n / total)) > 1 then raise exception 'share of the loan wrong % %', pg_temp.bal(pal) - pal_before, r; end if;
  if private.venture_on(plot) or not exists (select 1 from public.city_holds where place_id = plot and owner_id = own) then raise exception 'owner did not keep the place'; end if;

  second := pg_temp.own(own, pg_temp.spot(4));
  perform pg_temp.as_user(own);
  r := public.venture_fund(second, 'house', 2, bld, 'open');
  vid := (r ->> 'id')::uuid; fid := (r ->> 'fundingID')::uuid; total := (r ->> 'loan')::bigint; fee := (r ->> 'builderFee')::bigint; cost := (r ->> 'cost')::bigint;
  if fee <> cost * 12 / 100 or (select kind from private.city_funding where id = fid) <> 'jointBuild' then raise exception 'joint build round %', r; end if;
  perform pg_temp.as_user(pal);
  perform pg_temp.fails(format('select public.funding_pledge(gen_random_uuid(), null, null, null, 20000, %L)', fid), 'builder_not_signed');
  perform pg_temp.as_user(bld);
  perform public.venture_sign(gen_random_uuid(), vid, total);
  perform pg_temp.fails(format('select public.funding_pledge(gen_random_uuid(), null, null, null, 20000, %L)', fid), 'own_listing');
  perform pg_temp.as_user(pal);
  pal_before := pg_temp.bal(pal);
  r := public.funding_pledge(gen_random_uuid(), null, null, null, total, fid);
  if r ->> 'status' <> 'funded' then raise exception 'joint round not funded'; end if;
  delete from public.city_holds where place_id = second;
  if pg_temp.bal(pal) >= pal_before or pg_temp.bal(pal) <= pal_before - total then raise exception 'lender not paid back when the place went %', pg_temp.bal(pal) - pal_before; end if;

  second := pg_temp.own(own, pg_temp.spot(4));
  perform pg_temp.as_user(own);
  r := public.venture_fund(second, 'house', 2, null, 'open');
  fid := (r ->> 'fundingID')::uuid;
  perform pg_temp.as_user(pal);
  before := pg_temp.bal(pal);
  perform public.funding_pledge(gen_random_uuid(), null, null, null, 25000, fid);
  delete from auth.users where id = own;
  if pg_temp.bal(pal) <> before then raise exception 'pledge lost when the owner deleted the account'; end if;

  perform pg_temp.as_user(far);
  select x into q from jsonb_array_elements(public.funding_read('NO', 'oslo')) x where x ->> 'kind' = 'theatre';
  total := (q ->> 'target')::bigint;
  if (q ->> 'stateShare')::bigint <> total / 2 then raise exception 'state share %', q; end if;
  select coalesce((select balance from public.treasuries where country_code = 'NO'), 0) into price;
  r := public.funding_pledge(gen_random_uuid(), 'NO', 'oslo', 'theatre', 20000);
  fid := (r ->> 'id')::uuid;
  if (r ->> 'raised')::bigint <> total / 2 + 20000 or (select balance from public.treasuries where country_code = 'NO') <> price - total / 2 then raise exception 'state did not pledge %', r; end if;
  if not exists (select 1 from jsonb_array_elements(r -> 'funders') x where (x ->> 'state')::boolean) then raise exception 'state missing on the plaque'; end if;
  perform private.funding_refund(fid, 'cancelled');
  if (select balance from public.treasuries where country_code = 'NO') <> price then raise exception 'state share not returned'; end if;

  if public.funding_badge() ->> 'tier' is not null then raise exception 'badge for a cancelled project %', public.funding_badge(); end if;
  r := public.funding_pledge(gen_random_uuid(), 'NO', 'oslo', 'theatre', 20000);
  fid := (r ->> 'id')::uuid;
  if public.funding_badge() ->> 'tier' is not null then raise exception 'badge before funding'; end if;
  perform pg_temp.as_user(pal);
  perform public.funding_pledge(gen_random_uuid(), 'NO', 'oslo', 'theatre', total - total / 2 - 20000);
  if public.funding_badge(far) ->> 'tier' <> 'bronze' or public.funding_badge() ->> 'tier' <> 'gold' then raise exception 'badges % %', public.funding_badge(far), public.funding_badge(); end if;
  update public.city_rules set value = 20000 where key = 'badgeSilver';
  if public.funding_badge(far) ->> 'tier' <> 'silver' then raise exception 'thresholds not tunable'; end if;
end $$;
