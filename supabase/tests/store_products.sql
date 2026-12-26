create temp table cast_ids (k text primary key, id uuid);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where cast_ids.k = $1 $$;
create function pg_temp.mk(k text, nm text, guest boolean default false) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role, is_anonymous) values (u, 'authenticated', 'authenticated', guest);
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at) values (u, nm, true, now(), 'NO', now());
  insert into cast_ids values (k, u);
  return u;
end $$;
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.open(u uuid) returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return public.store_state();
end $$;
create function pg_temp.ms(at timestamptz) returns bigint language sql as $$ select (extract(epoch from at) * 1000)::bigint $$;
create function pg_temp.tx(orig text, product text, u uuid, extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('originalTransactionId', orig, 'transactionId', orig, 'productId', product, 'bundleId', 'com.matasdovyda.ledger',
                            'environment', 'Production', 'inAppOwnershipType', 'PURCHASED', 'purchaseDate', pg_temp.ms(now() - interval '1 minute'),
                            'appAccountToken', u) || extra;
$$;
create function pg_temp.buy(u uuid, orig text, product text, extra jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select public.grant_purchase(u, orig, product, pg_temp.tx(orig, product, u, extra));
$$;
create function pg_temp.refund(u uuid, orig text, product text) returns jsonb language sql as $$
  select public.revoke_purchase(orig, product, pg_temp.tx(orig, product, u, jsonb_build_object('revocationDate', pg_temp.ms(now()))));
$$;
create function pg_temp.gold(u uuid) returns int language sql as $$ select coalesce((select balance from public.gold_wallets where user_id = u), 0) $$;
create function pg_temp.debt(u uuid) returns int language sql as $$ select coalesce((select debt from public.gold_wallets where user_id = u), 0) $$;
create function pg_temp.age(u uuid, d int) returns void language sql as $$
  update private.plan_gold set granted_at = granted_at - make_interval(days => d) where user_id = u;
$$;
create function pg_temp.expect(ok boolean, what text) returns void language plpgsql as $$
begin
  if not coalesce(ok, false) then raise exception '%', what; end if;
end $$;
create function pg_temp.fails(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute stmt; exception when others then msg := sqlerrm; end;
  if msg is null or msg not like code || '%' then raise exception 'expected % but got %: %', code, coalesce(msg, 'nothing'), stmt; end if;
end $$;

do $$
declare a uuid := pg_temp.mk('a', 'Ada Packs'); r jsonb;
begin
  r := pg_temp.buy(a, 'p1', 'com.ledger.gold.pouch');
  perform pg_temp.expect((r ->> 'gold')::int = 40 and pg_temp.gold(a) = 40, 'the first pouch doubles');
  r := pg_temp.buy(a, 'p1', 'com.ledger.gold.pouch');
  perform pg_temp.expect(not (r ->> 'granted')::boolean and pg_temp.gold(a) = 40, 'one transaction is granted once');
  r := pg_temp.buy(a, 'p2', 'com.ledger.gold.pouch');
  perform pg_temp.expect((r ->> 'gold')::int = 20, 'the double is once per size');
  r := pg_temp.buy(a, 'p3', 'com.ledger.gold.purse');
  perform pg_temp.expect((r ->> 'gold')::int = 110, 'another size doubles once more');
  r := pg_temp.buy(a, 'p4', 'com.ledger.gold.crate');
  perform pg_temp.expect((r ->> 'gold')::int = 3000, 'the new 1500 pack doubles');
  r := pg_temp.buy(a, 'p5', 'com.ledger.gold.crate');
  perform pg_temp.expect((r ->> 'gold')::int = 1500, 'and only once');
  perform pg_temp.expect((pg_temp.open(a) -> 'doubledPacks') @> '["com.ledger.gold.crate","com.ledger.gold.pouch","com.ledger.gold.purse"]'
                         and jsonb_array_length(pg_temp.open(a) -> 'doubledPacks') = 3, 'the state lists the sizes already doubled');
  perform pg_temp.refund(a, 'p4', 'com.ledger.gold.crate');
  perform pg_temp.expect(pg_temp.gold(a) = 40 + 20 + 110 + 1500, 'a refunded double takes back everything it gave');
end $$;

do $$
declare s uuid := pg_temp.mk('s', 'Sam Starter'); r jsonb;
begin
  r := pg_temp.buy(s, 's1', 'com.ledger.starter.pack');
  perform pg_temp.expect((r ->> 'gold')::int = 30 and pg_temp.gold(s) = 30, 'the starter pack gives 30, never doubled');
  r := pg_temp.buy(s, 's2', 'com.ledger.starter.pack');
  perform pg_temp.expect(not (r ->> 'granted')::boolean and r ->> 'reason' = 'once' and pg_temp.gold(s) = 30, 'one starter pack per player');
  perform pg_temp.expect((pg_temp.open(s) ->> 'starterPackBought')::boolean and (pg_temp.open(s) ->> 'paid')::boolean, 'the state says it was bought');
  perform pg_temp.expect((pg_temp.open(s) -> 'cosmetics') ? 'gold.flair.starter', 'the starter look is recorded');
  perform pg_temp.refund(s, 's1', 'com.ledger.starter.pack');
  perform pg_temp.expect(pg_temp.gold(s) = 0 and not (pg_temp.open(s) -> 'cosmetics') ? 'gold.flair.starter', 'a refund takes the gold and the look');
end $$;

do $$
declare m uuid := pg_temp.mk('m', 'Mia Plus'); o uuid := pg_temp.mk('o', 'Ola Shared'); r jsonb; ends timestamptz := now() + interval '30 days';
begin
  perform pg_temp.expect((pg_temp.open(m) ->> 'wallet') is not null and pg_temp.gold(m) = 0, 'no plan, no monthly gold');
  perform pg_temp.buy(m, 'plus-1', 'com.ledger.plus.monthly', jsonb_build_object('expiresDate', pg_temp.ms(ends)));
  perform pg_temp.open(m);
  perform pg_temp.open(m);
  perform pg_temp.expect(pg_temp.gold(m) = 60, 'sixty gold once when the game is opened');
  perform pg_temp.age(m, 29);
  perform pg_temp.open(m);
  perform pg_temp.expect(pg_temp.gold(m) = 60, 'not again within thirty days');
  perform pg_temp.age(m, 1);
  perform pg_temp.open(m);
  perform pg_temp.expect(pg_temp.gold(m) = 120, 'again after thirty days');
  perform pg_temp.age(m, 200);
  perform pg_temp.open(m);
  perform pg_temp.open(m);
  perform pg_temp.expect(pg_temp.gold(m) = 180, 'never in arrears for more than one month');
  perform pg_temp.buy(o, 'plus-1', 'com.ledger.plus.monthly', jsonb_build_object('expiresDate', pg_temp.ms(ends), 'appAccountToken', o));
  perform pg_temp.open(o);
  perform pg_temp.expect(pg_temp.gold(o) = 0, 'one subscription pays one account a month');
  update public.store_plans set expires_at = now() - interval '10 days' where user_id = m;
  perform pg_temp.age(m, 31);
  perform pg_temp.open(m);
  perform pg_temp.expect(pg_temp.gold(m) = 180, 'it stops when the plan ends');
  perform pg_temp.expect(not private.has_premium(m, private.current_season()), 'and so does the premium pass');
end $$;

do $$
declare f uuid := pg_temp.mk('f', 'Finn Refund'); g int;
begin
  perform pg_temp.buy(f, 'plus-r', 'com.ledger.plus.monthly', jsonb_build_object('expiresDate', pg_temp.ms(now() + interval '30 days')));
  perform pg_temp.open(f);
  perform pg_temp.expect(pg_temp.gold(f) = 60, 'monthly gold before the refund');
  update public.gold_wallets set balance = 10 where user_id = f;
  perform pg_temp.refund(f, 'plus-r', 'com.ledger.plus.monthly');
  perform pg_temp.expect(pg_temp.gold(f) = 0 and pg_temp.debt(f) = 50, 'a refunded plan takes back its monthly gold, the spent part as debt');
  perform pg_temp.open(f);
  perform pg_temp.expect(pg_temp.gold(f) = 0, 'and pays no more');
  perform public.restore_purchase('plus-r', 'com.ledger.plus.monthly', pg_temp.tx('plus-r', 'com.ledger.plus.monthly', f));
  perform pg_temp.expect(pg_temp.gold(f) = 10 and pg_temp.debt(f) = 0, 'a reversed refund gives it back once');
end $$;

do $$
declare p uuid := pg_temp.mk('p', 'Pia Life'); r jsonb;
begin
  r := pg_temp.buy(p, 'life', 'com.ledger.pro');
  perform pg_temp.expect((r ->> 'gold')::int = 500, 'Plus for life gives 500 at once');
  perform pg_temp.open(p);
  perform pg_temp.expect(pg_temp.gold(p) = 560, 'and the monthly gold');
  perform pg_temp.expect(private.has_premium(p, 1) and private.has_premium(p, 9) and private.has_plus(p), 'and the premium pass every season');
  perform pg_temp.expect((pg_temp.open(p) -> 'cosmetics') ? 'gold.flair.plus', 'and the Plus flair');
  perform pg_temp.expect(exists (select 1 from public.cosmetic_grants where user_id = p and source = 'plan'), 'and the club flair of the month');
  perform pg_temp.refund(p, 'life', 'com.ledger.pro');
  perform pg_temp.open(p);
  perform pg_temp.expect(pg_temp.gold(p) = 0 and not private.has_plus(p) and not (pg_temp.open(p) -> 'cosmetics') ? 'gold.flair.plus', 'a refund takes it all back');
end $$;

do $$
declare y uuid := pg_temp.mk('y', 'Yan Yearly');
begin
  perform pg_temp.buy(y, 'proy', 'com.ledger.pro.yearly', jsonb_build_object('expiresDate', pg_temp.ms(now() + interval '100 days')));
  perform pg_temp.open(y);
  perform pg_temp.expect(private.has_plus(y) and pg_temp.gold(y) = 60 and not exists (select 1 from public.store_perks where user_id = y),
                         'the removed yearly Pro counts as Plus while it lasts');
  update public.store_plans set expires_at = now() - interval '10 days' where user_id = y;
  perform pg_temp.expect(not private.has_plus(y), 'and ends with it');
end $$;

do $$
declare x uuid := pg_temp.mk('x', 'Gus Guest', true); r jsonb;
begin
  r := pg_temp.buy(x, 'guest-life', 'com.ledger.plus.yearly', jsonb_build_object('expiresDate', pg_temp.ms(now() + interval '300 days')));
  perform pg_temp.open(x);
  perform pg_temp.expect((r ->> 'granted')::boolean and pg_temp.gold(x) = 0, 'a guest holds no gold');
  update auth.users set is_anonymous = false where id = x;
  perform pg_temp.open(x);
  perform pg_temp.expect(pg_temp.gold(x) = 60, 'a guest plan pays when the account is made');
end $$;

do $$
declare z uuid := pg_temp.mk('z', 'Zed Free'); t jsonb;
begin
  t := private.ad_terms(z);
  perform pg_temp.expect((t ->> 'gold')::int = 1 and (t ->> 'cooldown')::int = 300 and (t ->> 'perDay')::int = 10, 'free players: 1 gold, 5 minutes, 10 a day');
  perform pg_temp.buy(z, 'z1', 'com.ledger.gold.pouch');
  t := private.ad_terms(z);
  perform pg_temp.expect((t ->> 'gold')::int = 2 and (t ->> 'cooldown')::int = 180 and (t ->> 'perDay')::int = 10, 'supporters: 2 gold, 3 minutes, 10 a day');
end $$;

do $$
declare w uuid := pg_temp.mk('w', 'Fred Founder'); v uuid := pg_temp.mk('v', 'Vera Founder'); r jsonb;
begin
  r := pg_temp.buy(w, 'f1', 'com.ledger.founder');
  perform pg_temp.expect((r ->> 'gold')::int = 2500 and private.has_plus(w), 'founders get 2500 gold and Plus for life');
  perform pg_temp.open(w);
  perform pg_temp.expect((pg_temp.open(w) -> 'cosmetics') @> '["gold.flair.founder","gold.flair.plus","gold.style.founder","card.founder"]', 'the founder pieces are recorded');
  perform pg_temp.buy(v, 'f2', 'com.ledger.founder');
  update public.store_perks set granted_at = now() - interval '1 day' where user_id = w;
  perform pg_temp.as_user(pg_temp.id('a'));
  perform pg_temp.expect(public.founders_wall() = '["Fred Founder","Vera Founder"]'::jsonb, 'the wall lists founders, newest last: ' || public.founders_wall()::text);
  alter table public.profiles disable trigger user;
  update public.profiles set display_name = 'Sh1t House' where id = v;
  alter table public.profiles enable trigger user;
  perform pg_temp.expect(public.founders_wall() = '["Fred Founder","A founder"]'::jsonb, 'a refused name is not shown');
  perform pg_temp.refund(w, 'f1', 'com.ledger.founder');
  perform pg_temp.expect(public.founders_wall() = '["A founder"]'::jsonb, 'a refunded founder leaves the wall');
end $$;

do $$
declare boss uuid := pg_temp.mk('boss', 'Owner'); u uuid := pg_temp.id('a'); r jsonb;
begin
  insert into public.admins (user_id) values (boss);
  perform pg_temp.expect(private.season_start(1) = date '2027-01-01' and private.season_start(2) = date '2027-04-01', 'season one starts 1 January 2027 and lasts 90 days');
  perform pg_temp.as_user(u);
  perform pg_temp.fails('select public.admin_set_season_start(date ''2027-02-01'')', 'not_admin');
  perform pg_temp.as_user(boss);
  r := public.admin_set_season_start(private.utc_today() - 91);
  perform pg_temp.expect((r ->> 'season')::int = 2 and private.current_season() = 2 and private.season_start(2) = private.utc_today() - 1, 'the owner moves the start');
  perform pg_temp.expect(pg_temp.open(u) ->> 'seasonStart' = (private.utc_today() - 91)::text, 'the app reads it');
end $$;

do $$
declare n int; low int;
begin
  for n in 1..3 loop
    select sum(amount) into low from private.store_pass_rewards where season = n and track = 'p' and kind = 'gold';
    perform pg_temp.expect(low >= 300, 'season ' || n || ' premium gold is ' || low);
  end loop;
end $$;
