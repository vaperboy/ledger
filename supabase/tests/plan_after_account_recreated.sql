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
declare a uuid := pg_temp.mk('Old Me'); b uuid := pg_temp.mk('New Me'); c uuid := pg_temp.mk('Someone Else'); r jsonb; pro int; start_b int; extra jsonb; ends timestamptz := now() + interval '30 days';
begin
  extra := jsonb_build_object('appAccountToken', a);
  perform public.grant_purchase(a, 'own-pro', 'com.ledger.pro', pg_temp.tx('own-pro', 'com.ledger.pro', extra));
  perform public.grant_purchase(a, 'own-plus', 'com.ledger.plus.monthly', pg_temp.tx('own-plus', 'com.ledger.plus.monthly', extra || jsonb_build_object('expiresDate', pg_temp.ms(ends))));
  perform public.grant_purchase(a, 'own-pouch', 'com.ledger.gold.pouch', pg_temp.tx('own-pouch', 'com.ledger.gold.pouch', extra));
  perform pg_temp.fails(format('select public.grant_purchase(%L, %L, %L, %L)', b, 'own-pro', 'com.ledger.pro', pg_temp.tx('own-pro', 'com.ledger.pro', extra)), 'wrong_account');
  delete from auth.users where id = a;
  perform private.wallet(b);
  start_b := pg_temp.gold(b);
  r := public.grant_purchase(b, 'own-pro', 'com.ledger.pro', pg_temp.tx('own-pro', 'com.ledger.pro', extra));
  if not (r ->> 'granted')::boolean or pg_temp.gold(b) <> start_b or not exists (select 1 from public.store_perks where user_id = b and perk = 'pro') then
    raise exception 'the plan did not follow the recreated account: %', r; end if;
  r := public.grant_purchase(b, 'own-plus', 'com.ledger.plus.monthly', pg_temp.tx('own-plus', 'com.ledger.plus.monthly', extra || jsonb_build_object('expiresDate', pg_temp.ms(ends))));
  if not (r ->> 'granted')::boolean or not private.has_premium(b, private.current_season()) then raise exception 'Plus did not follow: %', r; end if;
  r := public.grant_purchase(b, 'own-pro', 'com.ledger.pro', pg_temp.tx('own-pro', 'com.ledger.pro', extra));
  if r ->> 'reason' <> 'already' then raise exception 'sent again: %', r; end if;
  perform pg_temp.fails(format('select public.grant_purchase(%L, %L, %L, %L)', c, 'own-pro', 'com.ledger.pro', pg_temp.tx('own-pro', 'com.ledger.pro', extra)), 'wrong_account');
  perform pg_temp.fails(format('select public.grant_purchase(%L, %L, %L, %L)', b, 'own-pouch', 'com.ledger.gold.pouch', pg_temp.tx('own-pouch', 'com.ledger.gold.pouch', extra)), 'wrong_account');
end $$;
