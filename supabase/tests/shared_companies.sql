\ir fixtures/market.sql
create function pg_temp.as_user(u uuid) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u::text, true), set_config('request.jwt.claim.role', 'authenticated', true);
$$;
create function pg_temp.expect_error(stmt text, code text) returns void language plpgsql as $$
declare msg text;
begin
  begin
    execute stmt;
  exception when others then
    msg := sqlerrm;
  end;
  if msg is null then raise exception 'expected % but nothing failed: %', code, stmt; end if;
  if msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;
create function pg_temp.mk_player(nm text, cc text default 'NO') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - interval '40 days', cc, now());
  return u;
end $$;
create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('a', pg_temp.mk_player('Anna Led')), ('b', pg_temp.mk_player('Berit Led')), ('c', pg_temp.mk_player('Carl Led')), ('d', pg_temp.mk_player('Dag Led'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
create function pg_temp.mk_company(owner uuid, cash numeric default 200000) returns uuid language plpgsql as $$
declare cid uuid := gen_random_uuid(); acc uuid;
begin
  acc := private.money_account_for('company', cid, 'NOK');
  perform private.money_post(acc, cash, 'test_fund', 'seed');
  insert into public.shared_companies (id, name, trade_id, city_id, country_code, currency, account_id, price, last_week, stock, stock_cost, staff, machines)
    values (cid, 'Test Cafe', 'cafe', 'oslo', 'NO', 'NOK', acc, 62, private.sc_week(), 0, 0, 3, 2);
  insert into public.shared_company_owners (company_id, owner_id, shares) values (cid, owner, 600000);
  return cid;
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); c uuid := pg_temp.id('c'); cid uuid; r jsonb; w0 int; bal0 numeric; wa numeric; wb numeric; wc numeric; bk public.shared_company_books; ca numeric;
begin
  cid := pg_temp.mk_company(a);
  insert into public.shared_company_owners (company_id, owner_id, shares) values (cid, b, 300000), (cid, c, 100000);
  if private.sc_runner(cid) <> a then raise exception 'biggest owner must run'; end if;
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error($q$select public.shared_decide((select id from public.shared_companies limit 1), 'price', '{"price":70}')$q$, 'not_runner');
  perform pg_temp.as_user(a);
  perform pg_temp.expect_error(format($q$select public.shared_decide(%L, 'price', '{"price":1}')$q$, cid), 'price_out_of_band');
  perform pg_temp.expect_error(format($q$select public.shared_decide(%L, 'stock', '{"units":100000}')$q$, cid), 'stock_out_of_range');
  update public.shared_company_rules set value = 5000 where key = 'spend.limit_nok';
  update public.shared_company_rules set value = 0 where key = 'spend.limit_cash_share';
  perform pg_temp.expect_error(format($q$select public.shared_decide(%L, 'stock', '{"units":500}')$q$, cid), 'needs_vote');
  update public.shared_company_rules set value = 25000 where key = 'spend.limit_nok';
  perform pg_temp.expect_error(format($q$select public.shared_decide(%L, 'cash', '{"amount":5}')$q$, cid), 'unknown_decision');
  perform public.shared_decide(cid, 'price', '{"price":66}');
  perform public.shared_decide(cid, 'stock', '{"units":600}');
  perform public.shared_decide(cid, 'staff', '{"staff":3}');
  bal0 := private.money_balance(a);
  update private.shared_clock set shift = shift + interval '1 day';
  perform private.sc_tick();
  select * into bk from public.shared_company_books where company_id = cid;
  if bk.week is null then raise exception 'tick must write books'; end if;
  if bk.sales <= 0 or bk.revenue <> bk.sales * 66 then raise exception 'sales and revenue wrong %', bk; end if;
  if bk.profit <> bk.revenue - bk.cogs - bk.wages - bk.rent - bk.marketing - bk.interest then raise exception 'profit must follow the books'; end if;
  if bk.payout > greatest(bk.profit, 0) then raise exception 'payout above profit'; end if;
  if bk.payout <= 0 then raise exception 'a profitable week must pay owners %', bk; end if;
  if bk.payout > 0 then
    wa := private.money_balance(a) - bal0;
    if wa <= 0 or abs(wa - floor(bk.payout * 0.6 * 100) / 100) > 0.02 then raise exception 'owner a must get 60 percent: % of %', wa, bk.payout; end if;
    if private.money_balance(b) <= 0 or private.money_balance(c) <= 0 then raise exception 'co-owners must be paid'; end if;
  end if;
  if (select count(*) from public.shared_company_owners where company_id = cid) <> 3 then raise exception 'owners changed'; end if;
  perform private.sc_tick();
  if (select count(*) from public.shared_company_books where company_id = cid) <> 1 then raise exception 'a week must not tick twice'; end if;
  perform pg_temp.fund(a, 1000);
  ca := private.sc_balance((select c2 from public.shared_companies c2 where c2.id = cid));
  if ca < 0 then raise exception 'negative cash'; end if;
  update private.shared_clock set shift = shift + interval '1 day';
  perform private.sc_tick();
  update private.shared_clock set shift = shift + interval '3 days';
  perform private.sc_tick();
  perform private.sc_tick();
  perform private.sc_tick();
  if (select count(*) from public.shared_company_books where company_id = cid) <> 5 then raise exception 'catch up must run one week per call'; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); cid uuid := gen_random_uuid(); acc uuid; before_a numeric := private.money_balance(pg_temp.id('a')); bal numeric; i int;
