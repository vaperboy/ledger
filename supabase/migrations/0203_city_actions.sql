create function private.city_user_lock(uid uuid) returns void language sql security definer set search_path = '' as $$
  select pg_advisory_xact_lock(hashtextextended('city:' || uid::text, 0));
$$;

create function private.city_period() returns interval language sql stable security definer set search_path = '' as $$
  select make_interval(days => private.pm_num('lease.period_days')::int);
$$;

create function private.city_held(uid uuid, cc text, p_city text, p_area int) returns int language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.city_holds h join public.city_places p on p.id = h.place_id
   where h.owner_id = uid and p.country_code = cc and p.city_id = p_city and p.area = p_area;
$$;

create function private.city_open_places(cc text, p_city text, p_area int) returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select blocks * private.city_num('lotsPerBlock')::int from public.city_areas where country_code = cc and city_id = p_city and area = p_area), 0);
$$;

create function private.city_multiplier(held int, open_places int) returns bigint language sql stable security definer set search_path = '' as $$
  select round(exp(greatest(0::double precision, held::double precision / greatest(open_places, private.city_num('shareMinimumPlaces')::int, 1)::double precision
    - private.city_num('hoardFreeShare')::double precision) * private.city_num('hoardSteep')::double precision) * 1000)::bigint;
$$;

create function private.city_tax_ppm(held int, open_places int) returns bigint language sql stable security definer set search_path = '' as $$
  select private.city_num('landTaxBasePpm')::bigint + private.city_num('landTaxSharePpm')::bigint * held / greatest(open_places, private.city_num('shareMinimumPlaces')::int, 1);
$$;

create function private.city_land_tax(value bigint, held int, open_places int, empty_months int) returns bigint language sql stable security definer set search_path = '' as $$
  select div(value::numeric * private.city_tax_ppm(held, open_places)
    * least(private.city_num('emptyPlotCapPercent'), 100 + private.city_num('emptyPlotStepPercent') * greatest(0, empty_months)), 1200000000)::bigint;
$$;

