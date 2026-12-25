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
declare a uuid := pg_temp.mk('Rev Ersed'); r jsonb; g int; boxes int; kind text; season int := private.current_season(); ends timestamptz := now() + interval '30 days'; rev jsonb;
begin
  perform private.wallet(a);
  rev := jsonb_build_object('revocationDate', pg_temp.ms(now()));
  r := public.grant_purchase(a, 'rv-gold', 'com.ledger.gold.pouch', pg_temp.tx('rv-gold', 'com.ledger.gold.pouch', jsonb_build_object('appAccountToken', a)));
  r := public.grant_purchase(a, 'rv-pass', 'com.ledger.season.bundle', pg_temp.tx('rv-pass', 'com.ledger.season.bundle', jsonb_build_object('appAccountToken', a)));
  kind := r ->> 'boxKind';
  select coalesce(sum(count), 0) into boxes from public.gold_box_stock where user_id = a;
  if boxes < 1 then raise exception 'pass without boxes %', r; end if;
  update public.gold_wallets set balance = 10 where user_id = a;
  g := 10;
  perform public.revoke_purchase('rv-gold', 'com.ledger.gold.pouch', pg_temp.tx('rv-gold', 'com.ledger.gold.pouch', rev));
  perform public.revoke_purchase('rv-pass', 'com.ledger.season.bundle', pg_temp.tx('rv-pass', 'com.ledger.season.bundle', rev));
  if (select debt from public.gold_wallets where user_id = a) <= 0 then raise exception 'no debt to forgive'; end if;
  perform public.restore_purchase('rv-gold', 'com.ledger.gold.pouch', pg_temp.tx('rv-gold', 'com.ledger.gold.pouch'));
  perform public.restore_purchase('rv-pass', 'com.ledger.season.bundle', pg_temp.tx('rv-pass', 'com.ledger.season.bundle'));
  r := public.restore_purchase('rv-pass', 'com.ledger.season.bundle', pg_temp.tx('rv-pass', 'com.ledger.season.bundle'));
  if (r ->> 'restored')::boolean then raise exception 'restored twice: %', r; end if;
  if pg_temp.gold(a) <> g or (select debt from public.gold_wallets where user_id = a) <> 0 then raise exception 'gold % debt %', pg_temp.gold(a), (select debt from public.gold_wallets where user_id = a); end if;
  if (select coalesce(sum(count), 0) from public.gold_box_stock where user_id = a) <> boxes then raise exception 'boxes not back'; end if;
  if not exists (select 1 from public.pass_owners where user_id = a) then raise exception 'pass not back'; end if;
  if exists (select 1 from public.store_transactions where user_id = a and revoked_at is not null)
     or exists (select 1 from private.purchase_claims where user_id = a and revoked_at is not null) then raise exception 'still revoked'; end if;

  perform public.grant_purchase(a, 'rv-plus', 'com.ledger.plus.monthly', pg_temp.tx('rv-plus', 'com.ledger.plus.monthly', jsonb_build_object('expiresDate', pg_temp.ms(ends))));
  delete from public.pass_owners where user_id = a;
  perform public.revoke_purchase('rv-plus', 'com.ledger.plus.monthly', pg_temp.tx('rv-plus', 'com.ledger.plus.monthly', rev));
  if private.has_premium(a, season) then raise exception 'refund left Plus'; end if;
  perform public.restore_purchase('rv-plus', 'com.ledger.plus.monthly', pg_temp.tx('rv-plus', 'com.ledger.plus.monthly'));
  if not private.has_premium(a, season) then raise exception 'Plus not back'; end if;
  if has_function_privilege('authenticated', 'public.restore_purchase(text, text, jsonb)', 'execute') then raise exception 'players can call it'; end if;
end $$;
