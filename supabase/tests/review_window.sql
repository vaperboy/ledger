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

create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

do $$
declare boss uuid := pg_temp.mk('Review Boss'); rev uuid := pg_temp.mk('Apple Review'); pal uuid := pg_temp.mk('Review Pal'); sand jsonb; r jsonb; t timestamptz; kind text;
begin
  insert into public.admins (user_id) values (boss);
  insert into public.friendships (requester_id, addressee_id, status) values (rev, pal, 'accepted');
  sand := jsonb_build_object('environment', 'Sandbox', 'appAccountToken', rev);
  perform pg_temp.fails(format('select public.grant_purchase(%L, %L, %L, %L)', rev, 'sb-1', 'com.ledger.gold.pouch', pg_temp.tx('sb-1', 'com.ledger.gold.pouch', sand)), 'sandbox_purchase');
  perform pg_temp.as_user(rev);
  perform pg_temp.fails('select public.admin_set_review_window(true)', 'not_admin');
  perform pg_temp.as_user(boss);
  t := public.admin_set_review_window(true);
  if t < now() + interval '71 hours' or t > now() + interval '73 hours' then raise exception 'window %', t; end if;
  r := public.grant_purchase(rev, 'sb-1', 'com.ledger.gold.pouch', pg_temp.tx('sb-1', 'com.ledger.gold.pouch', sand));
  if not (r ->> 'granted')::boolean or pg_temp.gold(rev) <= 0 then raise exception 'review purchase refused %', r; end if;
  r := public.grant_purchase(rev, 'sb-2', 'com.ledger.season.bundle', pg_temp.tx('sb-2', 'com.ledger.season.bundle', sand));
  r := public.grant_purchase(rev, 'sb-3', 'com.ledger.pro', pg_temp.tx('sb-3', 'com.ledger.pro', sand));
  if not (r ->> 'granted')::boolean then raise exception 'review plan refused %', r; end if;
  perform public.admin_set_review_window(false);
  perform pg_temp.fails(format('select public.grant_purchase(%L, %L, %L, %L)', rev, 'sb-4', 'com.ledger.gold.pouch', pg_temp.tx('sb-4', 'com.ledger.gold.pouch', sand)), 'sandbox_purchase');

  update private.test_grants set granted_at = now() - interval '30 days';
  update public.store_transactions set granted_at = now() - interval '30 days' where user_id = rev;
  perform private.cabinet_add(rev, 'abacus', 71, 'found', 'box');
  perform pg_temp.as_user(rev);
  perform pg_temp.fails(format('select public.send_friend_gift(%L, ''abacus'', 71)', pal), 'item_held');
  if private.look_free_gold(rev) <> 0 then raise exception 'test gold buys looks'; end if;
  insert into public.cosmetic_grants (user_id, cosmetic_id, source) select rev, c.id, 'box' from private.store_cosmetics c limit 1 on conflict do nothing;
  if exists (select 1 from public.cosmetic_grants g where g.user_id = rev and g.source = 'box' and private.look_held_until(g) is null) then raise exception 'test look sellable'; end if;
  insert into public.money_claims (id, user_id, kind, pack_id, day, created_at) select 'testpack-1', rev, 'pack', id, 1, now() - interval '20 days' from private.store_money_packs where not free order by gold limit 1;
  if private.bought_money_held(rev) <= 0 then raise exception 'test money can bid'; end if;
  if private.look_free_gold(pal) <> 0 or private.test_since(pal) is not null then raise exception 'pal marked'; end if;
end $$;