create function private.city_listed(uid uuid, k text, item bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select k is not null and exists (select 1 from public.player_market_listings l where l.seller_id = uid and l.status = 'live' and l.asset_keys && array[k || ':' || item]);
$$;

create function private.city_note(uid uuid, amount bigint, kind text, title text, label text, place text, meta jsonb default '{}'::jsonb) returns void
language sql security definer set search_path = '' as $$
  select private.settle(uid, amount, private.wallet_currency(uid), kind, place, label, meta || jsonb_build_object('title', title, 'place', place, 'gameMoney', amount))
   where not private.is_computer(uid);
$$;

create function private.city_can_pay(uid uuid, amount bigint) returns boolean language sql stable security definer set search_path = '' as $$
  select private.wallet_can_pay(uid, amount, private.wallet_currency(uid));
$$;

create function private.city_replay(uid uuid, p_key uuid, p_action text, p_args jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare r public.city_requests;
begin
  if p_key is null then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  select * into r from public.city_requests where owner_id = uid and key = p_key;
  if not found then return null; end if;
  if r.action <> p_action or r.args <> p_args then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  return r.result || jsonb_build_object('duplicate', true);
end $$;

create function private.city_remember(uid uuid, p_key uuid, p_action text, p_args jsonb, p_result jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  insert into public.city_requests (owner_id, key, action, args, result) values (uid, p_key, p_action, p_args, p_result);
  return p_result || jsonb_build_object('duplicate', false);
end $$;

create function private.city_start(cc text) returns text language sql stable security definer set search_path = '' as $$
  select city_id from public.city_cities where country_code = cc order by population desc, city_id limit 1;
$$;

create function private.city_is_open(cc text, p_city text) returns boolean language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.city_opened where country_code = cc) then
    insert into public.city_opened (country_code, city_id) select cc, private.city_start(cc) where private.city_start(cc) is not null on conflict do nothing;
  end if;
  return exists (select 1 from public.city_opened where country_code = cc and city_id = p_city);
end $$;

create function private.city_require_open(cc text, p_city text) returns void language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.city_cities where country_code = cc and city_id = p_city) then raise exception 'invalid_city' using errcode = 'P0001'; end if;
  if not private.city_is_open(cc, p_city) then raise exception 'city_closed' using errcode = 'P0001'; end if;
end $$;

create function private.city_occupancy(cc text, p_city text) returns int language sql stable security definer set search_path = '' as $$
  select (100 * (select count(*) from public.city_holds h join public.city_places p on p.id = h.place_id
                  where p.country_code = cc and p.city_id = p_city and not exists (select 1 from private.city_fake f where f.place_id = h.place_id))
    / greatest(1, (select sum(coalesce(a.blocks, private.city_initial(c.population, k.area)) * private.city_num('lotsPerBlock')::int)
         from public.city_cities c cross join public.city_area_kinds k
         left join public.city_areas a on a.country_code = c.country_code and a.city_id = c.city_id and a.area = k.area
        where c.country_code = cc and c.city_id = p_city)))::int;
$$;

create function private.city_open_next(cc text) returns text language plpgsql security definer set search_path = '' as $$
declare next_city text;
begin
  perform pg_advisory_xact_lock(hashtextextended('city-open:' || cc, 0));
  if exists (select 1 from public.city_opened o where o.country_code = cc and private.city_occupancy(cc, o.city_id) < private.city_num('cityBusyPercent')) then return null; end if;
  if not exists (select 1 from public.city_opened where country_code = cc) then return null; end if;
  select c.city_id into next_city from public.city_cities c
   where c.country_code = cc and not exists (select 1 from public.city_opened o where o.country_code = cc and o.city_id = c.city_id)
   order by c.population desc, c.city_id limit 1;
  if next_city is not null then insert into public.city_opened (country_code, city_id) values (cc, next_city) on conflict do nothing; end if;
  return next_city;
end $$;

create function private.city_taken_more(cc text, p_city text, p_area int) returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.city_grow(cc, p_city, p_area);
  perform private.city_open_next(cc);
end $$;

create function private.city_tax_percent(cc text, p_city text, p_area int) returns int language sql stable security definer set search_path = '' as $$
  select coalesce((select tax_percent from public.city_area_settings where country_code = cc and city_id = p_city and area = p_area), 100);
$$;

create function private.city_fill_one(cc text, p_city text) returns int language plpgsql security definer set search_path = '' as $$
declare a int; open_places int; real_count int; fake_count int; target int; bots uuid[]; spot public.city_places; bot uuid; trade_row public.city_trades; company text; gone record; n int := 0;
begin
  select array_agg(user_id order by user_id) into bots from private.computer_players c where exists (select 1 from public.profiles p where p.id = c.user_id and p.deleted_at is null);
  if bots is null then return 0; end if;
  for a in select area from public.city_area_kinds order by area loop
    perform private.city_open(cc, p_city, a);
    open_places := private.city_open_places(cc, p_city, a);
    select count(*) filter (where f.place_id is null), count(f.place_id) into real_count, fake_count
      from public.city_holds h join public.city_places p on p.id = h.place_id left join private.city_fake f on f.place_id = h.place_id
     where p.country_code = cc and p.city_id = p_city and p.area = a;
    target := greatest(0, open_places * private.city_num('botFillPercent')::int / 100 - real_count);
    if fake_count > target then
      for gone in select h.place_id, h.owner_id, f.company_key from private.city_fake f join public.city_holds h on h.place_id = f.place_id join public.city_places p on p.id = h.place_id
                   where p.country_code = cc and p.city_id = p_city and p.area = a order by private.city_hash(h.place_id), h.place_id limit fake_count - target loop
        delete from public.city_holds where place_id = gone.place_id;
        delete from public.companies_public where owner_id = gone.owner_id and company_key = gone.company_key;
      end loop;
    elsif fake_count < target then
      for spot in select p.* from public.city_places p where p.country_code = cc and p.city_id = p_city and p.area = a and not p.starter
                     and exists (select 1 from public.city_trades t where t.use = any (p.uses))
                     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by private.city_hash(p.id), p.id limit target - fake_count loop
        bot := bots[1 + private.city_hash(spot.id) % cardinality(bots)];
        select t.* into trade_row from public.city_trades t where t.use = any (spot.uses) order by private.city_hash(spot.id || t.trade), t.trade limit 1;
        company := 'city.' || private.city_hash(spot.id);
        insert into public.companies_public (owner_id, company_key, name, trade, city, country)
          values (bot, company, left(split_part(private.display_name(bot), ' ', 1) || ' ' || trade_row.name, 40), trade_row.trade, p_city, cc)
          on conflict (owner_id, company_key) do nothing;
        perform private.city_take_lease(bot, spot, company);
        insert into private.city_fake (place_id, company_key) values (spot.id, company);
        n := n + 1;
      end loop;
    end if;
  end loop;
  return n;
end $$;

create function private.city_fill() returns int language plpgsql security definer set search_path = '' as $$
declare c record; n int := 0;
begin
  insert into public.city_opened (country_code, city_id) select distinct country_code, private.city_start(country_code) from public.city_cities x
    where not exists (select 1 from public.city_opened o where o.country_code = x.country_code) on conflict do nothing;
  for c in select country_code, city_id from public.city_opened order by 1, 2 loop
    n := n + private.city_fill_one(c.country_code, c.city_id);
    perform private.city_open_next(c.country_code);
  end loop;
  return n;
end $$;

create function private.city_lock_place(p_place text) returns public.city_places language plpgsql security definer set search_path = '' as $$
declare p public.city_places; parts text[];
begin
  parts := string_to_array(coalesce(p_place, ''), '.');
  if cardinality(parts) <> 6 or parts[4] !~ '^[0-5]$' then raise exception 'invalid_place' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.city_cities where country_code = parts[1] and city_id = parts[2]) then raise exception 'invalid_place' using errcode = 'P0001'; end if;
  perform private.city_require_open(parts[1], parts[2]);
  perform private.city_open(parts[1], parts[2], parts[4]::int);
  select * into p from public.city_places where id = p_place;
  if not found then raise exception 'invalid_place' using errcode = 'P0001'; end if;
  return p;
end $$;

create function private.city_hold_json(h public.city_holds) returns jsonb language sql stable security definer set search_path = '' as $$
  select jsonb_build_object('placeID', p.id, 'country', p.country_code, 'city', p.city_id, 'area', p.area, 'tenure', h.tenure, 'source', h.source,
    'companyKey', h.company_key, 'askPrice', h.ask_price, 'monthlyRent', h.monthly_rent, 'deposit', h.deposit, 'arrears', h.arrears,
    'kind', h.asset_kind, 'itemID', h.item_id, 'emptySince', extract(epoch from h.empty_since), 'billedUntil', extract(epoch from h.billed_until))
    from public.city_places p where p.id = h.place_id;
