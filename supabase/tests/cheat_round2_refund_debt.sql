create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, nm, true, now(), 'NO', now());
  return u;
end $$;
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.ms(at timestamptz) returns bigint language sql as $$ select (extract(epoch from at) * 1000)::bigint $$;
create function pg_temp.tx(orig text, apple text, extra jsonb default '{}'::jsonb, product text default 'com.ledger.gold.chest') returns jsonb language sql as $$
  select jsonb_build_object('originalTransactionId', orig, 'transactionId', orig, 'productId', product, 'bundleId', 'com.matasdovyda.ledger',
                            'environment', 'Production', 'inAppOwnershipType', 'PURCHASED', 'purchaseDate', pg_temp.ms(now() - interval '1 hour'),
                            'appTransactionId', apple) || extra;
$$;
create function pg_temp.buy(u uuid, orig text, apple text) returns jsonb language sql as $$
  select public.grant_purchase(u, orig, 'com.ledger.gold.chest', pg_temp.tx(orig, apple, jsonb_build_object('appAccountToken', u)));
$$;
create function pg_temp.refund(orig text, apple text) returns jsonb language sql as $$
  select public.revoke_purchase(orig, 'com.ledger.gold.chest', pg_temp.tx(orig, apple, jsonb_build_object('revocationDate', pg_temp.ms(now()))));
$$;
create function pg_temp.debt(u uuid) returns int language sql as $$ select coalesce((select debt from public.gold_wallets where user_id = u), 0) $$;
create function pg_temp.leave(u uuid) returns void language plpgsql as $$ begin perform pg_temp.as_user(u); perform public.delete_my_account(); end $$;

do $$
declare a uuid; b uuid; c uuid; other uuid; spent int; got jsonb;
begin
  a := pg_temp.mk('Ina First');
  perform pg_temp.buy(a, 'd-1', 'apple-one');
  perform pg_temp.buy(a, 'd-1b', 'apple-one');
  update public.gold_wallets set balance = 0 where user_id = a;
  perform pg_temp.refund('d-1', 'apple-one');
  perform pg_temp.refund('d-1b', 'apple-one');
  spent := pg_temp.debt(a);
  if spent <= 180 then raise exception 'no debt to carry'; end if;
  perform pg_temp.leave(a);
  other := pg_temp.mk('Ola Other');
  perform pg_temp.buy(other, 'd-other', 'apple-two');
  if pg_temp.debt(other) <> 0 then raise exception 'a stranger got the debt'; end if;
  b := pg_temp.mk('Ina Again');
  got := pg_temp.buy(b, 'd-2', 'apple-one');
  if (got -> 'state' ->> 'debt')::int <> greatest(0, spent - (got ->> 'gold')::int) then
    raise exception 'the debt did not follow the purchase account: % after %', got, spent;
  end if;
  got := pg_temp.buy(b, 'd-3', 'apple-one');
  if pg_temp.debt(b) <> 0 or (select sum(-delta) from public.gold_ledger where user_id = b and kind = 'debt_paid') <> spent then
    raise exception 'the debt is paid once: % %', pg_temp.debt(b), got;
  end if;

  a := pg_temp.mk('Per Later');
  perform pg_temp.buy(a, 'd-4', 'apple-three');
  update public.gold_wallets set balance = 0 where user_id = a;
  perform pg_temp.leave(a);
  b := pg_temp.mk('Per Again');
  perform pg_temp.buy(b, 'd-5', 'apple-three');
  if pg_temp.debt(b) <> 0 then raise exception 'deleting without a refund leaves no debt'; end if;
  perform pg_temp.refund('d-4', 'apple-three');
  perform pg_temp.refund('d-4', 'apple-three');
  c := pg_temp.mk('Per Third');
  got := pg_temp.buy(c, 'd-6', 'apple-three');
  if (select coalesce(sum(-delta), 0) from public.gold_ledger where user_id = c and kind = 'debt_paid') <> 180 then
    raise exception 'a refund after deletion was lost: %', got;
  end if;

  a := pg_temp.mk('Kim Kept');
  perform pg_temp.buy(a, 'd-7', 'apple-four');
  perform pg_temp.leave(a);
  perform pg_temp.refund('d-7', 'apple-four');
  b := pg_temp.mk('Kim Again');
  perform pg_temp.buy(b, 'd-8', 'apple-four');
  if exists (select 1 from public.gold_ledger where user_id = b and kind = 'debt_paid') then raise exception 'unspent gold lost with the account is not owed'; end if;

  a := pg_temp.mk('Rut Reversed');
  perform pg_temp.buy(a, 'd-9', 'apple-five');
  update public.gold_wallets set balance = 0 where user_id = a;
  perform pg_temp.refund('d-9', 'apple-five');
  perform pg_temp.leave(a);
  perform public.restore_purchase('d-9', 'com.ledger.gold.chest', pg_temp.tx('d-9', 'apple-five'));
  b := pg_temp.mk('Rut Again');
  perform pg_temp.buy(b, 'd-10', 'apple-five');
  if exists (select 1 from public.gold_ledger where user_id = b and kind = 'debt_paid') then raise exception 'a reversed refund is not owed'; end if;

  a := pg_temp.mk('Siv Signin');
  insert into auth.identities (user_id, provider, provider_id) values (a, 'apple', 'sub-siv');
  perform pg_temp.buy(a, 'd-11', 'apple-six');
  update public.gold_wallets set balance = 0 where user_id = a;
  perform pg_temp.refund('d-11', 'apple-six');
  perform pg_temp.leave(a);
  b := pg_temp.mk('Siv Again');
  insert into auth.identities (user_id, provider, provider_id) values (b, 'apple', 'sub-siv');
  perform pg_temp.buy(b, 'd-12', 'apple-seven');
  if not exists (select 1 from public.gold_ledger where user_id = b and kind = 'debt_paid' and delta = -180) then raise exception 'the sign-in identity does not carry the debt'; end if;
  if exists (select 1 from private.departed_debts where keys::text like '%sub-siv%' or keys::text like '%apple-%') then raise exception 'identifiers are stored as hashes only'; end if;
end $$;
