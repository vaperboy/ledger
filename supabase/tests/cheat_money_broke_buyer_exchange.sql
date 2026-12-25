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
insert into mb values ('owner', pg_temp.mk('Odd Owen')), ('seller', pg_temp.mk('Sid Sale')), ('broke', pg_temp.mk('Bo Broke')), ('rich', pg_temp.mk('Ri Rich'));
do $$
declare m record;
begin
  for m in select * from mb loop
    perform private.money_post(private.money_wallet(m.id), 2000000000, 'start_cash', 'start');
  end loop;
end $$;

do $$
declare o uuid := pg_temp.id('owner'); s uuid := pg_temp.id('seller'); broke uuid := pg_temp.id('broke'); rich uuid := pg_temp.id('rich');
        lid uuid; l public.exchange_listings; nav numeric; bad uuid; good uuid; mine uuid; filled bigint;
begin
  perform pg_temp.as_user(o);
  lid := (public.list_on_exchange('own.1', 'Owen plc', 40000000, 'NOK') ->> 'id')::uuid;
  select * into l from public.exchange_listings where id = lid;
  nav := round(private.exchange_nav(l), 4);
  insert into public.exchange_holdings (listing_id, owner_id, shares, cost) values (lid, s, 100, 0);
  insert into public.exchange_orders (listing_id, trader_id, side, shares, remaining, price) values (lid, broke, 'buy', 50, 50, nav) returning id into bad;
  insert into public.exchange_orders (listing_id, trader_id, side, shares, remaining, price) values (lid, rich, 'buy', 50, 50, nav) returning id into good;
  update public.exchange_orders set created_at = now() - interval '1 hour' where id = bad;
  update public.money_accounts set balance = 0 where owner_id = broke;
  insert into public.exchange_orders (listing_id, trader_id, side, shares, remaining, price) values (lid, s, 'sell', 100, 100, nav) returning id into mine;
  filled := private.exchange_match(mine);
  if filled <> 50 then raise exception 'the funded buyer must still be served, filled %', filled; end if;
  if (select status::text from public.exchange_orders where id = bad) <> 'cancelled' then raise exception 'an order nobody can pay for must be cancelled'; end if;
  if (select status::text from public.exchange_orders where id = good) <> 'filled' then raise exception 'the funded order fills'; end if;

  insert into public.exchange_orders (listing_id, trader_id, side, shares, remaining, price) values (lid, broke, 'buy', 10, 10, nav) returning id into bad;
  if private.exchange_match(bad) <> 0 then raise exception 'a buyer without money gets no shares'; end if;
  if (select status::text from public.exchange_orders where id = bad) <> 'cancelled' then raise exception 'the incoming unpayable order is cancelled'; end if;
end $$;