$$;

create function private.city_end_lease(h public.city_holds, why text) returns void language plpgsql security definer set search_path = '' as $$
declare refund bigint := greatest(0, h.deposit - h.arrears); p public.city_places;
begin
  select * into p from public.city_places where id = h.place_id;
  delete from public.city_holds where place_id = h.place_id;
  perform private.city_note(h.owner_id, case when h.source = 'saved' then 0 else refund end, 'city_return', 'A place went back to the city', why || ': ' || p.address || '.', h.place_id,
    jsonb_build_object('release', h.place_id, 'tone', 'bad'));
end $$;

create function private.city_expire(cc text default null, p_city text default null, uid uuid default null) returns int language plpgsql security definer set search_path = '' as $$
declare h public.city_holds; n int := 0;
begin
  update public.city_holds x set company_key = null, empty_since = now()
    from public.city_places p
   where p.id = x.place_id and x.company_key is not null and x.source <> 'saved' and (cc is null or (p.country_code = cc and p.city_id = p_city)) and (uid is null or x.owner_id = uid)
     and not exists (select 1 from public.companies_public c where c.owner_id = x.owner_id and c.company_key = x.company_key);
  for h in select x.* from public.city_holds x join public.city_places p on p.id = x.place_id
            where x.tenure = 'lease' and x.source <> 'saved' and x.company_key is null and x.empty_since < now() - make_interval(days => private.city_num('emptyLeaseDays')::int)
              and (cc is null or (p.country_code = cc and p.city_id = p_city)) and (uid is null or x.owner_id = uid)
            order by x.place_id limit 200 for update of x skip locked loop
    perform private.city_end_lease(h, 'Left empty too long');
    n := n + 1;
  end loop;
  return n;
end $$;

create function private.city_bill_one(p_place text) returns void language plpgsql security definer set search_path = '' as $$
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
  elsif not private.city_listed(h.owner_id, h.asset_kind, h.item_id) then
    value := greatest(0, p.base_price * private.city_num('sellBackPercent')::bigint / 100 - h.arrears);
    delete from public.city_holds where place_id = h.place_id;
    perform private.city_note(h.owner_id, value, 'city_return', 'The city took a place back', 'Land tax was not paid: ' || p.address || '.', h.place_id,
      jsonb_build_object('release', h.place_id, 'tone', 'bad'));
  end if;
end $$;

create function private.city_bill(uid uuid default null) returns int language plpgsql security definer set search_path = '' as $$
declare r record; n int := 0;
begin
  for r in select place_id from public.city_holds where source <> 'saved' and billed_until <= now() and (uid is null or owner_id = uid)
            order by billed_until, place_id limit case when uid is null then 2000 else 60 end loop
    perform private.city_bill_one(r.place_id);
    n := n + 1;
  end loop;
  return n;
end $$;

create function private.city_jobs() returns void language plpgsql security definer set search_path = '' as $$
begin
  perform private.city_expire();
  perform private.city_bill();
  perform private.city_fill();
end $$;

create function private.city_company_ok(uid uuid, p_company text, p public.city_places) returns void language plpgsql security definer set search_path = '' as $$
declare trade_id text; wanted text;
begin
  select c.trade into trade_id from public.companies_public c where c.owner_id = uid and c.company_key = p_company;
  if not found then raise exception 'unknown_company' using errcode = 'P0001'; end if;
  select t.use into wanted from public.city_trades t where t.trade = trade_id;
  if wanted is not null and not wanted = any (p.uses) then raise exception 'unsuitable_place' using errcode = 'P0001'; end if;
  if (select count(*) from public.city_holds where owner_id = uid and company_key = p_company and place_id <> p.id) >= private.city_num('placesPerCompany') then
    raise exception 'company_full' using errcode = 'P0001';
  end if;
end $$;

create function public.city_browse(p_country text, p_city text, p_area int default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); a int; areas jsonb := '[]'::jsonb; r public.city_areas; open_places int; held int; taken int;
begin
  perform private.city_require_open(p_country, p_city);
  if p_area is not null and p_area not between 0 and 5 then raise exception 'invalid_area' using errcode = 'P0001'; end if;
  perform private.city_expire(p_country, p_city);
  for a in select area from public.city_area_kinds where p_area is null or area = p_area order by area loop
    r := private.city_open(p_country, p_city, a, false);
    open_places := private.city_open_places(p_country, p_city, a);
    held := private.city_held(uid, p_country, p_city, a);
    select count(*)::int into taken from public.city_holds h join public.city_places p on p.id = h.place_id where p.country_code = p_country and p.city_id = p_city and p.area = a;
    areas := areas || jsonb_build_object('area', a, 'openBlocks', r.blocks, 'places', open_places, 'free', open_places - taken, 'mine', held,
      'priceMultiplier', private.city_multiplier(held + 1, open_places), 'landTaxPpm', private.city_tax_ppm(held, open_places),
      'taxPercent', private.city_tax_percent(p_country, p_city, a));
  end loop;
  return jsonb_build_object('country', p_country, 'city', p_city, 'layoutVersion', private.city_num('layoutVersion'), 'areas', areas,
    'holders', (select coalesce(jsonb_agg(jsonb_build_object('placeID', h.place_id, 'name', private.display_name(h.owner_id), 'mine', h.owner_id = uid, 'tenure', h.tenure,
        'companyKey', case when h.owner_id = uid then h.company_key end, 'askPrice', h.ask_price,
        'trade', (select c.trade from public.companies_public c where c.owner_id = h.owner_id and c.company_key = h.company_key),
        'company', (select c.name from public.companies_public c where c.owner_id = h.owner_id and c.company_key = h.company_key),
        'style', h.style_id) order by h.place_id), '[]'::jsonb)
      from public.city_holds h join public.city_places p on p.id = h.place_id
     where p.country_code = p_country and p.city_id = p_city and (p_area is null or p.area = p_area)
       and (h.owner_id = uid or not private.is_blocked_between(uid, h.owner_id))));
