create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, nm, true, now(), 'NO', now());
  return u;
end $$;
create function pg_temp.ms(at timestamptz) returns bigint language sql as $$ select (extract(epoch from at) * 1000)::bigint $$;
create function pg_temp.tx(orig text, product text, extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('originalTransactionId', orig, 'transactionId', orig, 'productId', product, 'bundleId', 'com.matasdovyda.ledger',
                            'environment', 'Production', 'inAppOwnershipType', 'PURCHASED', 'purchaseDate', pg_temp.ms(now() - interval '1 hour')) || extra;
$$;
create function pg_temp.gold(u uuid) returns int language sql as $$ select coalesce((select balance from public.gold_wallets where user_id = u), 0) $$;
create function pg_temp.fails(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute stmt; exception when others then msg := sqlerrm; end;
  if msg is null or msg not like code || '%' then raise exception 'expected % but got %: %', code, coalesce(msg, 'nothing'), stmt; end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Gus Guest'); b uuid := pg_temp.mk('Bea Other'); r jsonb; start_a int; start_b int; pro int;
begin
  select gold into pro from private.store_gold_products where product_id = 'com.ledger.pro';
  perform private.wallet(a), private.wallet(b);
  start_a := pg_temp.gold(a);
  start_b := pg_temp.gold(b);
  r := public.grant_purchase(a, 'guest-pro', 'com.ledger.pro', pg_temp.tx('guest-pro', 'com.ledger.pro'));
  if not (r ->> 'granted')::boolean or pg_temp.gold(a) <> start_a + pro then raise exception 'a guest plan did not reach the new account: %', r; end if;
  r := public.grant_purchase(a, 'guest-pro', 'com.ledger.pro', pg_temp.tx('guest-pro', 'com.ledger.pro'));
  if (r ->> 'granted')::boolean or r ->> 'reason' <> 'already' or pg_temp.gold(a) <> start_a + pro then raise exception 'sending the plan twice paid twice: %', r; end if;
  r := public.grant_purchase(b, 'guest-pro', 'com.ledger.pro', pg_temp.tx('guest-pro', 'com.ledger.pro'));
  if (r ->> 'granted')::boolean or r ->> 'reason' <> 'other_account' or pg_temp.gold(b) <> start_b then raise exception 'one plan reached two accounts: %', r; end if;
  if exists (select 1 from public.store_perks where user_id = b) then raise exception 'the second account holds the plan'; end if;

  delete from auth.users where id = a;
  r := public.grant_purchase(b, 'guest-pro', 'com.ledger.pro', pg_temp.tx('guest-pro', 'com.ledger.pro'));
  if not (r ->> 'granted')::boolean or (r ->> 'gold')::int <> 0 or pg_temp.gold(b) <> start_b then raise exception 'deleting the account paid the plan gold again: %', r; end if;
  if not exists (select 1 from public.store_perks where user_id = b and perk = 'pro') then raise exception 'the plan was lost with the deleted account'; end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Una Upgrade'); b uuid := pg_temp.mk('Ben Second'); r jsonb; season int := private.current_season(); ends timestamptz := now() + interval '30 days';
begin
  r := public.grant_purchase(a, 'guest-plus', 'com.ledger.plus.monthly', pg_temp.tx('guest-plus', 'com.ledger.plus.monthly', jsonb_build_object('expiresDate', pg_temp.ms(ends))));
  if not (r ->> 'granted')::boolean or not private.has_premium(a, season) then raise exception 'Plus bought as a guest did not open the pass: %', r; end if;
  r := public.grant_purchase(b, 'guest-plus', 'com.ledger.plus.monthly', pg_temp.tx('guest-plus', 'com.ledger.plus.monthly', jsonb_build_object('expiresDate', pg_temp.ms(ends))));
  if (r ->> 'granted')::boolean or private.has_premium(b, season) then raise exception 'one Plus opened the pass on two accounts: %', r; end if;
  r := public.grant_purchase(a, 'guest-plus', 'com.ledger.plus.monthly',
                             pg_temp.tx('guest-plus', 'com.ledger.plus.monthly', jsonb_build_object('transactionId', 'guest-plus-2', 'expiresDate', pg_temp.ms(ends + interval '30 days'))));
  if (select count(*) from public.store_plans where original_transaction_id = 'guest-plus') <> 1
     or (select expires_at from public.store_plans where original_transaction_id = 'guest-plus') < ends + interval '29 days' then
    raise exception 'the renewal did not reach the same account: %', r;
  end if;
  perform public.revoke_purchase('guest-plus', 'com.ledger.plus.monthly', pg_temp.tx('guest-plus', 'com.ledger.plus.monthly', jsonb_build_object('revocationDate', pg_temp.ms(now()))));
  if private.has_premium(a, season) then raise exception 'a refunded Plus still opens the pass'; end if;
  r := public.grant_purchase(a, 'guest-plus', 'com.ledger.plus.monthly', pg_temp.tx('guest-plus', 'com.ledger.plus.monthly', jsonb_build_object('expiresDate', pg_temp.ms(ends))));
  if (r ->> 'granted')::boolean or private.has_premium(a, season) then raise exception 'an old receipt brought a refunded Plus back: %', r; end if;
  r := public.grant_purchase(a, 'guest-plus', 'com.ledger.plus.monthly',
                             pg_temp.tx('guest-plus', 'com.ledger.plus.monthly', jsonb_build_object('purchaseDate', pg_temp.ms(now() + interval '1 minute'), 'expiresDate', pg_temp.ms(ends))));
  if not (r ->> 'granted')::boolean or not private.has_premium(a, season) then raise exception 'subscribing again after a refund gave nothing: %', r; end if;
end $$;

do $$
declare a uuid := pg_temp.mk('Rae Refund'); r jsonb; start_gold int; p text;
begin
  perform private.wallet(a);
  start_gold := pg_temp.gold(a);
  perform public.revoke_purchase('guest-late', 'com.ledger.pro', pg_temp.tx('guest-late', 'com.ledger.pro', jsonb_build_object('revocationDate', pg_temp.ms(now()))));
  r := public.grant_purchase(a, 'guest-late', 'com.ledger.pro', pg_temp.tx('guest-late', 'com.ledger.pro'));
  if (r ->> 'granted')::boolean or r ->> 'reason' <> 'refunded' or pg_temp.gold(a) <> start_gold then raise exception 'a plan refunded before sign-in still paid: %', r; end if;

  foreach p in array array['com.ledger.gold.pouch', 'com.ledger.season.bundle', 'com.ledger.season.levels'] loop
    perform pg_temp.fails(format('select public.grant_purchase(%L, %L, %L, %L)', a, 'guest-' || p, p, pg_temp.tx('guest-' || p, p)), 'wrong_account');
  end loop;
  perform pg_temp.fails(format('select public.grant_purchase(%L, %L, %L, %L)', a, 'guest-family', 'com.ledger.pro',
                               pg_temp.tx('guest-family', 'com.ledger.pro', '{"inAppOwnershipType":"FAMILY_SHARED"}')), 'wrong_account');
  perform pg_temp.fails(format('select public.grant_purchase(%L, %L, %L, %L)', a, 'guest-else', 'com.ledger.pro',
                               pg_temp.tx('guest-else', 'com.ledger.pro', jsonb_build_object('appAccountToken', gen_random_uuid()))), 'wrong_account');
  if pg_temp.gold(a) <> start_gold then raise exception 'a refused purchase paid gold'; end if;
end $$;
