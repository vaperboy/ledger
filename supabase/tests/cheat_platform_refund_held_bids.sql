create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, level, created_at) values (u, nm, true, 10, now() - interval '40 days');
  return u;
end $$;
create function pg_temp.tx(orig text, product text) returns jsonb language sql as $$
  select jsonb_build_object('originalTransactionId', orig, 'transactionId', orig, 'productId', product, 'bundleId', 'com.matasdovyda.ledger',
    'environment', 'Production', 'purchaseDate', (extract(epoch from now() - interval '30 days') * 1000)::bigint);
$$;

do $$
declare s uuid := pg_temp.mk('Sela Seller'); a uuid := pg_temp.mk('Ari Refunder'); lot uuid; sg int; w public.gold_wallets; lst public.look_listings;
begin
  insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (s, 'gold.flair.bull', 'box');
  perform private.wallet(s);
  perform private.wallet(a);
  update public.gold_wallets set balance = 0 where user_id in (s, a);
  perform public.grant_purchase(a, 'cheat-ref-1', 'com.ledger.gold.chest', pg_temp.tx('cheat-ref-1', 'com.ledger.gold.chest') || jsonb_build_object('appAccountToken', a));
  update public.store_transactions set granted_at = now() - interval '30 days' where original_transaction_id = 'cheat-ref-1';

  perform pg_temp.as_user(s);
  lot := (public.look_list('gold.flair.bull', 40, 'auction', 1, 'cheat-list-1') ->> 'listing')::uuid;
  perform pg_temp.as_user(a);
  perform public.look_bid(lot, 100, 'cheat-bid-001');

  perform public.revoke_purchase('cheat-ref-1', 'com.ledger.gold.chest', pg_temp.tx('cheat-ref-1', 'com.ledger.gold.chest'));
  select * into w from public.gold_wallets where user_id = a;
  select * into lst from public.look_listings where id = lot;
  if w.held <> 0 or w.balance <> 0 or w.debt <> 0 then raise exception 'refunded gold stayed in a bid: balance % held % debt %', w.balance, w.held, w.debt; end if;
  if lst.status <> 'live' or lst.leader_id is not null or lst.top_bid is not null then raise exception 'a refunded bid still leads'; end if;

  sg := (select balance from public.gold_wallets where user_id = s);
  update public.look_listings set ends_at = now() - interval '1 second' where id = lot;
  perform private.look_tick();
  if (select balance from public.gold_wallets where user_id = s) <> sg then raise exception 'refunded gold reached another account'; end if;
  if exists (select 1 from public.cosmetic_grants where user_id = a and cosmetic_id = 'gold.flair.bull') then raise exception 'refunded gold bought the look'; end if;
end $$;