end $$;

create function private.city_take_lease(uid uuid, p public.city_places, p_company_key text) returns public.city_holds language plpgsql security definer set search_path = '' as $$
declare h public.city_holds; open_places int; held int; rent bigint; dep bigint;
begin
  if exists (select 1 from public.city_holds where place_id = p.id) then raise exception 'place_taken' using errcode = 'P0001'; end if;
  if p_company_key is not null then perform private.city_company_ok(uid, p_company_key, p); end if;
  open_places := private.city_open_places(p.country_code, p.city_id, p.area);
  held := private.city_held(uid, p.country_code, p.city_id, p.area);
  rent := p.base_rent * private.city_multiplier(held + 1, open_places) / 1000;
  dep := rent * private.city_num('depositMonths')::bigint;
  if not private.city_can_pay(uid, dep + rent) then raise exception 'insufficient_funds' using errcode = 'P0001'; end if;
  insert into public.city_holds (place_id, owner_id, tenure, source, company_key, monthly_rent, deposit, billed_until, empty_since)
    values (p.id, uid, 'lease', 'city', p_company_key, rent, dep, now() + private.city_period(), case when p_company_key is null then now() end)
    returning * into h;
  perform private.city_note(uid, -dep, 'city_deposit', 'Deposit paid to the city', 'Deposit for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n', 'companyKey', p_company_key));
  perform private.city_note(uid, -rent, 'city_rent', 'Rent paid to the city', 'Rent for ' || p.address || '.', p.id, jsonb_build_object('tone', 'n', 'companyKey', p_company_key));
  return h;
end $$;

create function public.city_lease(p_key uuid, p_place text, p_company_key text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; h public.city_holds; done jsonb; args jsonb := jsonb_build_object('place', p_place, 'company', p_company_key);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'lease', args);
  if done is not null then return done; end if;
  p := private.city_lock_place(p_place);
  h := private.city_take_lease(uid, p, p_company_key);
  perform private.city_taken_more(p.country_code, p.city_id, p.area);
  return private.city_remember(uid, p_key, 'lease', args, private.city_hold_json(h) || jsonb_build_object('charged', h.deposit + h.monthly_rent));
end $$;

create function public.city_buy(p_key uuid, p_place text, p_at_most bigint default null) returns jsonb language plpgsql security definer set search_path = '' as $$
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
    price := p.base_price * private.city_multiplier(held + 1, open_places) / 1000;
  else
    seller := h.owner_id;
    if seller = uid or h.tenure <> 'own' or h.ask_price is null or private.is_blocked_between(uid, seller) then raise exception 'place_taken' using errcode = 'P0001'; end if;
    if private.linked(uid, seller) then raise exception 'own_listing' using errcode = 'P0001'; end if;
    if not private.pm_in_band(h.ask_price, p.base_price) then raise exception 'outside_band' using errcode = 'P0001'; end if;
    if private.city_listed(seller, h.asset_kind, h.item_id) then raise exception 'place_listed' using errcode = 'P0001'; end if;
    price := h.ask_price;
    levy := p.base_price * private.city_multiplier(held + 1, open_places) / 1000 - p.base_price;
    fee := ceil(private.pm_fee(price))::bigint;
  end if;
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
    perform private.city_note(seller, price - fee, 'city_sale', 'Place sold', 'Sold ' || p.address || '.', p.id, jsonb_build_object('release', p.id, 'tone', 'good', 'fee', fee));
  end if;
  return private.city_remember(uid, p_key, 'buy', args, private.city_hold_json(h) || jsonb_build_object('charged', price + levy));
end $$;

