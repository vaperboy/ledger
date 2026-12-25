create function private.sealed_guard(p_place text) returns void language plpgsql security definer set search_path = '' as $$
declare r record;
begin
  for r in select id from private.sealed_lots where place_id = p_place and done_at is null loop
    perform private.sealed_close(r.id);
    if exists (select 1 from private.sealed_lots where id = r.id and done_at is null) then raise exception 'sealed_bids' using errcode = 'P0001'; end if;
  end loop;
end $$;
revoke all on function private.sealed_guard(text) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION public.city_buy(p_key uuid, p_place text, p_at_most bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); p public.city_places; h public.city_holds; open_places int; held int; price bigint; levy bigint := 0; fee bigint := 0; done jsonb;
  seller uuid; args jsonb := jsonb_build_object('place', p_place, 'atMost', p_at_most);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'buy', args);
  if done is not null then return done; end if;
  if private.pm_num('grace.block_big') >= 1 and private.in_grace(uid) then raise exception 'in_grace' using errcode = 'P0001'; end if;
  p := private.city_lock_place(p_place);
  open_places := private.city_open_places(p.country_code, p.city_id, p.area);
  held := private.city_held(uid, p.country_code, p.city_id, p.area);
  select * into h from public.city_holds where place_id = p.id for update;
  if not found then
    if p.role in ('home', 'public') then raise exception 'state_place' using errcode = 'P0001', detail = 'This is a home or a public building of the town.'; end if;
    price := p.base_price * private.city_multiplier(held + 1, open_places) / 1000 * private.city_demand_mille(p.country_code, p.city_id, p.area) / 1000;
  else
    seller := h.owner_id;
    if seller = uid or h.tenure <> 'own' or h.ask_price is null or private.is_blocked_between(uid, seller) then raise exception 'place_taken' using errcode = 'P0001'; end if;
    if private.linked(uid, seller) then raise exception 'own_listing' using errcode = 'P0001'; end if;
    perform private.company_seen(uid);
  perform private.company_seen(seller);
  if private.same_device(uid, seller) then raise exception 'same_device' using errcode = 'P0001'; end if;
    if not private.pm_in_band(h.ask_price, p.base_price) then raise exception 'outside_band' using errcode = 'P0001'; end if;
    if private.city_listed(seller, h.asset_kind, h.item_id) then raise exception 'place_listed' using errcode = 'P0001'; end if;
    price := h.ask_price;
    levy := p.base_price * private.city_multiplier(held + 1, open_places) / 1000 - p.base_price;
    fee := ceil(private.pm_fee(price))::bigint;
  end if;
  perform private.city_starter_ok(uid, p);
  if seller is null then perform private.sealed_guard(p.id); end if;
  if seller is null and private.sealed_place(uid, p) then raise exception 'sealed_bids' using errcode = 'P0001'; end if;
  if p_at_most is not null and price + levy > p_at_most then raise exception 'price_changed' using errcode = 'P0001', detail = (price + levy)::text; end if;
  if not private.city_can_pay(uid, price + levy) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.city_note(uid, -price, 'city_purchase', 'Place bought', 'Bought ' || p.address || '.', p.id, jsonb_build_object('tone', 'good'));
  if levy > 0 then perform private.city_note(uid, -levy, 'city_levy', 'City fee for holding much of an area', 'Fee for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n')); end if;
  if seller is null then
    insert into public.city_holds (place_id, owner_id, tenure, source, paid, billed_until, empty_since)
      values (p.id, uid, 'own', 'city', price, now() + private.city_period(), now()) returning * into h;
    perform private.city_taken_more(p.country_code, p.city_id, p.area);
  else
    if h.item_id is not null then
      delete from public.player_holdings where owner_id = seller and kind = h.asset_kind and item_id = h.item_id;
      if found then insert into public.holding_retired (owner_id, kind, item_id) values (seller, h.asset_kind, h.item_id) on conflict do nothing; end if;
    end if;
    update public.city_holds set owner_id = uid, source = 'player', company_key = null, asset_kind = null, item_id = null, paid = price, ask_price = null,
      arrears = 0, missed = 0, billed_until = now() + private.city_period(), empty_since = now(), since = now() where place_id = p.id returning * into h;
    perform private.together_sale_pay(seller, p, price - fee, fee);
  end if;
  return private.city_remember(uid, p_key, 'buy', args, private.city_hold_json(h) || jsonb_build_object('charged', price + levy));