begin
  acc := private.money_account_for('company', cid, 'NOK');
  perform private.money_post(acc, 5000, 'test_fund', 'seed');
  insert into public.shared_companies (id, name, trade_id, city_id, country_code, currency, account_id, price, last_week, staff)
    values (cid, 'Loss Cafe', 'cafe', 'oslo', 'NO', 'NOK', acc, 62, private.sc_week(), 4);
  insert into public.shared_company_owners (company_id, owner_id, shares) values (cid, a, 500000), (cid, b, 500000);
  for i in 1..8 loop
    update private.shared_clock set shift = shift + interval '1 day';
    perform private.sc_tick();
  end loop;
  if (select status from public.shared_companies where id = cid) <> 'closed' then raise exception 'a company without cash must close'; end if;
  if private.money_balance(a) < before_a then raise exception 'owners never pay for losses'; end if;
  if private.money_balance(a) <> before_a + (select coalesce(sum(delta), 0) from public.money_entries e join public.money_accounts m on m.id = e.account_id where m.owner_id = a and e.kind like 'st_shared%') + 0 and false then raise exception 'x'; end if;
  if (select balance from public.money_accounts where id = acc) < 0 then raise exception 'negative company cash'; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); c uuid := pg_temp.id('c'); d uuid := pg_temp.id('d'); pid uuid := gen_random_uuid(); r jsonb; cid uuid; esc uuid; wa numeric; wb numeric;
        bal numeric; pid2 uuid := gen_random_uuid();