create function public.city_ask(p_place text, p_price bigint default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places;
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  if p_price is not null then
    if h.tenure <> 'own' then raise exception 'not_owned' using errcode = 'P0001'; end if;
    if h.source = 'saved' then raise exception 'saved_place' using errcode = 'P0001'; end if;
    if h.arrears > 0 then raise exception 'arrears' using errcode = 'P0001'; end if;
    if not private.pm_in_band(p_price, p.base_price) then raise exception 'outside_band' using errcode = 'P0001'; end if;
    if private.city_listed(uid, h.asset_kind, h.item_id) then raise exception 'place_listed' using errcode = 'P0001'; end if;
  end if;
  update public.city_holds set ask_price = p_price where place_id = p_place returning * into h;
  return private.city_hold_json(h);
end $$;

create function public.city_give_up(p_key uuid, p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places; back bigint := 0; done jsonb; args jsonb := jsonb_build_object('place', p_place);
begin
  perform private.require_free(uid, 'trade');
  perform private.city_user_lock(uid);
  done := private.city_replay(uid, p_key, 'give_up', args);
  if done is not null then return done; end if;
  p := private.city_lock_place(p_place);
  select * into h from public.city_holds where place_id = p.id and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  if private.city_listed(uid, h.asset_kind, h.item_id) then raise exception 'place_listed' using errcode = 'P0001'; end if;
  if h.source <> 'saved' then
    back := case when h.tenure = 'lease' then greatest(0, h.deposit - h.arrears)
      else greatest(0, p.base_price * private.city_num('sellBackPercent')::bigint / 100 - h.arrears) end;
  end if;
  delete from public.city_holds where place_id = p.id;
  if back > 0 then
    perform private.city_note(uid, back, 'city_refund', case when h.tenure = 'lease' then 'Deposit returned' else 'Sold back to the city' end, p.address || '.', p.id, jsonb_build_object('tone', 'good'));
  end if;
  return private.city_remember(uid, p_key, 'give_up', args, jsonb_build_object('placeID', p.id, 'returned', back));
end $$;

create function public.city_use(p_place text, p_company_key text default null) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places;
begin
  perform private.city_user_lock(uid);
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  if p_company_key is not null then perform private.city_company_ok(uid, p_company_key, p); end if;
  update public.city_holds set company_key = p_company_key,
    empty_since = case when p_company_key is not null then null when company_key is null then coalesce(empty_since, now()) else now() end
    where place_id = p_place returning * into h;
  return private.city_hold_json(h);
end $$;

create function public.city_link(p_place text, p_kind text, p_item_id bigint) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds;
begin
  if p_kind is null or p_kind not in ('plot', 'building') or p_item_id is null or p_item_id not between 0 and 999999999999 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  perform private.city_user_lock(uid);
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  if private.city_listed(uid, h.asset_kind, h.item_id) and (h.asset_kind, h.item_id) is distinct from (p_kind, p_item_id) then raise exception 'place_listed' using errcode = 'P0001'; end if;
  if exists (select 1 from public.city_holds where owner_id = uid and asset_kind = p_kind and item_id = p_item_id and place_id <> p_place) then
    raise exception 'already_linked' using errcode = 'P0001';
  end if;
  update public.city_holds set asset_kind = p_kind, item_id = p_item_id where place_id = p_place returning * into h;
  return private.city_hold_json(h);
end $$;

create function public.city_register(p_items jsonb) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); done public.city_registrations; e jsonb; p public.city_places; wanted public.city_places; placements jsonb := '[]'::jsonb;
  skipped int := 0; used_m2 bigint := 0; n int := 0; a int; cc text; town text; top int; r public.city_areas; res jsonb;
begin
  perform private.city_user_lock(uid);
  select * into done from public.city_registrations where owner_id = uid;
  if found then return done.result || jsonb_build_object('duplicate', true); end if;
  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) > 200 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  if (select extract(epoch from created_at) from public.profiles where id = uid) > private.city_num('registerBefore')
     or extract(epoch from now()) > private.city_num('registerUntil') then
    raise exception 'city_register_closed' using errcode = 'P0001';
  end if;
  for e in select value from jsonb_array_elements(p_items) loop
    if jsonb_typeof(e) <> 'object' or coalesce(e ->> 'kind', '') not in ('plot', 'building') or coalesce(e ->> 'tenure', '') not in ('lease', 'own')
       or jsonb_typeof(e -> 'id') is distinct from 'number' or coalesce(e ->> 'id', '') !~ '^[0-9]{1,12}$'
       or coalesce(e ->> 'area', '') !~ '^[0-5]$' or coalesce(e ->> 'place', '') !~ '^[A-Za-z0-9_.-]{1,64}$'
       or not exists (select 1 from public.city_cities where country_code = e ->> 'country' and city_id = e ->> 'city') then
      raise exception 'invalid_request' using errcode = 'P0001';
    end if;
  end loop;
  for cc, town, a in select distinct x ->> 'country', x ->> 'city', (x ->> 'area')::int from jsonb_array_elements(p_items) x order by 1, 2, 3 loop
    perform private.city_is_open(cc, town);
    insert into public.city_opened (country_code, city_id) values (cc, town) on conflict do nothing;
    perform private.city_open(cc, town, a);
  end loop;
  for e in select value from jsonb_array_elements(p_items) with ordinality o (value, i) order by i loop
    cc := e ->> 'country'; town := e ->> 'city'; a := (e ->> 'area')::int;
    if n >= private.city_num('registerCap') or used_m2 >= private.city_num('registerCapM2')
       or exists (select 1 from public.city_holds where owner_id = uid and asset_kind = e ->> 'kind' and item_id = (e ->> 'id')::bigint) then
      skipped := skipped + 1;
      continue;
    end if;
    select * into wanted from public.city_places where id = e ->> 'place' and country_code = cc and city_id = town and area = a;
    select count(*)::int into top from public.city_cells where area = a;
    loop
      select q.* into p from public.city_places q
       where q.country_code = cc and q.city_id = town and q.area = a and not exists (select 1 from public.city_holds h where h.place_id = q.id)
         and (wanted.id is null or q.kind = wanted.kind)
       order by (q.id = wanted.id) desc nulls last, abs(q.base_rent - coalesce(wanted.base_rent, q.base_rent)),
         abs(coalesce(nullif(q.floor_m2, 0), q.land_m2) - coalesce(nullif(wanted.floor_m2, 0), wanted.land_m2, 0)), q.block, q.lot
       limit 1;
      exit when found;
      select * into r from public.city_areas where country_code = cc and city_id = town and area = a;
      exit when r.blocks >= top;
      perform private.city_make(cc, town, a, r.blocks, least(top, r.blocks + private.city_per_cycle(a)));
      update public.city_areas set blocks = least(top, r.blocks + private.city_per_cycle(a)) where country_code = cc and city_id = town and area = a;
    end loop;
    if p.id is null then
      skipped := skipped + 1;
      continue;
    end if;
    insert into public.city_holds (place_id, owner_id, tenure, source, company_key, asset_kind, item_id, empty_since)
      values (p.id, uid, e ->> 'tenure', 'saved', case when e ->> 'company' ~ '^own\.[0-9]{1,12}$' then e ->> 'company' end, e ->> 'kind', (e ->> 'id')::bigint, now());
    used_m2 := used_m2 + p.land_m2;
    n := n + 1;
    placements := placements || jsonb_build_object('kind', e ->> 'kind', 'id', (e ->> 'id')::bigint, 'place', p.id);
    perform private.city_grow(cc, town, a);
  end loop;
  res := jsonb_build_object('placements', placements, 'skipped', skipped);
  insert into public.city_registrations (owner_id, result) values (uid, res);
  return res || jsonb_build_object('duplicate', false);
