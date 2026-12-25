\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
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
  if msg <> code and msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text, cc text, lvl int) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, level, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, lvl, now());
  return u;
end $$;

create temp table ao_cast (k text primary key, id uuid);
insert into ao_cast values ('s', pg_temp.mk_player('Sella Nord', 'NO', 10)), ('b1', pg_temp.mk_player('Bram Wells', 'UK', 12)),
                           ('b2', pg_temp.mk_player('Bea Stone', 'US', 9)), ('alt', pg_temp.mk_player('Sella Two', 'NO', 9)),
                           ('new', pg_temp.mk_player('Newcomer', 'NO', 2));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from ao_cast where k = $1 $$;
create function pg_temp.rq() returns text language sql as $$ select gen_random_uuid()::text $$;

do $$
declare s uuid := pg_temp.id('s'); b uuid := pg_temp.id('b1'); pack text; bal numeric; worth numeric;
begin
  insert into public.friendships (requester_id, addressee_id, status) values (s, b, 'accepted');
  perform pg_temp.fund(s, 10000000);
  insert into public.store_cabinet (user_id, def_id, serial, origin, source, acquired_at) values (s, 'abacus', 6, 'found', 'box', now() - interval '2 hours');
  insert into public.store_transactions (original_transaction_id, user_id, product_id, transaction_id, gold, granted_at) values ('buy1', s, 'com.ledger.gold.small', 'buy1', 100, now() - interval '1 hour');
  perform private.cabinet_add(s, 'abacus', 7, 'found', 'box');
  perform private.cabinet_add(s, 'abacus', 8, 'acquired', 'gift');
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error(format('select public.send_friend_gift(%L, ''abacus'', 7)', b), 'item_held');
  perform pg_temp.expect_error('select public.list_auction(''abacus'', 7, 5, null, null, 1, pg_temp.rq())', 'item_held');
  perform public.send_friend_gift(b, 'abacus', 6);
  perform public.list_auction('abacus', 8, 5, null, null, 1, pg_temp.rq());

  select id into pack from private.store_money_packs where not free order by gold limit 1;
  insert into public.money_claims (id, user_id, kind, pack_id, gold, day) select pg_temp.rq(), s, 'pack', id, gold, 1 from private.store_money_packs where id = pack;
  select private.claim_value(c) into worth from public.money_claims c where c.user_id = s;
  bal := private.wallet_in(s, 'NOK');
  perform pg_temp.expect_error(format('select private.auction_cash_check(%L, gen_random_uuid(), %s, 0)', s, floor(bal - worth) + 1), 'auction_cash');
  perform private.auction_cash_check(s, gen_random_uuid(), floor(bal - worth)::bigint, 0);

  update public.store_transactions set granted_at = now() - interval '8 days' where original_transaction_id = 'buy1';
  update public.store_cabinet set acquired_at = now() - interval '7 days 23 hours' where user_id = s and def_id = 'abacus' and serial = 7;
  perform public.list_auction('abacus', 7, 5, null, null, 1, pg_temp.rq());
end $$;