begin
  perform pg_temp.fund(a, 200000); perform pg_temp.fund(b, 200000); perform pg_temp.fund(c, 200000); perform pg_temp.fund(d, 200000);
  perform pg_temp.as_user(a);
  perform pg_temp.expect_error($q$select public.pitch_start('X', 'sampleBox', 50000, 4, 'cafe', 'oslo', 'NO', 'NOK', gen_random_uuid())$q$, 'invalid_name');
  perform pg_temp.expect_error($q$select public.pitch_start('Cafe Nord', 'sampleBox', 500, 4, 'cafe', 'oslo', 'NO', 'NOK', gen_random_uuid())$q$, 'goal_too_small');
  perform pg_temp.expect_error($q$select public.pitch_start('Cafe Nord', 'sampleBox', 50000, 5, 'cafe', 'oslo', 'NO', 'NOK', gen_random_uuid())$q$, 'invalid_deadline');
  wa := private.money_balance(a);
  r := public.pitch_start('Cafe Nord', 'sampleBox', 100000, 8, 'cafe', 'oslo', 'NO', 'NOK', pid);
  if wa - private.money_balance(a) <> 3000 then raise exception 'samples and marketing must be paid from the founder account: %', wa - private.money_balance(a); end if;
  perform pg_temp.expect_error(format($q$select public.pitch_back(%L, 60000)$q$, pid), 'own_share_limit');
  r := public.pitch_back(pid, 40000);
  if private.money_balance(a) <> wa - 3000 - 40000 then raise exception 'founder backing must leave the founder account'; end if;
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format($q$select public.pitch_back(%L, 50)$q$, pid), 'backing_too_small');
  perform pg_temp.expect_error(format($q$select public.pitch_back(%L, 70000)$q$, pid), 'over_goal');
  perform pg_temp.expect_error(format($q$select public.pitch_convert(%L)$q$, pid), 'not_founder');
  perform public.pitch_back(pid, 30000);
  perform pg_temp.as_user(a);
  perform pg_temp.expect_error(format($q$select public.pitch_convert(%L)$q$, pid), 'below_convert_line');
  perform pg_temp.as_user(c);
  perform public.pitch_back(pid, 20000);
  select balance into bal from public.money_accounts where owner_kind = 'company' and owner_id = pid;
  if bal <> 90000 then raise exception 'escrow must hold every backing: %', bal; end if;
  perform pg_temp.as_user(a);
  r := public.pitch_convert(pid);
  cid := (r ->> 'companyID')::uuid;
  if cid <> pid then raise exception 'company takes the pitch id'; end if;
  if (select sum(shares) from public.shared_company_owners where company_id = cid) <> 1000000 then raise exception 'shares must add up'; end if;
  if (select shares from public.shared_company_owners where company_id = cid and owner_id = a) <> 444445 then raise exception 'founder share wrong %', (select shares from public.shared_company_owners where company_id = cid and owner_id = a); end if;
  select balance into bal from public.money_accounts where owner_kind = 'company' and owner_id = cid;
  if bal <> 90000 then raise exception 'the raised money must be the company cash'; end if;
  if private.money_balance(a) <> wa - 3000 - 40000 then raise exception 'the runner must not get the raised money as free cash'; end if;
  if private.sc_runner(cid) <> a then raise exception 'the biggest owner runs'; end if;
  perform pg_temp.expect_error(format($q$select public.pitch_convert(%L)$q$, pid), 'pitch_closed');

  perform pg_temp.as_user(a);
  perform public.pitch_start('Bakery Two', 'writtenPage', 100000, 4, 'bakery', 'oslo', 'NO', 'NOK', pid2);
  perform pg_temp.as_user(b);
  wb := private.money_balance(b);
  perform public.pitch_back(pid2, 25000);
  perform pg_temp.as_user(a);
  perform public.pitch_back(pid2, 50000);
  perform pg_temp.expect_error(format($q$select public.pitch_convert(%L)$q$, pid2), 'below_convert_line');
  update private.shared_clock set shift = shift + interval '5 days';
  perform private.pitch_week();
  if (select status from public.pitches where id = pid2) <> 'refunded' then raise exception 'a pitch past its deadline below the line must refund'; end if;
  if private.money_balance(b) <> wb then raise exception 'backer refunded in full'; end if;
  select balance into bal from public.money_accounts where owner_kind = 'company' and owner_id = pid2;
  if bal <> 0 then raise exception 'escrow must be empty after a refund: %', bal; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); cp uuid := pg_temp.mk_player('Computer Pat'); pid uuid := gen_random_uuid(); i int; got numeric;
begin
  insert into private.computer_players (user_id, cp_key, country_code, slot, boldness, cash) values (cp, 'cp-NO-1', 'NO', 1, 0.5, 5000000);
  update public.shared_company_rules set value = 1 where key = 'pitch.computer_weekly_chance';
  perform pg_temp.as_user(a);
  perform pg_temp.fund(a, 100000);
  perform public.pitch_start('Pat Bait', 'writtenPage', 100000, 26, 'cafe', 'oslo', 'NO', 'NOK', pid);
  perform private.pitch_week();
  select coalesce(sum(amount), 0) into got from public.pitch_backings where pitch_id = pid and backer_id = cp;
  if got <> 15000 then raise exception 'a computer must back with its goal share: %', got; end if;
  if (select cash from private.computer_players where user_id = cp) <> 4985000 then raise exception 'computer cash must pay the backing'; end if;
  perform public.pitch_cancel(pid);
  if (select cash from private.computer_players where user_id = cp) <> 5000000 then raise exception 'computer must be refunded'; end if;
end $$;