end $$;

create function public.city_mine() returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  perform private.city_user_lock(uid);
  perform private.city_expire(null, null, uid);
  perform private.city_bill(uid);
  return jsonb_build_object(
    'registered', exists (select 1 from public.city_registrations where owner_id = uid),
    'holds', (select coalesce(jsonb_agg(private.city_hold_json(h) order by h.since, h.place_id), '[]'::jsonb) from public.city_holds h where h.owner_id = uid));
end $$;

create function public.city_list(p_country text) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_player();
  if not exists (select 1 from public.city_cities where country_code = p_country) then raise exception 'invalid_country' using errcode = 'P0001'; end if;
  perform private.city_is_open(p_country, private.city_start(p_country));
  return jsonb_build_object('country', p_country, 'cities', (select jsonb_agg(jsonb_build_object('city', c.city_id, 'open', o.city_id is not null,
      'occupancy', case when o.city_id is not null then private.city_occupancy(p_country, c.city_id) end) order by c.population desc, c.city_id)
    from public.city_cities c left join public.city_opened o on o.country_code = c.country_code and o.city_id = c.city_id where c.country_code = p_country));
end $$;

create function public.city_place(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); p public.city_places; h public.city_holds; c public.city_cities; a public.city_area_kinds; land bigint; firm public.companies_public; shown boolean;
begin
  if not exists (select 1 from public.city_places where id = p_place) then perform private.city_lock_place(p_place); end if;
  select * into p from public.city_places where id = p_place;
  perform private.city_require_open(p.country_code, p.city_id);
  select * into c from public.city_cities where country_code = p.country_code and city_id = p.city_id;
  select * into a from public.city_area_kinds where area = p.area;
  land := case when p.floor_m2 = 0 then p.base_price
    else least(p.base_price, p.land_m2 * (select price from public.city_rates where use = 'land') * a.price_percent * greatest(c.rent_mille, 300) / 100000) end;
  select * into h from public.city_holds where place_id = p.id;
  shown := h.place_id is not null and (h.owner_id = uid or not private.is_blocked_between(uid, h.owner_id));
  if shown then select * into firm from public.companies_public where owner_id = h.owner_id and company_key = h.company_key; end if;
  return jsonb_build_object('placeID', p.id, 'address', p.address, 'landM2', p.land_m2, 'floorM2', p.floor_m2, 'floors', p.floors, 'kind', p.kind,
    'customerCapacity', p.floor_m2 / private.city_num('customerM2')::int, 'landValue', land, 'buildingValue', p.base_price - land, 'style', coalesce(h.style_id, p.style),
    'taken', h.place_id is not null, 'owner', case when shown then private.display_name(h.owner_id) end, 'company', firm.name, 'trade', firm.trade, 'askPrice', h.ask_price);
end $$;

