create function private.city_asset_gone(p_owner uuid, p_kind text, p_item bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_kind is null or p_item is null or p_kind not in ('plot', 'building') then return; end if;
  update public.home_listings set status = 'withdrawn' where p_kind = 'building' and seller_id = p_owner and building_id = p_item and status = 'open';
  update public.player_market_listings set status = 'withdrawn', closed_at = now() where seller_id = p_owner and status = 'live' and asset_keys && array[p_kind || ':' || p_item];
  delete from public.player_holdings where owner_id = p_owner and kind = p_kind and item_id = p_item;
  insert into public.holding_retired (owner_id, kind, item_id) values (p_owner, p_kind, p_item) on conflict do nothing;
end $$;
revoke all on function private.city_asset_gone(uuid, text, bigint) from public, anon, authenticated;

CREATE OR REPLACE FUNCTION private.city_listed(uid uuid, k text, item bigint)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select k is not null and (exists (select 1 from public.player_market_listings l where l.seller_id = uid and l.status in ('live', 'agreed') and l.asset_keys && array[k || ':' || item])
    or (k = 'building' and exists (select 1 from public.home_listings h where h.seller_id = uid and h.building_id = item and (h.status = 'agreed' or (h.status = 'open' and h.expires_at > now())))));
$function$;

CREATE OR REPLACE FUNCTION private.sale_transfer(p_kind text, p_listing uuid, p_buyer uuid, p_price numeric, p_request uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare l public.home_listings; fee numeric; v numeric; m public.player_market_listings;
begin
  if p_kind in ('plot', 'building') then
    select * into m from public.player_market_listings where id = p_listing and private.sale_place_kind(kind) = p_kind for update;
    if not found or m.status not in ('live', 'agreed') then raise exception 'gone' using errcode = 'P0001'; end if;
    if not private.sale_fits(p_kind, p_listing, p_price) then raise exception 'outside_band' using errcode = 'P0001'; end if;
    update public.player_market_listings set status = 'live', unit_price = round(p_price, 2), expires_at = greatest(expires_at, now() + interval '1 hour') where id = p_listing;
    perform private.pm_buy_as(p_buyer, p_listing, p_request);
    select * into m from public.player_market_listings where id = p_listing;
    if m.forced then perform private.sale_forced_place_done(m); end if;
    return;
  end if;
  if p_kind <> 'home' then raise exception 'not_found' using errcode = 'P0001'; end if;
  select * into l from public.home_listings where id = p_listing for update;
  if not found or l.status not in ('open', 'agreed') then raise exception 'gone' using errcode = 'P0001'; end if;
  v := private.home_value(l.seller_id, l.building_id, l.design, l.country_code);
  if exists (select 1 from public.city_holds h where h.owner_id = l.seller_id and h.asset_kind = 'building' and h.item_id = l.building_id and private.venture_on(h.place_id)) then raise exception 'gone' using errcode = 'P0001'; end if;
  if not private.sale_fits('home', p_listing, p_price) then raise exception 'outside_band' using errcode = 'P0001', detail = round(v, 2)::text; end if;
  if private.home_listed_elsewhere(l.seller_id, l.building_id) then raise exception 'gone' using errcode = 'P0001'; end if;
  if not private.is_computer(p_buyer) and private.money_balance(p_buyer) < p_price then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  fee := round(p_price * private.pm_num('home.fee'), 2);
  update public.home_listings set status = 'sold', price = p_price, buyer_id = p_buyer, buy_request_id = p_request, sold_at = now() where id = l.id returning * into l;
  delete from public.player_holdings where owner_id = l.seller_id and kind = 'building' and item_id = l.building_id;
  insert into public.holding_retired (owner_id, kind, item_id) values (l.seller_id, 'building', l.building_id) on conflict do nothing;
  perform private.city_move(l.seller_id, null, 'building', l.building_id, null);
  perform private.land_move(l.seller_id, null, 'building', l.building_id, null);
  delete from public.home_shows where owner_id = l.seller_id and home_key = 'b' || l.building_id;
  perform private.settle(p_buyer, -p_price, private.wallet_currency(p_buyer), 'home_buy', l.id::text || ':buy', 'You bought ' || l.title,
    jsonb_build_object('homeListingID', l.id, 'price', p_price));
  perform private.settle(l.seller_id, p_price - fee, private.wallet_currency(l.seller_id), 'home_sale', l.id::text || ':sale', 'You sold ' || l.title,
    jsonb_build_object('homeListingID', l.id, 'buildingID', l.building_id, 'price', p_price, 'fee', fee));
end $function$;

CREATE OR REPLACE FUNCTION public.home_list(p_request_id uuid, p_building bigint, p_design text, p_country text, p_city text, p_title text, p_price numeric, p_package jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); l public.home_listings; v numeric;
begin
  perform private.require_free(uid, 'trade');
  if p_request_id is null or p_building is null or p_price is null or p_price <= 0 or p_package is null or jsonb_typeof(p_package) <> 'object'
     or coalesce(p_country, '') !~ '^[A-Z]{2}$' or p_city is null or char_length(p_city) not between 1 and 64
     or p_title is null or char_length(btrim(p_title)) not between 1 and 60 or char_length(p_package::text) > 40000 then
    raise exception 'invalid_home' using errcode = 'P0001';
  end if;
  if private.name_problem(p_title) is not null then raise exception 'text_not_allowed' using errcode = 'P0001'; end if;
  perform pg_advisory_xact_lock(hashtextextended('home.' || uid::text, 0));
  select * into l from public.home_listings where seller_id = uid and request_id = p_request_id;
  if found then return private.home_json(l) || jsonb_build_object('duplicate', true); end if;
  update public.home_listings set status = 'expired' where seller_id = uid and status = 'open' and expires_at < now();
  if exists (select 1 from public.home_listings where seller_id = uid and building_id = p_building and status = 'sold') then raise exception 'not_held' using errcode = 'P0001'; end if;
  v := private.home_value(uid, p_building, p_design, p_country);
  if exists (select 1 from public.city_holds h where h.owner_id = uid and h.asset_kind = 'building' and h.item_id = p_building and private.venture_on(h.place_id)) then raise exception 'venture_open' using errcode = 'P0001'; end if;
  if private.home_listed_elsewhere(uid, p_building) then raise exception 'listed_elsewhere' using errcode = 'P0001'; end if;
  if p_price < v * private.pm_num('home.band_low') - 0.005 or p_price > v * private.pm_num('home.band_high') + 0.005 then
    raise exception 'outside_band' using errcode = 'P0001', detail = round(v, 2)::text;
  end if;
  if exists (select 1 from public.home_listings where seller_id = uid and building_id = p_building and status = 'open') then
    raise exception 'already_listed' using errcode = 'P0001';
  end if;
  insert into public.home_listings (seller_id, request_id, building_id, design, class, country_code, city, title, currency, value, price, package, expires_at)
    values (uid, p_request_id, p_building, p_design, (select class from public.home_designs where design = p_design), p_country, p_city, btrim(p_title), private.wallet_currency(uid), round(v, 2), round(p_price, 2), p_package,
            now() + make_interval(days => private.pm_num('home.days')::int))
    returning * into l;
  return private.home_json(l) || jsonb_build_object('duplicate', false);
end $function$;

CREATE OR REPLACE FUNCTION public.city_give_up(p_key uuid, p_place text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; back bigint := 0; done jsonb; args jsonb := jsonb_build_object('place', p_place);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'give_up', args);
  if done is not null then return done; end if;
  p := private.city_lock_place(p_place);
  select * into h from public.city_holds where place_id = p.id and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  if private.venture_on(p.id) then raise exception 'venture_open' using errcode = 'P0001'; end if;
  if private.city_listed(uid, h.asset_kind, h.item_id) then raise exception 'place_listed' using errcode = 'P0001'; end if;
  if h.source <> 'saved' then
    back := case when h.tenure = 'lease' then greatest(0, h.deposit - h.arrears)
      else greatest(0, p.base_price * private.city_num('sellBackPercent')::bigint / 100 - h.arrears) end;
  end if;
  delete from public.city_holds where place_id = p.id;
  if h.source <> 'saved' then perform private.city_asset_gone(uid, h.asset_kind, h.item_id); end if;
  if back > 0 then
    perform private.city_note(uid, back, 'city_refund', case when h.tenure = 'lease' then 'Deposit returned' else 'Sold back to the city' end, p.address || '.', p.id, jsonb_build_object('tone', 'good'));
  end if;
  return private.city_remember(uid, p_key, 'give_up', args, jsonb_build_object('placeID', p.id, 'returned', back));
end $function$;

CREATE OR REPLACE FUNCTION private.road_settle(p_taking uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare t private.road_takings; j private.road_projects; h public.city_holds; address text; outcome text := 'paid'; amount bigint; extra bigint := 0; draw int;
begin
  select * into t from private.road_takings where id = p_taking for update;
  if not found or t.status not in ('offered', 'accepted', 'sued') then return; end if;
  if (t.status = 'sued' and t.suit_ends > now()) or (t.status <> 'sued' and t.deadline > now()) then return; end if;
  select * into j from private.road_projects where id = t.project_id;
  select p.address into address from public.city_places p where p.id = t.place_id;
  select * into h from public.city_holds where place_id = t.place_id for update;
  if not found or h.owner_id <> t.owner_id then
    update private.road_takings set status = 'gone', decided_at = now() where id = t.id;
    perform private.road_book(j.country_code, j.city_id, t.total, 'returned', t.id::text);
    insert into private.road_taken (place_id, project_id) select t.place_id, t.project_id where h.place_id is null on conflict do nothing;
    return;
  end if;
  if t.status = 'sued' then
    draw := floor(random() * 100)::int;
    if draw < t.odds_moved then outcome := 'moved';
    elsif draw < t.odds_moved + t.odds_more then outcome := 'more'; extra := floor(t.value * private.city_num('roadBonusPercent') / 100)::bigint;
    end if;
  end if;
  if outcome = 'moved' then
    update private.road_takings set status = 'moved', decided_at = now() where id = t.id;
    perform private.road_book(j.country_code, j.city_id, t.total, 'returned', t.id::text);
    perform private.road_tell(t.owner_id, 'You won: the road is moved', 'You keep ' || address || '.', 'verdict:' || t.id, jsonb_build_object('tone', 'good'));
    return;
  end if;
  amount := t.total + extra;
  update private.road_takings set status = case when outcome = 'more' then 'more' else 'paid' end, paid = amount, decided_at = now() where id = t.id;
  perform private.road_book(j.country_code, j.city_id, -extra, 'purchase', t.id::text);
  insert into private.road_taken (place_id, project_id) values (t.place_id, t.project_id) on conflict do nothing;
  delete from public.city_holds where place_id = t.place_id;
  if h.source <> 'saved' then perform private.city_asset_gone(t.owner_id, h.asset_kind, h.item_id); end if;
  perform private.city_note(t.owner_id, amount, 'city_road_paid',
    case when outcome = 'more' then 'You won more money' when t.court_fee > 0 then 'You lost the case' else 'The city bought your place' end,
    'Paid for ' || address || '.', t.place_id, jsonb_build_object('release', t.place_id, 'tone', case when outcome = 'paid' and t.court_fee > 0 then 'bad' else 'good' end,
      'companyKey', h.company_key));
end $function$;

CREATE OR REPLACE FUNCTION private.city_bill_one(p_place text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare h public.city_holds; p public.city_places; due bigint; months int; n int := 0; lim int := private.city_num('missedPeriodsLimit')::int; value bigint; owed bigint;
begin
  select * into h from public.city_holds where place_id = p_place for update;
  if not found or h.source = 'saved' then return; end if;
  select * into p from public.city_places where id = h.place_id;
  while h.billed_until <= now() and n < 12 loop
    if h.tenure = 'lease' then
      due := h.monthly_rent;
    else
      months := case when p.kind = 'emptyPlot' and h.company_key is null and h.asset_kind is distinct from 'building' and h.empty_since is not null
        then floor(extract(epoch from (h.billed_until - h.empty_since)) / extract(epoch from private.city_period()))::int else 0 end;
      due := private.city_land_tax(p.base_price, private.city_held(h.owner_id, p.country_code, p.city_id, p.area), private.city_open_places(p.country_code, p.city_id, p.area), months)
        * private.city_tax_percent(p.country_code, p.city_id, p.area) / 100;
    end if;
    owed := h.arrears + due;
    if owed > 0 and private.city_can_pay(h.owner_id, owed) then
      perform private.city_note(h.owner_id, -owed, case when h.tenure = 'lease' then 'city_rent' else 'city_tax' end,
        case when h.tenure = 'lease' then 'Rent paid to the city' else 'Land tax paid' end,
        case when h.tenure = 'lease' then 'Rent for ' else 'Land tax for ' end || p.address || '.', h.place_id, jsonb_build_object('tone', 'n', 'companyKey', h.company_key));
      h.arrears := 0; h.missed := 0;
    elsif owed > 0 then
      h.arrears := owed; h.missed := h.missed + 1;
    end if;
    h.billed_until := h.billed_until + private.city_period();
    n := n + 1;
    update public.city_holds set arrears = h.arrears, missed = h.missed, billed_until = h.billed_until where place_id = h.place_id;
    exit when h.missed >= lim;
  end loop;
  if h.missed < lim then return; end if;
  if h.tenure = 'lease' then
    perform private.city_end_lease(h, 'Rent was not paid');
  elsif not private.venture_on(h.place_id) and not private.city_listed(h.owner_id, h.asset_kind, h.item_id) then
    if h.asset_kind in ('plot', 'building') and h.item_id is not null
       and exists (select 1 from public.player_holdings x where x.owner_id = h.owner_id and x.kind = h.asset_kind and x.item_id = h.item_id)
       and exists (select 1 from public.player_market_countries c where c.code = p.country_code) then
      begin
        perform private.sale_force_place(h.owner_id, h.asset_kind, h.item_id, p.country_code, h.arrears, null);
        perform private.city_note(h.owner_id, 0, 'city_auction', 'A place goes to auction', 'Land tax was not paid: ' || p.address || '.', h.place_id, jsonb_build_object('tone', 'bad'));
        return;
      exception when raise_exception or unique_violation or check_violation then null;
      end;
    end if;
    value := greatest(0, p.base_price * private.city_num('sellBackPercent')::bigint / 100 - h.arrears);
    delete from public.city_holds where place_id = h.place_id;
    perform private.city_asset_gone(h.owner_id, h.asset_kind, h.item_id);
    perform private.city_note(h.owner_id, value, 'city_return', 'The city took a place back', 'Land tax was not paid: ' || p.address || '.', h.place_id,
      jsonb_build_object('release', h.place_id, 'tone', 'bad'));
  end if;
end $function$;

CREATE OR REPLACE FUNCTION private.sale_forced_place_done(new player_market_listings)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_variable
declare sold boolean := new.status = 'sold'; k text := split_part(new.asset_keys[1], ':', 1); item bigint := split_part(new.asset_keys[1], ':', 2)::bigint;
        net numeric; h public.city_holds; p public.city_places; back bigint;
begin
  net := case when sold then new.unit_price - private.pm_fee(new.unit_price) else 0 end;
  if new.debt = 0 then
    perform private.pm_note(new.seller_id, 0, new.currency, 'repossession', 'repo:' || new.id,
      case when sold then 'Your property was sold at auction' else 'Nobody bid at the auction' end,
      jsonb_build_object('title', 'Auction ended', 'tone', 'bad', 'itemKind', k, 'itemID', item, 'outcome', case when sold then 'sold' else 'unsold' end, 'net', net));
  elsif sold then
    perform private.settle(new.seller_id, -least(new.debt, net), private.wallet_currency(new.seller_id), 'city_tax', 'repo:' || new.id, 'Land tax taken from the sale',
      jsonb_build_object('title', 'Land tax paid', 'tone', 'n', 'gameMoney', -least(new.debt, net)));
  else
    select * into h from public.city_holds where owner_id = new.seller_id and asset_kind = k and item_id = item for update;
    if found then
      select * into p from public.city_places where id = h.place_id;
      back := greatest(0, p.base_price * private.city_num('sellBackPercent')::bigint / 100 - h.arrears);
      delete from public.city_holds where place_id = h.place_id;
      perform private.city_asset_gone(h.owner_id, h.asset_kind, h.item_id);
      perform private.city_note(h.owner_id, back, 'city_return', 'The city took a place back', 'Nobody bid: ' || p.address || '.', h.place_id,
        jsonb_build_object('release', h.place_id, 'tone', 'bad'));
    end if;
  end if;
end $function$;
