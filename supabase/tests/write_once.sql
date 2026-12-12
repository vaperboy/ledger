create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk_player(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, level) values (u, nm, true, now() - interval '40 days', 25);
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids select 'a', pg_temp.mk_player('Ada Ames');
insert into cast_ids select 'b', pg_temp.mk_player('Ben Beta');
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); r jsonb; n int;
begin
  perform pg_temp.as_user(a);
  r := public.run_once('r-test-00000001', 'send_friend_request', jsonb_build_object('target', b));
  if r <> '{}'::jsonb then raise exception 'first answer: %', r; end if;
  r := public.run_once('r-test-00000001', 'send_friend_request', jsonb_build_object('target', b));
  if not coalesce((r ->> 'replayed')::boolean, false) then raise exception 'not replayed: %', r; end if;
  select count(*) into n from public.friendships;
  if n <> 1 then raise exception 'friendships: %', n; end if;
  begin
    perform public.run_once('r-test-00000099', 'send_friend_request', jsonb_build_object('target', b));
    raise exception 'a second request was accepted';
  exception when others then if sqlerrm <> 'request_pending' then raise; end if; end;
  r := public.request_status('r-test-00000001');
  if not (r ->> 'done')::boolean then raise exception 'status of a seen key: %', r; end if;
  r := public.request_status('r-test-unseen001');
  if (r ->> 'done')::boolean then raise exception 'status of an unseen key: %', r; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); l uuid := gen_random_uuid(); o uuid := gen_random_uuid(); r jsonb; rv int;
begin
  insert into public.market_listings (id, seller_id, kind, title, item, price, currency)
    values (l, a, 'car', 'Test car', '{"id":"i1","kind":"car","title":"Test car"}'::jsonb, 100, 'NOK');
  insert into public.market_offers (id, listing_id, buyer_id, seller_id, kind, price, status)
    values (o, l, b, a, 'buy', 100, 'pending');
  perform pg_temp.as_user(b);
  begin
    perform public.run_once('r-test-00000002', 'market_withdraw', jsonb_build_object('deal', o, 'expect', jsonb_build_object('table', 'market_offers', 'id', o, 'rev', 5)));
    raise exception 'a stale write was accepted';
  exception when others then if sqlerrm <> 'changed_meanwhile' then raise; end if; end;
  r := public.run_once('r-test-00000002', 'market_withdraw', jsonb_build_object('deal', o, 'expect', jsonb_build_object('table', 'market_offers', 'id', o, 'rev', 0)));
  select rev into rv from public.market_offers where id = o;
  if rv <> 1 then raise exception 'rev: %', rv; end if;
  r := public.run_once('r-test-00000002', 'market_withdraw', jsonb_build_object('deal', o, 'expect', jsonb_build_object('table', 'market_offers', 'id', o, 'rev', 0)));
  if not coalesce((r ->> 'replayed')::boolean, false) then raise exception 'not replayed: %', r; end if;
end $$;

do $$
begin
  perform pg_temp.as_user(pg_temp.id('a'));
  begin
    perform public.run_once('r-test-00000003', 'no_such_op', '{}'::jsonb);
    raise exception 'an unknown operation was accepted';
  exception when others then if sqlerrm <> 'unknown_action' then raise; end if; end;
  begin
    perform public.run_once('short', 'market_cancel', '{}'::jsonb);
    raise exception 'a short key was accepted';
  exception when others then if sqlerrm <> 'invalid_request' then raise; end if; end;
end $$;

do $$
declare a uuid := pg_temp.id('a');
begin
  perform pg_temp.as_user(a);
  perform public.claim_device('device-xxxx1111');
  begin
    perform public.run_once('r-test-00000004', 'market_buy', jsonb_build_object('listing', gen_random_uuid()), 'device-yyyy2222');
    raise exception 'another phone spent money';
  exception when others then if sqlerrm <> 'other_device' then raise; end if; end;
  begin
    perform public.run_once('r-test-00000005', 'place_bid', jsonb_build_object('auction', gen_random_uuid(), 'amount', 10, 'cash', 10), null);
    raise exception 'a bid went through';
  exception when others then if sqlerrm = 'other_device' then raise exception 'the lease refused a null device'; end if; end;
end $$;

do $$
begin
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claim.role', 'anon', true);
  begin
    perform public.run_once('r-test-00000006', 'market_cancel', '{}'::jsonb);
    raise exception 'signed out was accepted';
  exception when others then if sqlerrm <> 'not_signed_in' then raise; end if; end;
  if has_function_privilege('anon', 'public.run_once(text, text, jsonb, text)', 'execute') then raise exception 'anon can run_once'; end if;
  if has_function_privilege('anon', 'public.request_status(text)', 'execute') then raise exception 'anon can request_status'; end if;
end $$;