create function public.city_records(p_country text, p_city text) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare uid uuid := private.require_player();
begin
  if not exists (select 1 from public.city_cities where country_code = p_country and city_id = p_city) then raise exception 'invalid_city' using errcode = 'P0001'; end if;
  return jsonb_build_object(
    'longestRunning', (select coalesce(jsonb_agg(x.row order by x.trade), '[]'::jsonb) from (
      select distinct on (c.trade) c.trade, jsonb_build_object('trade', c.trade, 'company', c.name, 'owner', private.display_name(h.owner_id), 'placeID', p.id, 'since', extract(epoch from h.company_since)) as row
        from public.city_holds h join public.city_places p on p.id = h.place_id join public.companies_public c on c.owner_id = h.owner_id and c.company_key = h.company_key
       where p.country_code = p_country and p.city_id = p_city and h.company_since is not null and not private.is_blocked_between(uid, h.owner_id)
       order by c.trade, h.company_since, p.id) x),
    'fastestGrowth', (select jsonb_build_object('company', c.name, 'trade', c.trade, 'owner', private.display_name(g.owner_id), 'added', g.added)
        from public.city_growth g join public.companies_public c on c.owner_id = g.owner_id and c.company_key = g.company_key
       where g.country_code = p_country and g.city_id = p_city and g.month = date_trunc('month', now())::date and not private.is_blocked_between(uid, g.owner_id)
       order by g.added desc, c.name limit 1),
    'oldestBuilding', (select jsonb_build_object('placeID', p.id, 'address', p.address, 'since', extract(epoch from p.first_taken_at))
        from public.city_places p where p.country_code = p_country and p.city_id = p_city and p.floor_m2 > 0 and p.first_taken_at is not null order by p.first_taken_at, p.id limit 1),
    'busiestStreet', (select jsonb_build_object('street', s.street, 'passing', s.passing, 'businesses', s.businesses) from (
        select btrim(regexp_replace(p.address, '[0-9]+(-chome)?,?', '')) as street, sum(p.footfall) as passing, count(*) as businesses
          from public.city_holds h join public.city_places p on p.id = h.place_id
         where p.country_code = p_country and p.city_id = p_city and h.company_key is not null group by 1) s order by s.passing desc, s.street limit 1));
end $$;