end $function$;

CREATE OR REPLACE FUNCTION public.city_lease(p_key uuid, p_place text, p_company_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); p public.city_places; h public.city_holds; done jsonb; args jsonb := jsonb_build_object('place', p_place, 'company', p_company_key);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'lease', args);
  if done is not null then return done; end if;
  p := private.city_lock_place(p_place);
  if p.role not in ('home', 'public') then perform private.sealed_guard(p.id); end if;
  h := private.city_take_lease(uid, p, p_company_key);
  perform private.city_taken_more(p.country_code, p.city_id, p.area);
  return private.city_remember(uid, p_key, 'lease', args, private.city_hold_json(h) || jsonb_build_object('charged', h.deposit + h.monthly_rent));
end $function$;

CREATE OR REPLACE FUNCTION private.city_service_pair(p_payer uuid, p_provider uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_payer is not null and private.linked(p_payer, p_provider) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  if p_payer is not null then
    perform private.company_seen(p_payer);
  perform private.company_seen(p_provider);
  if private.same_device(p_payer, p_provider) then raise exception 'same_device' using errcode = 'P0001'; end if;
  end if;
  if p_payer is not null and private.is_blocked_between(p_payer, p_provider) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if (select count(*) from public.city_service_done d where d.provider_id = p_provider and d.payer_id is not distinct from p_payer
        and d.done_at > now() - interval '7 days') >= private.city_num('servicePairPerWeek') then
    raise exception 'pair_limit' using errcode = 'P0001';
  end if;
end $function$;

CREATE OR REPLACE FUNCTION public.building_take(p_key uuid, p_place text, p_level integer, p_part integer, p_rent bigint, p_company_key text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); p public.city_places; f private.building_floors; done jsonb; dep bigint;
  args jsonb := jsonb_build_object('place', p_place, 'level', p_level, 'part', p_part, 'rent', p_rent, 'company', p_company_key);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'floor_take', args);
  if done is not null then return done; end if;
  p := private.city_lock_place(p_place);
  select * into f from private.building_floors where place_id = p.id and level = p_level and part = p_part for update;
  if not found or f.tenant_id is not null or f.ask_rent is null or private.is_blocked_between(uid, f.landlord_id) then raise exception 'floor_taken' using errcode = 'P0001'; end if;
  if f.landlord_id = uid or private.linked(uid, f.landlord_id) then raise exception 'own_listing' using errcode = 'P0001'; end if;
  perform private.company_seen(uid);
  perform private.company_seen(f.landlord_id);
  if private.same_device(uid, f.landlord_id) then raise exception 'same_device' using errcode = 'P0001'; end if;
  if f.ask_rent <> p_rent then raise exception 'price_changed' using errcode = 'P0001'; end if;
  if p_company_key is not null and not exists (select 1 from public.companies_public c where c.owner_id = uid and c.company_key = p_company_key) then raise exception 'unknown_company' using errcode = 'P0001'; end if;
  dep := f.ask_rent * private.city_num('depositMonths')::bigint;
  if not private.city_can_pay(uid, dep + f.ask_rent) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  perform private.city_note(uid, -(dep + f.ask_rent), 'city_floor_take', 'You rented a floor', 'Deposit and first rent for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n', 'companyKey', p_company_key));
  perform private.city_note(f.landlord_id, f.ask_rent, 'city_floor_rent', 'A floor was rented', private.display_name(uid) || ' moved in at ' || p.address || '.', p.id, jsonb_build_object('tone', 'good'));
  update private.building_floors set tenant_id = uid, company_key = p_company_key, rent = f.ask_rent, ask_rent = null, deposit = dep, arrears = 0, missed = 0,
    billed_until = now() + private.city_period(), notice_at = null, since = now() where place_id = p.id and level = p_level and part = p_part;
  return private.city_remember(uid, p_key, 'floor_take', args, jsonb_build_object('charged', dep + f.ask_rent, 'rent', f.ask_rent, 'deposit', dep));
end $function$;

