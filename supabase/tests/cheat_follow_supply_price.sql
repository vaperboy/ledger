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

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', 'NO', now());
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (u, 'own.1', nm || ' Co', 'Bakery', 'Oslo', 'NO');
  return u;
end $$;

create temp table so_cast (k text primary key, id uuid);
insert into so_cast values ('buyer', pg_temp.mk_player('Nora Buyer')), ('seller', pg_temp.mk_player('Real Baker')), ('other', pg_temp.mk_player('Third Player')), ('supplier', pg_temp.mk_player('Line Supplier'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from so_cast where k = $1 $$;
\ir fixtures/market.sql
\ir fixtures/fund.sql
select pg_temp.fund_all();
insert into public.supply_listings (owner_id, company_key, company_name, trade_id, city, region, line_id, capacity_per_week, lead_days, min_order, terms_days, unit_value, currency, clean_weeks)
  select pg_temp.id('supplier'), 'own.1', 'Line Supplier Co', t.trade_id, 'Oslo', '', t.line_id, 1000000, 2, 1, 14, private.supply_market_price('NOK'), 'NOK', 12
    from (select distinct on (line_id) line_id, trade_id from public.supply_trade_lines order by line_id, trade_id) t;
create function pg_temp.send(buyer text, lid uuid, units int, price numeric, weeks int default 8) returns uuid language plpgsql as $$
declare l public.supply_listings;
begin
  select * into l from public.supply_listings where id = lid;
  perform pg_temp.as_user(pg_temp.id(buyer));
  return public.send_desk_request('supply', l.owner_id, l.company_key, 'own.1', l.line_id, units, price, 0, 0, weeks, 0, 0.8, 0, '');
end $$;

create function pg_temp.contract_price(buyer text, lid uuid) returns numeric language sql as $$
  select unit_price from public.supply_contracts where buyer_id = pg_temp.id(buyer) and listing_id = lid and ended_at is null;
$$;

do $$
declare l public.supply_listings; price numeric; agreed numeric; rid uuid; wk date := date_trunc('week', now())::date;
begin
  select * into l from public.supply_listings where line_id = 'bread' and currency = 'NOK' and not stopped limit 1;
  price := private.supply_unit_price(l);
  agreed := round(price * 0.9, 2);
  rid := pg_temp.send('buyer', l.id, 10, round(price * 0.8, 2));
  perform pg_temp.as_user(l.owner_id);
  perform public.answer_desk_request(rid, 'counter', agreed);
  perform pg_temp.as_user(pg_temp.id('buyer'));
  perform public.accept_desk_counter(rid, true);
  if pg_temp.contract_price('buyer', l.id) <> agreed then raise exception 'the counter-offer signed at % not %', pg_temp.contract_price('buyer', l.id), agreed; end if;
  update public.supply_listings set unit_value = round(price * 1.3, 2) where id = l.id;
  if pg_temp.contract_price('buyer', l.id) <> agreed then raise exception 'an agreed price moved with the list price'; end if;
  update public.supply_contracts set signed_at = wk::timestamp at time zone 'UTC' - interval '2 days' where buyer_id = pg_temp.id('buyer');
  perform private.run_supply_week(wk);
  if (select o.unit_price from public.supply_orders o join public.supply_contracts c on c.id = o.contract_id where c.buyer_id = pg_temp.id('buyer')) <> agreed then
    raise exception 'the delivery was billed at another price';
  end if;

  update public.supply_listings set unit_value = price where id = l.id;
  rid := pg_temp.send('other', l.id, 10, round(price * 0.85, 2));
  perform pg_temp.as_user(l.owner_id);
  perform public.answer_desk_request(rid, 'accept', null);
  if pg_temp.contract_price('other', l.id) <> round(price * 0.85, 2) then raise exception 'an accepted offer was signed at another price'; end if;

  rid := pg_temp.send('seller', l.id, 10, price);
  perform pg_temp.as_user(l.owner_id);
  perform public.answer_desk_request(rid, 'accept', null);
  update public.supply_listings set unit_value = round(price * 1.1, 2) where id = l.id;
  if pg_temp.contract_price('seller', l.id) <> round(price * 1.1, 2) then raise exception 'a list price contract no longer follows the list'; end if;
end $$;