create function public.city_style(p_place text, p_style text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := private.require_player(); h public.city_holds; p public.city_places;
begin
  perform private.city_user_lock(uid);
  select * into h from public.city_holds where place_id = p_place and owner_id = uid for update;
  if not found then raise exception 'not_held' using errcode = 'P0001'; end if;
  select * into p from public.city_places where id = p_place;
  if p_style is not null and not exists (select 1 from public.city_styles where country_code = p.country_code and style_id = p_style) then raise exception 'invalid_style' using errcode = 'P0001'; end if;
  update public.city_holds set style_id = p_style where place_id = p_place;
  return jsonb_build_object('placeID', p_place, 'style', coalesce(p_style, p.style));
end $$;

create function private.city_hold_history() returns trigger language plpgsql security definer set search_path = '' as $$
declare p public.city_places;
begin
  if tg_op = 'INSERT' then
    update public.city_places set first_taken_at = now() where id = new.place_id and first_taken_at is null;
  end if;
  if new.company_key is null then
    new.company_since := null;
  elsif tg_op = 'INSERT' or new.company_key is distinct from old.company_key or new.owner_id is distinct from old.owner_id then
    new.company_since := now();
    select * into p from public.city_places where id = new.place_id;
    insert into public.city_growth (country_code, city_id, month, owner_id, company_key, added) values (p.country_code, p.city_id, date_trunc('month', now())::date, new.owner_id, new.company_key, 1)
      on conflict (country_code, city_id, month, owner_id, company_key) do update set added = public.city_growth.added + 1;
  end if;
  return new;
end $$;
create trigger city_holds_history before insert or update of company_key, owner_id on public.city_holds for each row execute function private.city_hold_history();

create function public.city_units(p_place text) returns jsonb language plpgsql security definer set search_path = '' as $$
declare p public.city_places; each_floor bigint;
begin
  perform private.require_player();
  select * into p from public.city_places where id = p_place;
  if not found then raise exception 'invalid_place' using errcode = 'P0001'; end if;
  if p.floor_m2 = 0 or p.floors = 0 then return '[]'::jsonb; end if;
  each_floor := p.floor_m2 / p.floors;
  return (select jsonb_agg(jsonb_build_object('id', p.id || '.f' || f || '.0', 'placeID', p.id, 'floor', f,
      'floorM2', case when f = 0 then p.floor_m2 - each_floor * (p.floors - 1) else each_floor end, 'uses', p.uses) order by f)
    from generate_series(0, p.floors - 1) f);
end $$;

create function public.city_admin_tax(p_country text, p_city text, p_area int, p_percent int) returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  perform private.require_admin();
  if not exists (select 1 from public.city_cities where country_code = p_country and city_id = p_city) then raise exception 'invalid_city' using errcode = 'P0001'; end if;
  if p_area is null or p_area not between 0 and 5 then raise exception 'invalid_area' using errcode = 'P0001'; end if;
  if p_percent is null or p_percent not between 0 and 500 then raise exception 'invalid_request' using errcode = 'P0001'; end if;
  insert into public.city_area_settings (country_code, city_id, area, tax_percent) values (p_country, p_city, p_area, p_percent)
    on conflict (country_code, city_id, area) do update set tax_percent = excluded.tax_percent;
  return jsonb_build_object('country', p_country, 'city', p_city, 'area', p_area, 'taxPercent', p_percent);
end $$;

create function private.city_move(from_uid uuid, to_uid uuid, k text, old_id bigint, new_id bigint) returns void language plpgsql security definer set search_path = '' as $$
begin
  if k not in ('plot', 'building') then return; end if;
  if to_uid is null then
    delete from public.city_holds where owner_id = from_uid and asset_kind = k and item_id = old_id;
  else
    update public.city_holds set owner_id = to_uid, item_id = new_id, company_key = null, ask_price = null, arrears = 0, missed = 0, empty_since = now(),
      billed_until = case when source = 'saved' then billed_until else now() + private.city_period() end
     where owner_id = from_uid and asset_kind = k and item_id = old_id;
  end if;
end $$;

do $$
declare def text := pg_get_functiondef('private.holding_move_asset(uuid, uuid, text, bigint, uuid)'::regprocedure);
        gone text := 'perform private.land_move(from_uid, null, k, old_id, null);';
        kept text := 'perform private.land_move(from_uid, to_uid, k, old_id, id);';
begin
  if position(gone in def) = 0 or position(kept in def) = 0 then raise exception 'holding_move_asset has changed'; end if;
  execute replace(replace(def, gone, 'perform private.city_move(from_uid, null, k, old_id, null);'), kept, 'perform private.city_move(from_uid, to_uid, k, old_id, id);');
end $$;

insert into private.gate_rules (rpc, per_minute, per_day, needs_apple, needs_attest) values
  ('city_browse', 60, 5000, false, false), ('city_mine', 30, 2000, false, false), ('city_lease', 20, 300, true, true), ('city_buy', 10, 100, true, true),
  ('city_ask', 30, 600, true, true), ('city_give_up', 20, 300, true, true), ('city_use', 60, 2000, false, false), ('city_link', 60, 2000, false, false),
  ('city_register', 5, 20, false, false), ('city_place', 120, 20000, false, false), ('city_records', 30, 2000, false, false), ('city_style', 30, 600, false, false), ('city_list', 60, 2000, false, false), ('city_units', 60, 5000, false, false), ('city_admin_tax', 30, 300, true, true)
on conflict (rpc) do nothing;

do $$
declare ops text := pg_get_functiondef('private.money_ops()'::regprocedure); marker text := $a$'wallet_deposit', $a$;
        def text := pg_get_functiondef('private.dispatch(text, jsonb, text)'::regprocedure);
        dmarker text := $a$    else raise exception 'unknown_action' using errcode = 'P0001';
$a$;
        dadded text := $a$    when 'city_lease' then r := public.city_lease(md5(p_request)::uuid, a ->> 'place', a ->> 'company');
    when 'city_buy' then r := public.city_buy(md5(p_request)::uuid, a ->> 'place', (a ->> 'atMost')::bigint);
    when 'city_give_up' then r := public.city_give_up(md5(p_request)::uuid, a ->> 'place');
$a$;
begin
  if position(marker in ops) = 0 then raise exception 'money_ops has changed'; end if;
  if position(dmarker in def) = 0 then raise exception 'dispatch has changed'; end if;
  execute replace(ops, marker, $a$'city_lease', 'city_buy', 'city_give_up', 'wallet_deposit', $a$);
  execute replace(def, dmarker, dadded || dmarker);
end $$;

do $$
declare def text := pg_get_functiondef('public.export_my_data()'::regprocedure); marker text := $a$'pushPlanned', $a$;
begin
  if position(marker in def) = 0 then raise exception 'export_my_data has changed'; end if;
  execute replace(def, marker, $a$'city', private.acct_rows('select * from public.city_holds where owner_id = $1', uid), $a$ || marker);
end $$;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('ledger-city', '23 * * * *', 'select private.city_jobs()');
  end if;
end $$;

revoke all on function private.city_user_lock(uuid), private.city_period(), private.city_held(uuid, text, text, int), private.city_open_places(text, text, int),
  private.city_multiplier(int, int), private.city_tax_ppm(int, int), private.city_land_tax(bigint, int, int, int), private.city_listed(uuid, text, bigint),
  private.city_note(uuid, bigint, text, text, text, text, jsonb), private.city_can_pay(uuid, bigint), private.city_replay(uuid, uuid, text, jsonb),
  private.city_remember(uuid, uuid, text, jsonb, jsonb), private.city_lock_place(text), private.city_hold_json(public.city_holds),
  private.city_end_lease(public.city_holds, text), private.city_expire(text, text, uuid), private.city_bill_one(text), private.city_bill(uuid), private.city_jobs(),
  private.city_company_ok(uuid, text, public.city_places), private.city_start(text), private.city_is_open(text, text), private.city_require_open(text, text),
  private.city_occupancy(text, text), private.city_open_next(text), private.city_taken_more(text, text, int), private.city_tax_percent(text, text, int),
  private.city_fill_one(text, text), private.city_fill(), private.city_take_lease(uuid, public.city_places, text), private.city_hold_history(), private.city_move(uuid, uuid, text, bigint, bigint) from public, anon, authenticated;
revoke execute on function public.city_browse(text, text, int), public.city_lease(uuid, text, text), public.city_buy(uuid, text, bigint), public.city_ask(text, bigint),
  public.city_give_up(uuid, text), public.city_use(text, text), public.city_link(text, text, bigint), public.city_register(jsonb), public.city_mine(), public.city_list(text), public.city_units(text), public.city_admin_tax(text, text, int, int), public.city_place(text), public.city_records(text, text), public.city_style(text, text) from public, anon, authenticated;
grant execute on function public.city_browse(text, text, int), public.city_lease(uuid, text, text), public.city_buy(uuid, text, bigint), public.city_ask(text, bigint),
  public.city_give_up(uuid, text), public.city_use(text, text), public.city_link(text, text, bigint), public.city_register(jsonb), public.city_mine(), public.city_list(text), public.city_units(text), public.city_admin_tax(text, text, int, int), public.city_place(text), public.city_records(text, text), public.city_style(text, text) to authenticated;