CREATE OR REPLACE FUNCTION public.road_sue(p_taking uuid, p_firm uuid DEFAULT NULL::uuid, p_firm_company text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); t private.road_takings; j private.road_projects; f jsonb; o record; court bigint; fee bigint := 0; address text;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into t from private.road_takings where id = p_taking and owner_id = uid for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if t.status <> 'offered' or t.deadline <= now() or t.tenure <> 'own' then raise exception 'road_closed' using errcode = 'P0001'; end if;
  if p_firm is not null and not coalesce(private.road_firm_ok(uid, p_firm, p_firm_company), false) then raise exception 'road_firm' using errcode = 'P0001'; end if;
  if p_firm is not null then
    perform private.company_seen(uid);
  perform private.company_seen(p_firm);
  if private.same_device(uid, p_firm) then raise exception 'road_firm' using errcode = 'P0001'; end if;
  end if;
  select * into j from private.road_projects where id = t.project_id;
  court := private.road_fee(t.value, 'roadCourtPercent', 'roadCourtMin');
  if p_firm is not null then fee := private.road_fee(t.value, 'roadFirmPercent', 'roadFirmMin'); end if;
  if not private.city_can_pay(uid, court + fee) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  f := private.road_facts(t);
  select * into o from private.road_odds(f, p_firm is not null);
  select p.address into address from public.city_places p where p.id = t.place_id;
  perform private.city_note(uid, -court, 'city_court', 'Court fee paid', 'Your case about ' || address || '.', t.place_id, jsonb_build_object('tone', 'n'));
  perform private.road_book(j.country_code, j.city_id, court, 'court_fee', t.id::text);
  if p_firm is not null then
    perform private.city_note(uid, -fee, 'city_court', 'Law firm paid', 'Your case about ' || address || '.', t.place_id, jsonb_build_object('tone', 'n'));
    perform private.city_note(p_firm, fee, 'city_case', 'A case for your law firm', 'The case about ' || address || '.', t.place_id,
      jsonb_build_object('tone', 'good', 'companyKey', p_firm_company));
  end if;
  update private.road_takings set status = 'sued', suit_ends = now() + make_interval(days => private.city_num('roadSuitDays')::int), court_fee = court,
    firm_owner = p_firm, firm_company = p_firm_company, firm_fee = fee, odds_more = o.more, odds_moved = o.moved where id = t.id;
  return jsonb_build_object('status', 'sued', 'courtFee', court, 'firmFee', fee, 'more', o.more, 'moved', o.moved);
end $function$;

CREATE OR REPLACE FUNCTION public.city_agent_ask(p_listing uuid, p_agent uuid, p_company text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); l public.home_listings; spot public.city_places; made uuid;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into l from public.home_listings where id = p_listing and seller_id = uid and status in ('open', 'agreed') for update;
  if not found then raise exception 'not_found' using errcode = 'P0001'; end if;
  if p_agent = uid then raise exception 'own_building' using errcode = 'P0001'; end if;
  if private.city_service_company(p_agent, p_company) <> 'estate' then raise exception 'wrong_trade' using errcode = 'P0001'; end if;
  if private.linked(uid, p_agent) then raise exception 'linked_account' using errcode = 'P0001'; end if;
  perform private.company_seen(uid);
  perform private.company_seen(p_agent);
  if private.same_device(uid, p_agent) then raise exception 'same_device' using errcode = 'P0001'; end if;
  if private.is_blocked_between(uid, p_agent) then raise exception 'not_found' using errcode = 'P0001'; end if;
  if exists (select 1 from public.city_agent_mandates where listing_id = l.id and status in ('asked', 'accepted')) then raise exception 'already_called' using errcode = 'P0001'; end if;
  if (select count(*) from public.city_agent_mandates m join public.home_listings h on h.id = m.listing_id
        where m.agent_id = p_agent and m.agent_company = p_company and m.status in ('asked', 'accepted') and h.status in ('open', 'agreed'))
       >= private.city_num('agentOpenPerCompany') then
    raise exception 'company_full' using errcode = 'P0001';
  end if;
  spot := private.city_agent_spot(uid, l.building_id);
  insert into public.city_agent_mandates (listing_id, seller_id, agent_id, agent_company, place_id, area, country_code, fee_mille)
    values (l.id, uid, p_agent, p_company, spot.id, spot.area, l.country_code, private.city_num('agentFeeMille')::int) returning id into made;
  perform private.city_service_tell(p_agent, 'city_service_offer', 'Home to sell', 'An owner asks your agency to sell a home.', made::text, 'bid');
  return made;
