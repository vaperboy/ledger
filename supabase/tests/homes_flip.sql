create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', coalesce(u::text, ''), true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;

create function pg_temp.mk(nm text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, created_at, last_seen_at, level) values (u, nm, true, 'NO', now() - interval '60 days', now(), 40);
  perform pg_temp.as_user(u);
  perform public.sync_player_account(jsonb_build_object('currency', 'NOK', 'cash', 200000, 'netWorth', 200000, 'gameWeek', 1, 'graceWeek', 0), '[]'::jsonb);
  return u;
end $$;

create function pg_temp.fails(sql text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin execute sql; exception when others then msg := sqlerrm; end;
  if msg is null then raise exception 'accepted: %', sql; end if;
  if msg <> code then raise exception 'expected % got %: %', code, msg, sql; end if;
end $$;

create function pg_temp.eq(got numeric, want numeric, what text) returns void language plpgsql as $$
begin
  if got is distinct from want then raise exception '%: got %, want %', what, got, want; end if;
end $$;

create function pg_temp.fund(u uuid, amount numeric) returns void language sql as $$
  select private.money_post(private.money_wallet(u), amount - private.money_balance(u), 'test_fund', gen_random_uuid()::text);
$$;

create function pg_temp.pass(f uuid, share numeric) returns void language sql as $$
  update public.home_flips set started_at = started_at - share * (done_at - started_at), done_at = done_at - share * (done_at - started_at) where id = f;
$$;

do $$
declare
  ann uuid := pg_temp.mk('Ann Flipper'); ben uuid := pg_temp.mk('Ben Builder');
  r jsonb; a jsonb; b jsonb; c jsonb; fa uuid; fb uuid; fc uuid; w0 numeric; wb numeric; spent numeric; price numeric; plan jsonb; extra numeric;
begin
  update public.profiles set level = 40;
  perform pg_temp.fund(ann, 1000000000);
  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (ben, 'c1', 'Ben Roofs', 'construction', 'oslo', 'NO'), (ben, 'c2', 'Ben Cafe', 'cafe', 'oslo', 'NO');

  perform pg_temp.as_user(ann);
  r := public.home_flips('NO');
  if jsonb_array_length(r -> 'offers') <> 4 or jsonb_array_length(r -> 'mine') <> 0 then raise exception 'offers %', r; end if;
  if r::text <> public.home_flips('NO')::text then raise exception 'offers changed on a second look'; end if;
  a := r -> 'offers' -> 0; b := r -> 'offers' -> 1; c := r -> 'offers' -> 2;
  fa := (a ->> 'id')::uuid; fb := (b ->> 'id')::uuid; fc := (c ->> 'id')::uuid;
  update private.home_flip_faults set faults = '{damp,roof}' where flip_id in (fa, fb, fc);
  if jsonb_array_length(public.home_flips('NO') -> 'offers' -> 0 -> 'faults') <> 0 then raise exception 'faults leaked'; end if;
  if has_table_privilege('authenticated', 'private.home_flip_faults', 'select') or has_table_privilege('authenticated', 'public.home_flips', 'select') then raise exception 'readable'; end if;
  if has_table_privilege('authenticated', 'public.home_flips', 'update') then raise exception 'writable'; end if;

  perform pg_temp.fails(format('select public.home_flip_start(%L, 2)', fa), 'invalid_action');
  perform pg_temp.fails(format('select public.home_flip_sell(%L)', fa), 'invalid_action');
  perform pg_temp.as_user(ben);
  perform pg_temp.fails(format('select public.home_flip_buy(%L)', fa), 'not_found');
  perform pg_temp.fails(format('select public.home_flip_inspect(%L)', fa), 'not_found');
  perform pg_temp.fund(ben, 0);
  r := public.home_flips('NO');
  perform pg_temp.fails(format('select public.home_flip_buy(%L)', r -> 'offers' -> 0 ->> 'id'), 'insufficient_funds');
  wb := private.money_balance(ben);

  perform pg_temp.as_user(ann);
  w0 := private.money_balance(ann);
  r := public.home_flip_inspect(fa);
  if jsonb_array_length(r -> 'faults') <> 2 then raise exception 'inspection %', r; end if;
  r := public.home_flip_inspect(fa);
  perform pg_temp.eq(private.money_balance(ann), w0 - (a ->> 'inspectFee')::numeric, 'one inspection fee');
  w0 := private.money_balance(ann);
  price := (a ->> 'price')::numeric;
  r := public.home_flip_buy(fa);
  r := public.home_flip_buy(fa);
  perform pg_temp.eq(private.money_balance(ann), w0 - price, 'paid once');

  w0 := private.money_balance(ann);
  perform pg_temp.fails(format('select public.home_flip_start(%L, 2, %L, ''c2'')', fa, ben), 'not_found');
  r := public.home_flip_start(fa, 2, ben, 'c1');
  spent := w0 - private.money_balance(ann);
  r := public.home_flip_start(fa, 2, ben, 'c1');
  perform pg_temp.eq(private.money_balance(ann), w0 - spent, 'work paid once');
  if private.money_balance(ben) <= wb then raise exception 'the builder was not paid'; end if;
  if private.money_balance(ben) - wb > 0.35 * (select (private.home_flip_plan(design_value, country_code, 2, private.pm_num('flip.player_labour')) ->> 'labour')::numeric from public.home_flips where id = fa) then
    raise exception 'the builder kept the wages of the crew';
  end if;
  if r ->> 'contractor' <> 'Ben Roofs' then raise exception 'contractor %', r; end if;
  perform pg_temp.fails(format('select public.home_flip_finish(%L)', fa), 'not_ready');
  perform pg_temp.fails(format('select public.home_flip_sell(%L)', fa), 'invalid_action');
  w0 := private.money_balance(ann);
  r := public.home_flip_stop(fa);
  perform pg_temp.eq(private.money_balance(ann), w0, 'stopping refunds nothing');
  r := public.home_flip_start(fa, 2);
  perform pg_temp.pass(fa, 1);
  w0 := private.money_balance(ann);
  r := public.home_flip_finish(fa);
  perform pg_temp.eq(private.money_balance(ann), w0, 'known faults were already paid');
  perform pg_temp.fails(format('select public.home_flip_start(%L, 3)', fa), 'invalid_action');
  w0 := private.money_balance(ann);
  r := public.home_flip_sell(fa);
  r := public.home_flip_sell(fa);
  perform pg_temp.eq(private.money_balance(ann), w0 + (r ->> 'sale')::numeric, 'sold once');
  if (r ->> 'sale')::numeric > (a ->> 'ceiling')::numeric then raise exception 'over the street ceiling %', r; end if;

  w0 := private.money_balance(ann);
  r := public.home_flip_buy(fb);
  r := public.home_flip_sell(fb);
  if private.money_balance(ann) >= w0 then raise exception 'buying and selling straight back made money'; end if;

  update public.player_market_rules set value = 1 where key = 'flip.active_max';
  perform public.home_flip_buy(fc);
  perform pg_temp.fails(format('select public.home_flip_buy(%L)', public.home_flips('NO') -> 'offers' -> 0 ->> 'id'), 'too_many');
  update public.player_market_rules set value = 3 where key = 'flip.active_max';
  r := public.home_flip_start(fc, 3);
  if jsonb_array_length(r -> 'faults') <> 0 then raise exception 'faults readable before discovery %', r; end if;
  perform pg_temp.pass(fc, 0.4);
  if exists (select 1 from jsonb_array_elements(public.home_flips('NO') -> 'mine') m where m ->> 'id' = fc::text and jsonb_array_length(m -> 'faults') > 0) then raise exception 'faults readable too early'; end if;
  perform pg_temp.pass(fc, 0.7);
  r := public.home_flip_finish(fc);
  if jsonb_array_length(r -> 'faults') <> 2 then raise exception 'faults not found %', r; end if;
  select sum(private.home_flip_fault_cost(design_value, u, true, null)) into extra from public.home_flips, unnest(array['damp', 'roof']) u where id = fc;
  plan := (select private.home_flip_plan(design_value, country_code, 3, 1) from public.home_flips where id = fc);
  perform pg_temp.eq((select f.spent from public.home_flips f where f.id = fc), (c ->> 'price')::numeric + (plan ->> 'total')::numeric + extra, 'what the flip cost');

  r := public.home_flips('NO');
  if jsonb_array_length(r -> 'offers') <> 1 then raise exception 'bought homes came back %', r; end if;

  insert into public.companies_public (owner_id, company_key, name, trade, city, country) values (ann, 'mine', 'Ann Pipes', 'plumber', 'oslo', 'NO');
  if jsonb_array_length(public.home_flip_contractors('NO')) <> 2 then raise exception 'contractors %', public.home_flip_contractors('NO'); end if;
  a := r -> 'offers' -> 0;
  fa := (a ->> 'id')::uuid;
  update private.home_flip_faults set faults = '{}' where flip_id = fa;
  r := public.home_flip_buy(fa);
  w0 := private.money_balance(ann);
  r := public.home_flip_start(fa, 1, ann, 'mine');
  plan := (select private.home_flip_plan(design_value, country_code, 1, private.pm_num('flip.own_labour')) from public.home_flips where id = fa);
  perform pg_temp.eq(private.money_balance(ann), w0 - (plan ->> 'total')::numeric, 'own company works without a margin');
  if exists (select 1 from public.settlements where recipient_id = ann and kind = 'home_flip_labour') then raise exception 'paid herself'; end if;
  perform public.home_flip_stop(fa);
  plan := (select private.home_flip_plan(design_value, country_code, 2, private.pm_num('flip.player_labour')) from public.home_flips where id = fa);
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (ann, 'stockLot', 9001, plan -> 'materials' -> 0 ->> 'good', 3, 300);
  w0 := private.money_balance(ann);
  perform public.home_flip_start(fa, 2, null, null, true);
  extra := round((plan -> 'materials' -> 0 ->> 'cost')::numeric * 3 / (plan -> 'materials' -> 0 ->> 'quantity')::numeric);
  plan := (select private.home_flip_plan(design_value, country_code, 2, 1) from public.home_flips where id = fa);
  perform pg_temp.eq(w0 - private.money_balance(ann), (plan ->> 'total')::numeric - extra, 'warehouse goods taken off the price');
  if exists (select 1 from public.player_holdings where owner_id = ann and kind = 'stockLot' and quantity > 0) then raise exception 'stock still there'; end if;
  if not exists (select 1 from public.settlements where recipient_id = ann and kind = 'home_flip_goods' and (meta -> 'goods' -> 0 ->> 'quantity')::int = 3) then raise exception 'phone not told'; end if;
end $$;

do $$
declare
  careful numeric; careless numeric; lazy numeric; careful_on numeric; careful_taken numeric;
  fee numeric := private.pm_num('flip.fee'); chance numeric := private.pm_num('flip.fault_chance');
begin
  perform setseed(0.42);
  create temp table rolls on commit drop as
    select d.design_value, (array[1.0, 1.15, 1.3, 1.45])[1 + floor(random() * 4)::int] as street, 20 + floor(random() * 31)::int as cond,
           array(select u from unnest(array['damp', 'wiring', 'roof']) u where random() < chance and n > 0) as faults
      from generate_series(1, 4000) n, lateral (select 2900000::numeric as design_value) d;
  create temp table outcome on commit drop as
    select street, faults, cardinality(faults) as nf,
           round(design_value * street) as ceil_value, round(round(design_value * street) * (0.5 + cond * 0.004)) as price, cond, design_value
      from rolls;
  select sum(private.home_flip_after(ceil_value, cond, 2) * (1 - fee)) / sum(cost) - 1 into careful from (
    select o.*, price + round(design_value * private.pm_num('flip.inspect')) + (private.home_flip_plan(design_value, 'NO', 2, 1) ->> 'total')::numeric
           + coalesce((select sum(private.home_flip_fault_cost(design_value, u, false, null)) from unnest(o.faults) u), 0) as cost
      from outcome o where nf <= 1) x;
  select sum(private.home_flip_after(ceil_value, cond, 3) * (1 - fee)) / sum(cost) - 1 into careless from (
    select o.*, price + (private.home_flip_plan(design_value, 'NO', 3, 1) ->> 'total')::numeric
           + coalesce((select sum(private.home_flip_fault_cost(design_value, u, true, null)) from unnest(o.faults) u), 0) as cost
      from outcome o where street = 1.0) x;
  select sum(private.home_flip_after(ceil_value, cond, 3) * (1 - fee)) / sum(cost) - 1 into lazy from (
    select o.*, price + (private.home_flip_plan(design_value, 'NO', 3, 1) ->> 'total')::numeric
           + coalesce((select sum(private.home_flip_fault_cost(design_value, u, true, null)) from unnest(o.faults) u), 0) as cost
      from outcome o) x;
  raise warning 'flip balance: well chosen % pct, full rebuild on a cheap street % pct, full rebuild anywhere % pct',
    round(careful * 100, 1), round(careless * 100, 1), round(lazy * 100, 1);
  if careful not between 0.10 and 0.20 then raise exception 'a well chosen flip earns %', careful; end if;
  if careless >= 0 or lazy >= 0 then raise exception 'a careless flip does not lose: % %', careless, lazy; end if;
end $$;
