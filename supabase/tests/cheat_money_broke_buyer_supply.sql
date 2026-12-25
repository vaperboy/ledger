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
create function pg_temp.mk(nm text, anon boolean default false) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', anon);
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', 'NO', now(), 40);
  return u;
end $$;
create temp table mb (k text primary key, id uuid);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from mb where k = $1 $$;
insert into mb values ('supplier', pg_temp.mk('Sue Supply')), ('broke', pg_temp.mk('Bo Broke')), ('rich', pg_temp.mk('Ri Rich'));
do $$
declare m record;
begin
  for m in select * from mb loop
    perform private.money_post(private.money_wallet(m.id), 1000000, 'start_cash', 'start');
  end loop;
end $$;

do $$
declare c uuid := pg_temp.id('supplier'); broke uuid := pg_temp.id('broke'); rich uuid := pg_temp.id('rich'); ln text; lid uuid; wk date := date_trunc('week', now())::date - 7;
begin
  ln := (select line_id from public.supply_trade_lines where trade_id = 'bakery' order by line_id limit 1);
  insert into public.supply_listings (owner_id, company_key, company_name, trade_id, city, region, line_id, capacity_per_week, lead_days, min_order, terms_days, unit_value, currency)
    values (c, 'own.8', 'Sue Bakes', 'bakery', 'Oslo', 'NO', ln, 1000, 3, 1, 14, 10, 'NOK') returning id into lid;
  insert into public.supply_contracts (buyer_id, buyer_company_key, line_id, listing_id, supplier_id, supplier_name, units_per_week, unit_price, need, signed_at)
    values (broke, 'own.1', ln, lid, c, 'Sue', 100, 10, 100, wk::timestamp at time zone 'UTC'),
           (rich, 'own.1', ln, lid, c, 'Sue', 100, 10, 100, wk::timestamp at time zone 'UTC');
  update public.money_accounts set balance = 35 where owner_id = broke;
  update public.profiles set last_seen_at = now();
  perform private.run_supply_week(wk);
  if private.money_balance(rich) <> 999000 then raise exception 'the funded buyer is served: %', private.money_balance(rich); end if;
  if private.money_balance(broke) <> 5 then raise exception 'a short buyer pays only for what is delivered: %', private.money_balance(broke); end if;
  if private.money_balance(c) <> 1001030 then raise exception 'the supplier is paid for what was delivered: %', private.money_balance(c); end if;
  if (select o.units_delivered from public.supply_orders o join public.supply_contracts k on k.id = o.contract_id where k.buyer_id = broke) <> 3 then
    raise exception 'only paid goods are delivered';
  end if;
  if (select clean_weeks from public.supply_listings where id = lid) <> 1 then raise exception 'a buyer without money is not the supplier''s failure'; end if;
end $$;