end $function$;

CREATE OR REPLACE FUNCTION private.sealed_place(uid uuid, p city_places)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select private.city_num('sealedBids') >= 1 and not p.starter
     and (coalesce(to_jsonb(p) ->> 'role', '') not in ('home', 'public') or exists (select 1 from private.rare_places rp where rp.place_id = p.id and rp.kind is not null))
     and (p.kind = 'emptyPlot' or exists (select 1 from private.rare_places r where r.place_id = p.id))
     and not exists (select 1 from public.city_holds h where h.place_id = p.id)
    and not exists (select 1 from private.road_taken t where t.place_id = p.id)
    and not exists (select 1 from private.road_takings t where t.free_place = p.id and t.owner_id <> uid and coalesce(t.decided_at, t.deadline) + make_interval(days => private.city_num('roadPickDays')::int) > now())
     and exists (select 1 from public.city_holds h where h.owner_id = uid);
$function$;

CREATE OR REPLACE FUNCTION private.sealed_close(p_lot uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l private.sealed_lots; p public.city_places; b private.sealed_bids; winner uuid;
begin
  select * into l from private.sealed_lots where id = p_lot for update;
  if not found or l.done_at is not null or l.closes_at > now() then return; end if;
  select * into p from public.city_places where id = l.place_id for update;
  if not exists (select 1 from public.city_holds where place_id = l.place_id) then
    select s.bidder_id into winner from private.sealed_bids s join public.profiles u on u.id = s.bidder_id and u.deleted_at is null
     where s.lot_id = l.id order by s.amount desc, s.created_at, s.bidder_id limit 1;
  end if;
  if winner is not null then
    begin
      insert into public.city_holds (place_id, owner_id, tenure, source, paid, billed_until, empty_since)
        select l.place_id, winner, 'own', 'city', s.amount, now() + private.city_period(), now() from private.sealed_bids s where s.lot_id = l.id and s.bidder_id = winner
        order by s.amount desc limit 1;
    exception when raise_exception then winner := null;
    end;
  end if;
  for b in select * from private.sealed_bids where lot_id = l.id order by bidder_id loop
    if b.bidder_id is distinct from winner then
      update private.sealed_bids set won = false where lot_id = l.id and bidder_id = b.bidder_id;
      perform private.settle(b.bidder_id, b.amount, private.wallet_currency(b.bidder_id), 'property_release', 'sealed:' || l.id, 'Your sealed bid is back',
        jsonb_build_object('amount', b.amount, 'place', l.place_id));
      perform private.sale_tell(b.bidder_id, l.id, 'sealed_lost', 'Sealed bid not taken', 'Your money for ' || p.address || ' is back.', 'n');
    else
      update private.sealed_bids set won = true where lot_id = l.id and bidder_id = b.bidder_id;
      perform private.treasury_post(l.country_code, b.amount, 'sealed_sale', l.id::text);
      perform private.city_taken_more(p.country_code, p.city_id, p.area);
      perform private.sale_tell(b.bidder_id, l.id, 'sealed_won', 'Your sealed bid won', p.address || ' is yours.', 'good');
    end if;
  end loop;
  update private.sealed_lots set done_at = now() where id = l.id;
end $function$;

CREATE OR REPLACE FUNCTION private.road_free_place(cc text, p_city text, p_near city_places)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p.id from public.city_places p
   where p.country_code = cc and p.city_id = p_city and p.kind = 'emptyPlot' and not p.starter and p.role not in ('home', 'public')
     and not exists (select 1 from public.city_holds h where h.place_id = p.id)
     and not exists (select 1 from private.road_taken t where t.place_id = p.id)
     and not exists (select 1 from private.sealed_lots l where l.place_id = p.id and l.done_at is null)
     and not exists (select 1 from private.road_takings t where t.free_place = p.id and coalesce(t.decided_at, t.deadline) + make_interval(days => private.city_num('roadPickDays')::int) > now())
   order by (p.area <> p_near.area), (p.x - p_near.x) * (p.x - p_near.x) + (p.y - p_near.y) * (p.y - p_near.y), p.id limit 1;
$function$;
