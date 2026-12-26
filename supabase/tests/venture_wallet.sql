create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.mk_player(nm text, cc text) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at, level)
    values (u, nm, true, now() - interval '60 days', cc, now(), 40);
  return u;
end $$;
create function pg_temp.sync(u uuid, cash numeric, cur text, wk int, held text default '[]', extra jsonb default '{}') returns jsonb language plpgsql as $$
begin
  perform pg_temp.as_user(u);
  return public.sync_player_account(jsonb_build_object('currency', cur, 'cash', cash, 'netWorth', cash, 'gameWeek', wk, 'graceWeek', 0) || extra, held::jsonb);
end $$;
create temp table mb (k text primary key, id uuid);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from mb where k = $1 $$;
create function pg_temp.eq(got numeric, want numeric, what text) returns void language plpgsql as $$
begin
  if got is distinct from want then raise exception '%: got %, want %', what, got, want; end if;
end $$;
insert into mb values ('chair', pg_temp.mk_player('Cora Kent', 'UK')), ('part', pg_temp.mk_player('Pia Kent', 'UK'));
select pg_temp.sync(id, 148987.34, 'GBP', 1) from mb;
update public.money_accounts set balance = 1000000 where owner_kind = 'player';
update public.player_accounts set base_cash = 1000000;
update public.profiles set level = 40;
create temp table vid (id uuid);
with v as (insert into public.ventures (chair_id, company_key, name, currency, value, dividend_policy) values (pg_temp.id('chair'), 'own.1', 'Kent Co', 'GBP', 50000, 'mid') returning id)
insert into vid select id from v;
insert into public.venture_partners (venture_id, member_id, shares) select v.id, pg_temp.id('chair'), v.total_shares from public.ventures v join vid using (id);

do $$
declare c uuid := pg_temp.id('chair'); p uuid := pg_temp.id('part'); v public.ventures; o public.venture_buybacks; held int; total int; pounds numeric := 13.5443038; wp numeric; wc numeric; paid numeric;
begin
  select * into v from public.ventures where id = (select id from vid);
  perform private.jv_join(v, p, 20, 1000);
  perform pg_temp.eq(private.money_balance(p), 1000000 - round(1000 * pounds, 2), 'a partner pays the price in pounds');
  perform pg_temp.eq(private.money_balance(c), 1000000, 'capital goes to the company, not to the founder');
  wp := private.money_balance(p);
  select shares into held from public.venture_partners where venture_id = v.id and member_id = p;
  total := private.jv_total_shares(v.id);
  update public.profiles set level = 40;
  perform pg_temp.as_user(c);
  paid := public.pay_venture_dividend(v.id, 500, 'q1');
  perform pg_temp.eq(private.money_balance(p), wp + floor(round(round(500.0 * held / total, 2) * pounds, 2) * 100) / 100, 'a partner gets the dividend in pounds');
  perform pg_temp.eq(private.money_balance(c), 1000000 - round(round(round(500.0 * held / total, 2) * pounds, 2), 2), 'the dividend is taken from the founder account');
  wc := private.money_balance(c);
  wp := private.money_balance(p);
  insert into public.venture_buybacks (venture_id, buyer_id, seller_id, shares, price, fair, proposed_by, status, expires_at)
    values (v.id, c, p, held, 2000, 2000, c, 'pending', now() + interval '1 day') returning * into o;
  perform private.jv_buyback_settle(o);
  perform pg_temp.eq(private.money_balance(p), wp + round(2000 * pounds, 2), 'the seller gets the price in pounds');
  perform pg_temp.eq(private.money_balance(c), wc - round(2000 * pounds, 2), 'the founder is charged the price');
  wc := private.money_balance(c);
  perform pg_temp.eq((pg_temp.sync(c, 1000000, 'GBP', 2) ->> 'cash')::numeric, wc, 'and the report does not take it again');
end $$;
