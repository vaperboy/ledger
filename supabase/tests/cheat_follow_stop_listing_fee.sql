create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', 'NO', now(), 40);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'own.1', nm || ' Co', 'Bakery', 'Oslo', 'NO');
  return u;
end $$;
\ir fixtures/market.sql

create function pg_temp.listing(seller uuid) returns uuid language sql as $$
  insert into public.supply_listings (owner_id, company_key, company_name, trade_id, city, region, line_id, capacity_per_week, lead_days, min_order, terms_days, unit_value, currency)
    values (seller, 'own.1', 'Supplier Co', 'bakery', 'Oslo', '', 'bread', 1000, 2, 1, 14, 10, 'NOK') returning id;
$$;
create function pg_temp.deal(lid uuid, seller uuid, buyer uuid) returns uuid language sql as $$
  insert into public.supply_contracts (buyer_id, buyer_company_key, line_id, listing_id, supplier_id, supplier_name, units_per_week, unit_price)
    values (buyer, 'own.1', 'bread', lid, seller, 'Supplier', 100, 10) returning id;
$$;
create function pg_temp.paid(seller uuid, buyer uuid, seller0 numeric, buyer0 numeric, fee numeric, how text) returns void language plpgsql as $$
begin
  if private.money_balance(seller) <> seller0 - fee or private.money_balance(buyer) <> buyer0 + fee then
    raise exception '%: the supplier paid % and the buyer got %, not %', how, seller0 - private.money_balance(seller), private.money_balance(buyer) - buyer0, fee;
  end if;
end $$;

do $$
declare s uuid; b uuid; b2 uuid; lid uuid; how text; s0 numeric; b0 numeric; c0 numeric; poor uuid; rid uuid;
begin
  foreach how in array array['stop', 'sync', 'closed'] loop
    s := pg_temp.mk('Supplier ' || how); b := pg_temp.mk('Buyer ' || how); b2 := pg_temp.mk('Second ' || how);
    perform pg_temp.fund(s, 100000::numeric);
    perform pg_temp.fund(b, 100000::numeric);
    lid := pg_temp.listing(s);
    perform pg_temp.deal(lid, s, b);
    perform pg_temp.deal(lid, s, b2);
    s0 := private.money_balance(s); b0 := private.money_balance(b); c0 := private.money_balance(b2);
    perform pg_temp.as_user(s);
    if how = 'stop' then perform public.stop_supply_listing(lid);
    elsif how = 'sync' then perform public.sync_supply_offers('[]'::jsonb);
    else perform public.supplier_company_closed('own.1'); end if;
    if exists (select 1 from public.supply_contracts where listing_id = lid and ended_at is null) then raise exception '%: a deal is still running', how; end if;
    if private.money_balance(s) <> s0 - 4000 or private.money_balance(b) <> b0 + 2000 or private.money_balance(b2) <> c0 + 2000 then
      raise exception '%: the supplier paid %, the buyers got % and %', how, s0 - private.money_balance(s), private.money_balance(b) - b0, private.money_balance(b2) - c0;
    end if;
  end loop;

  s := pg_temp.mk('Poor Supplier'); b := pg_temp.mk('Waiting Buyer');
  perform pg_temp.fund(s, 500::numeric);
  lid := pg_temp.listing(s);
  perform pg_temp.deal(lid, s, b);
  s0 := private.money_balance(s); b0 := private.money_balance(b);
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error(format('select public.stop_supply_listing(%L)', lid), 'insufficient_funds');
  perform pg_temp.expect_error('select public.sync_supply_offers(''[]''::jsonb)', 'insufficient_funds');
  perform public.supplier_company_closed('own.1');
  perform pg_temp.paid(s, b, s0, b0, s0, 'a closed company with too little');

  s := pg_temp.mk('Desk Supplier'); b := pg_temp.mk('Desk Buyer');
  perform pg_temp.fund(s, 100000::numeric);
  lid := pg_temp.listing(s);
  update public.supply_listings set unit_value = private.supply_market_price('NOK'), clean_weeks = 12 where id = lid;
  perform pg_temp.as_user(b);
  rid := public.send_supply_offer(s, 'own.1', 'own.1', 'bread', 10, 'normal');
  perform pg_temp.as_user(s);
  perform public.answer_desk_request(rid, 'accept');
  s0 := private.money_balance(s); b0 := private.money_balance(b);
  perform public.end_desk_supply(rid);
  perform public.end_desk_supply(rid);
  perform pg_temp.paid(s, b, s0, b0, round(20 * private.supply_market_price('NOK'), 2), 'ending from the desk');
end $$;
