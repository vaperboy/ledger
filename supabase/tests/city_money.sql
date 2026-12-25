\ir fixtures/market.sql
update public.city_rules set value = 0 where key = 'sealedBids';
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at) values (u, nm, true, cc, now() - interval '40 days', now());
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.free(p_skip int) returns text language sql as $$
  select p.id from public.city_places p where p.country_code = 'NO' and p.city_id = 'oslo' and p.area = 4 and p.role not in ('home', 'public') and not p.starter
     and not exists (select 1 from public.city_holds h where h.place_id = p.id) order by p.block, p.lot offset p_skip limit 1;
$$;

do $$
declare
  one record; u uuid; place text; price bigint; cost bigint; n int := 0; h public.city_holds; due bigint;
begin
  update public.player_market_rules set value = 0 where key = 'holdings.enforce';
  perform pg_temp.as_user(pg_temp.mk('Opener', 'NO'));
  perform public.city_browse('NO', 'oslo');
  for one in select * from (values ('UK', 'GBP'), ('JP', 'JPY'), ('NO', 'NOK')) as t(cc, cur) loop
    u := pg_temp.mk('Buyer ' || one.cc, one.cc);
    perform pg_temp.as_user(u);
    perform pg_temp.set_wallet(u, 0);
    if private.wallet_currency(u) <> one.cur then raise exception 'currency % %', one.cc, private.wallet_currency(u); end if;

    place := pg_temp.free(n);
    select p.base_price into price from public.city_places p where p.id = place;
    perform pg_temp.set_wallet(u, price - 1);
    perform pg_temp.fails(format('select public.city_buy(%L, %L)', gen_random_uuid(), place), 'insufficient_funds');
    perform pg_temp.set_wallet(u, price);
    perform public.city_buy(gen_random_uuid(), place);
    if private.money_balance(u) <> 0 then raise exception 'buy left % %', one.cc, private.money_balance(u); end if;

    place := pg_temp.free(n);
    select (p.base_rent * (1 + private.city_num('depositMonths')::bigint))::bigint into cost from public.city_places p where p.id = place;
    perform pg_temp.set_wallet(u, 0);
    begin
      perform public.city_lease(gen_random_uuid(), place);
      raise exception 'leased with nothing';
    exception when others then
      if sqlerrm <> 'insufficient_funds' then raise; end if;
    end;
    perform pg_temp.set_wallet(u, 1000000000000);
    perform public.city_lease(gen_random_uuid(), place);
    cost := 1000000000000 - private.money_balance(u);
    perform public.city_give_up(gen_random_uuid(), place);
    place := pg_temp.free(n);
    perform pg_temp.set_wallet(u, cost - 1);
    perform pg_temp.fails(format('select public.city_lease(%L, %L)', gen_random_uuid(), place), 'insufficient_funds');
    perform pg_temp.set_wallet(u, cost);
    perform public.city_lease(gen_random_uuid(), place);
    if private.money_balance(u) <> 0 then raise exception 'lease left % %', one.cc, private.money_balance(u); end if;

    select * into h from public.city_holds where owner_id = u and tenure = 'own' limit 1;
    update public.city_holds set billed_until = now() - interval '1 second' where place_id = h.place_id;
    update public.city_holds set billed_until = now() + interval '1 year' where owner_id = u and place_id <> h.place_id;
    perform pg_temp.set_wallet(u, 1000000000000);
    perform private.city_bill_one(h.place_id);
    due := 1000000000000 - private.money_balance(u);
    if due <= 0 then raise exception 'no tax %', one.cc; end if;
    update public.city_holds set billed_until = now() - interval '1 second' where place_id = h.place_id;
    perform pg_temp.set_wallet(u, due - 1);
    perform private.city_bill_one(h.place_id);
    if private.money_balance(u) <> due - 1 or (select arrears from public.city_holds where place_id = h.place_id) <> due then raise exception 'short tax % %', one.cc, due; end if;
    update public.city_holds set billed_until = now() - interval '1 second', arrears = 0, missed = 0 where place_id = h.place_id;
    perform pg_temp.set_wallet(u, due);
    perform private.city_bill_one(h.place_id);
    if private.money_balance(u) <> 0 or (select arrears from public.city_holds where place_id = h.place_id) <> 0 then raise exception 'exact tax % %', one.cc, private.money_balance(u); end if;
    n := n + 1;
  end loop;
end $$;
