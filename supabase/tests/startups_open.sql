-- Startups funded by players: a player opens one, another backs it into escrow, the founder's milestone releases it, a failed
-- startup gives the escrow back, shares resell only near their value, repeated calls never charge twice, only signed-in
-- players get in, and the world's founders and backers read like players and never fund a real player's stage alone.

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
  if msg <> code and msg not like code || '%' then raise exception 'expected % but got "%": %', code, msg, stmt; end if;
end $$;

create function pg_temp.mk_player(nm text, cc text, age interval default interval '40 days') returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - age, cc, now());
  return u;
end $$;

create temp table cs_cast (k text primary key, id uuid);
insert into cs_cast values ('founder', pg_temp.mk_player('Frida Founder', 'NO')), ('investor', pg_temp.mk_player('Ivar Investor', 'NO')),
                           ('buyer', pg_temp.mk_player('Berit Buyer', 'NO')), ('fresh', pg_temp.mk_player('Nina Newcomer', 'NO', interval '1 day')),
                           ('twin', pg_temp.mk_player('Frida Second', 'NO'));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cs_cast where k = $1 $$;
\ir fixtures/market.sql
\ir fixtures/fund.sql
select pg_temp.fund_all();
update public.profiles set link_key = (select link_key from public.profiles where id = pg_temp.id('founder')) where id = pg_temp.id('twin');
create temp table cs_ids (k text primary key, id uuid);
create function pg_temp.sid(k text) returns uuid language sql as $$ select id from cs_ids where k = $1 $$;
create function pg_temp.paid(k text, knd text) returns table (n int, total numeric) language sql as $$
  select count(*)::int, coalesce(sum(amount), 0) from public.settlements where recipient_id = pg_temp.id(k) and kind = knd;
$$;

-- Only signed-in players reach the calls the app uses; the world's own steps stay closed.
do $$
declare fn text;
begin
  foreach fn in array array['public.startup_market(text)', 'public.list_startup(text, text, text, text, numeric, numeric, text)',
                            'public.report_startup_progress(uuid, int, numeric, numeric)', 'public.report_startup_closed(uuid)',
                            'public.invest_in_startup(uuid, numeric, text, text)', 'public.offer_startup_shares(uuid, numeric, numeric, text)',
                            'public.cancel_startup_offer(uuid)', 'public.startup_offers_for(uuid)', 'public.buy_startup_offer(uuid, text)'] loop
    if has_function_privilege('anon', fn, 'execute') then raise exception 'anon may call %', fn; end if;
    if not has_function_privilege('authenticated', fn, 'execute') then raise exception 'a player may not call %', fn; end if;
  end loop;
  foreach fn in array array['public.list_startups()', 'public.my_startup_holdings()'] loop
    if has_function_privilege('authenticated', fn, 'execute') then raise exception '% is open to players', fn; end if;
  end loop;
  if to_regprocedure('public.invest_in_startup(uuid, numeric, text)') is not null then raise exception 'the old invest call without a reference is still there'; end if;
end $$;

do $$
begin
  set local role anon;
  perform pg_temp.expect_error($q$select public.startup_market('NOK')$q$, 'permission denied');
  perform pg_temp.expect_error($q$select public.invest_in_startup(gen_random_uuid(), 100, 'NOK', 'ref-anon-0001')$q$, 'permission denied');
  perform pg_temp.expect_error($q$select public.list_startup('own.1', 'A', 'B', '', 300000, 100000, 'NOK')$q$, 'permission denied');
  reset role;
  perform set_config('request.jwt.claim.sub', '', true);
  set local role authenticated;
  perform pg_temp.expect_error($q$select public.startup_market('NOK')$q$, 'not_signed_in');
  reset role;
end $$;

-- Opening a startup: the plan is checked, the entry cost leaves once, and asking again returns the same startup.
do $$
declare a jsonb; b jsonb; p record;
begin
  perform pg_temp.as_user(pg_temp.id('fresh'));
  perform pg_temp.expect_error($q$select public.list_startup('own.9', 'Too Soon', 'SaaS', '', 3000000, 1000000, 'NOK')$q$, 'new_account');
  perform pg_temp.as_user(pg_temp.id('founder'));
  perform pg_temp.expect_error($q$select public.list_startup('own.5', 'Thin Plan', 'SaaS', '', 3000000, 900000, 'NOK')$q$, 'invalid_plan');
  perform pg_temp.expect_error($q$select public.list_startup('own.5', 'Huge Plan', 'SaaS', '', 9000000000, 3000000000, 'NOK')$q$, 'invalid_plan');
  perform pg_temp.expect_error($q$select public.list_startup('their.5', 'Not Mine', 'SaaS', '', 3000000, 1000000, 'NOK')$q$, 'invalid_listing');
  a := public.list_startup('own.5', 'Fjordly', 'SaaS / Software', 'Booking for small salons.', 3000000, 1000000, 'NOK');
  b := public.list_startup('own.5', 'Fjordly', 'SaaS / Software', 'Booking for small salons.', 3000000, 1000000, 'NOK');
  if a ->> 'id' <> b ->> 'id' then raise exception 'listing again opened a second startup'; end if;
  if (a ->> 'mine')::boolean is not true or a ->> 'companyKey' <> 'own.5' then raise exception 'the founder does not see their own company: %', a; end if;
  select * into p from pg_temp.paid('founder', 'startup_entry_fee');
  if p.n <> 1 or p.total <> -1200000 then raise exception 'entry cost charged % times, %', p.n, p.total; end if;
  insert into cs_ids values ('s1', (a ->> 'id')::uuid);
  insert into cs_ids values ('s2', (public.list_startup('own.6', 'Harborio', 'E-commerce', '', 3000000, 1000000, 'NOK') ->> 'id')::uuid);
end $$;

-- Backing a startup: the money waits in escrow, a repeated call with the same reference is not charged again, and the
-- founder's own other account, an amount past the cap and one below the smallest ticket are refused.
do $$
declare r1 jsonb; r2 jsonb; p record; seen jsonb; line jsonb;
begin
  perform pg_temp.as_user(pg_temp.id('investor'));
  r1 := public.invest_in_startup(pg_temp.sid('s1'), 200000, 'NOK', 'inv-ref-000001');
  r2 := public.invest_in_startup(pg_temp.sid('s1'), 200000, 'NOK', 'inv-ref-000001');
  if (r2 ->> 'repeated')::boolean is not true then raise exception 'a repeated call was not recognised: %', r2; end if;
  select * into p from pg_temp.paid('investor', 'startup_investment');
  if p.n <> 1 or p.total <> -200000 then raise exception 'the investment was charged % times, %', p.n, p.total; end if;
  if abs((r1 ->> 'percent')::numeric - 200000 / (3000000 * 1.25 / 100)) > 1e-6 then raise exception 'the share price does not follow the game rule: %', r1; end if;
  if (select escrow from (select sum(amount) as escrow from public.startup_investments where startup_id = pg_temp.sid('s1') and not released and not refunded) x) <> 200000 then
    raise exception 'the money is not held in escrow';
  end if;
  perform pg_temp.expect_error(format('select public.invest_in_startup(%L, 300000, ''NOK'', ''inv-ref-000002'')', pg_temp.sid('s1')), 'investor_cap');
  perform pg_temp.expect_error(format('select public.invest_in_startup(%L, 100, ''NOK'', ''inv-ref-000003'')', pg_temp.sid('s1')), 'ticket_too_small');
  perform pg_temp.expect_error(format('select public.invest_in_startup(%L, 50000, ''EUR'', ''inv-ref-000004'')', pg_temp.sid('s1')), 'currency_mismatch');
  perform pg_temp.expect_error(format('select public.invest_in_startup(%L, 50000, ''NOK'', ''x'')', pg_temp.sid('s1')), 'invalid_request');
  perform pg_temp.as_user(pg_temp.id('twin'));
  perform pg_temp.expect_error(format('select public.invest_in_startup(%L, 50000, ''NOK'', ''twin-ref-0001'')', pg_temp.sid('s1')), 'linked_to_founder');
  perform pg_temp.as_user(pg_temp.id('investor'));
  perform public.invest_in_startup(pg_temp.sid('s2'), 150000, 'NOK', 'inv-ref-000010');
  seen := public.startup_market('NOK');
  select x into line from jsonb_array_elements(seen -> 'startups') x where x ->> 'id' = pg_temp.sid('s1')::text;
  if line is null or not exists (select 1 from jsonb_array_elements(line -> 'lines') l where (l ->> 'mine')::boolean and (l ->> 'amount')::numeric = 200000) then
    raise exception 'the investor does not see their own money in the startup: %', line;
  end if;
  if line ? 'companyKey' and line ->> 'companyKey' is not null then raise exception 'another player sees the founder''s company key'; end if;
  if (seen ->> 'accountWeeks')::int < 39 then raise exception 'the account age is not the real one: %', seen ->> 'accountWeeks'; end if;
end $$;

-- A milestone releases the stage once, no sooner than two days after the stage opened.
do $$
declare p record;
begin
  perform pg_temp.as_user(pg_temp.id('founder'));
  perform public.report_startup_progress(pg_temp.sid('s1'), 1, 1000000, 0);
  if exists (select 1 from public.settlements where kind = 'startup_release') then raise exception 'a stage was released too soon'; end if;
  update public.startups set stage_opened_at = now() - interval '3 days' where id = pg_temp.sid('s1');
  perform pg_temp.expect_error(format('select public.report_startup_progress(%L, 1, 1000000, 0)', pg_temp.sid('s1')), 'awaiting_backers');
  perform pg_temp.as_user(pg_temp.id('investor'));
  perform public.vote_startup_milestone(pg_temp.sid('s1'), false);
  perform pg_temp.as_user(pg_temp.id('founder'));
  perform pg_temp.expect_error(format('select public.report_startup_progress(%L, 1, 1000000, 0)', pg_temp.sid('s1')), 'awaiting_backers');
  perform pg_temp.as_user(pg_temp.id('investor'));
  perform public.vote_startup_milestone(pg_temp.sid('s1'), true);
  perform pg_temp.as_user(pg_temp.id('founder'));
  perform public.report_startup_progress(pg_temp.sid('s1'), 1, 1000000, 0);
  perform public.report_startup_progress(pg_temp.sid('s1'), 1, 1000000, 0);
  select * into p from pg_temp.paid('founder', 'startup_release');
  if p.n <> 1 or p.total <> 200000 then raise exception 'release paid % times, %', p.n, p.total; end if;
  if (select meta ->> 'companyKey' from public.settlements where kind = 'startup_release') <> 'own.5' then raise exception 'the release does not name the company'; end if;
  if (select milestones from public.startups where id = pg_temp.sid('s1')) <> 1 then raise exception 'the milestone did not move'; end if;
end $$;

-- A startup that fails gives back what still waits in escrow; what was released stays with the startup.
do $$
declare p record;
begin
  perform pg_temp.as_user(pg_temp.id('investor'));
  perform public.invest_in_startup(pg_temp.sid('s1'), 100000, 'NOK', 'inv-ref-000020');
  perform pg_temp.as_user(pg_temp.id('founder'));
  perform public.report_startup_closed(pg_temp.sid('s1'));
  perform public.report_startup_closed(pg_temp.sid('s1'));
  select * into p from pg_temp.paid('investor', 'startup_refund');
  if p.n <> 1 or p.total <> 100000 then raise exception 'refund paid % times, %', p.n, p.total; end if;
  perform pg_temp.as_user(pg_temp.id('investor'));
  perform pg_temp.expect_error(format('select public.invest_in_startup(%L, 50000, ''NOK'', ''inv-ref-000021'')', pg_temp.sid('s1')), 'not_open');
end $$;

-- Reselling: locked at first, only inside the band around the value, one offer per reference, and a buyer pays once.
do $$
declare o1 uuid; o2 uuid; fair numeric; r jsonb; p record; q record;
begin
  update public.startups set assets = 2000000 where id = pg_temp.sid('s2');
  perform pg_temp.as_user(pg_temp.id('investor'));
  perform pg_temp.expect_error(format('select public.offer_startup_shares(%L, 1, 20000, ''off-ref-0001'')', pg_temp.sid('s2')), 'locked');
  update public.startup_holdings set bought_at = now() - interval '13 days' where startup_id = pg_temp.sid('s2') and owner_id = pg_temp.id('investor');
  fair := 2000000 * 2 / 100;
  perform pg_temp.expect_error(format('select public.offer_startup_shares(%L, 2, %s, ''off-ref-0002'')', pg_temp.sid('s2'), fair * 2), 'outside_band');
  perform pg_temp.expect_error(format('select public.offer_startup_shares(%L, 2, %s, ''off-ref-0003'')', pg_temp.sid('s2'), fair * 0.5), 'outside_band');
  perform pg_temp.expect_error(format('select public.offer_startup_shares(%L, 99, %s, ''off-ref-0004'')', pg_temp.sid('s2'), fair), 'too_many');
  o1 := public.offer_startup_shares(pg_temp.sid('s2'), 2, fair * 1.05, 'off-ref-0005');
  o2 := public.offer_startup_shares(pg_temp.sid('s2'), 2, fair * 1.05, 'off-ref-0005');
  if o1 <> o2 then raise exception 'a repeated offer made another one'; end if;
  perform pg_temp.as_user(pg_temp.id('founder'));
  perform pg_temp.expect_error(format('select public.buy_startup_offer(%L, ''NOK'')', o1), 'linked_to_founder');
  perform pg_temp.as_user(pg_temp.id('buyer'));
  if jsonb_array_length(public.startup_offers_for(pg_temp.sid('s2'))) <> 1 then raise exception 'the buyer does not see the offer'; end if;
  r := public.buy_startup_offer(o1, 'NOK');
  perform public.buy_startup_offer(o1, 'NOK');
  select * into p from pg_temp.paid('buyer', 'startup_share_purchase');
  select * into q from pg_temp.paid('investor', 'startup_share_sale');
  if p.n <> 1 or p.total <> -round(fair * 1.05 * 1.02, 2) then raise exception 'the buyer paid % times, %', p.n, p.total; end if;
  if q.n <> 1 or q.total <= 0 or q.total > fair * 1.05 then raise exception 'the seller was paid % times, %', q.n, q.total; end if;
  if (select percent from public.startup_holdings where startup_id = pg_temp.sid('s2') and owner_id = pg_temp.id('buyer')) <> 2 then raise exception 'the shares did not move'; end if;
end $$;

-- The world keeps eight to fourteen startups raising in a currency players use. Their founders read like players.
do $$
declare m jsonb; row jsonb; n int; made int;
begin
  delete from public.world_flags where key = 'fakes_removed';
  made := private.cs_fill_open('NOK');
  select count(*) into n from public.startups where currency = 'NOK' and status in ('raising', 'live') and milestones < 3;
  if n < 8 or n > 14 then raise exception '% startups raising after the fill', n; end if;
  if private.cs_fill_open('NOK') <> 0 then raise exception 'a second fill opened more'; end if;
  perform pg_temp.as_user(pg_temp.id('buyer'));
  m := public.startup_market('NOK');
  for row in select x from jsonb_array_elements(m -> 'startups') x where (x ->> 'founderID')::uuid not in (select id from cs_cast) loop
    if coalesce(row ->> 'founderName', '') = '' or coalesce(row ->> 'name', '') = '' or coalesce(row ->> 'pitch', '') = '' or row ->> 'currency' <> 'NOK' then
      raise exception 'a startup of the world does not read as a player''s: %', row;
    end if;
    if row ? 'isBot' or row ? 'bot' or row ? 'fake' then raise exception 'a startup is marked as run by the world: %', row; end if;
    if not exists (select 1 from public.companies_public c where c.owner_id = (row ->> 'founderID')::uuid) then raise exception 'a founder of the world has no company: %', row ->> 'founderName'; end if;
  end loop;
  if exists (select 1 from public.settlements s join public.profiles p on p.id = s.recipient_id where p.is_bot) then raise exception 'the world was paid money'; end if;
  if (select count(*) from public.startups where currency <> 'NOK' and founder_id not in (select id from cs_cast)) <> 0 then raise exception 'startups opened in a currency nobody uses'; end if;
end $$;

-- Backers of the world fund a real player's stage at a pace, one ticket a run, and never more than their share of it.
do $$
declare s public.startups; target numeric; bots numeric; before int; after int; k int;
begin
  perform pg_temp.as_user(pg_temp.id('founder'));
  insert into cs_ids values ('s3', (public.list_startup('own.7', 'Ladeio', 'EdTech', '', 6000000, 2000000, 'NOK') ->> 'id')::uuid);
  select * into s from public.startups where id = pg_temp.sid('s3');
  target := private.cs_stage_target(s, 0);
  select count(*) into before from public.startup_investments where startup_id = s.id;
  perform private.cs_tick();
  select count(*) into after from public.startup_investments where startup_id = s.id;
  if after - before > 1 then raise exception 'one run added % tickets', after - before; end if;
  for k in 1..60 loop perform private.cs_bot_invest(s, 'test' || k); end loop;
  select coalesce(sum(i.amount), 0) into bots from public.startup_investments i join public.profiles p on p.id = i.investor_id
   where i.startup_id = s.id and i.stage = 0 and p.is_bot and not i.refunded;
  if bots > target * 0.6 + 0.01 then raise exception 'the world funded % of a stage of %', bots, target; end if;
  if bots < target * 0.3 then raise exception 'the world barely funded the stage: % of %', bots, target; end if;
  if private.cs_raised(s.id, 0) >= target then raise exception 'the world filled the stage alone'; end if;
  if exists (select 1 from public.startup_investments i join public.profiles p on p.id = i.investor_id where i.startup_id = s.id and private.linked(p.id, s.founder_id)) then
    raise exception 'a backer of the world is linked to the founder';
  end if;
  -- The real founder's milestone releases the world's money too, as a settlement to the founder.
  update public.startups set stage_opened_at = now() - interval '3 days' where id = s.id;
  perform public.report_startup_progress(s.id, 1, 2000000, 0);
  if (select coalesce(sum(amount), 0) from public.settlements where recipient_id = pg_temp.id('founder') and kind = 'startup_release' and ref like s.id::text || '%') <> bots then
    raise exception 'the release does not carry the world''s money';
  end if;
end $$;

-- An offer near the value from a real player is taken by a buyer of the world within a few runs, and the seller is paid once.
do $$
declare o uuid; k int; p record;
begin
  update public.startup_holdings set bought_at = now() - interval '13 days' where startup_id = pg_temp.sid('s2') and owner_id = pg_temp.id('buyer');
  perform pg_temp.as_user(pg_temp.id('buyer'));
  o := public.offer_startup_shares(pg_temp.sid('s2'), 1, 2000000 / 100.0, 'off-ref-0100');
  update public.startup_offers set created_at = now() - interval '2 days' where id = o;
  for k in 1..12 loop
    exit when (select status from public.startup_offers where id = o) = 'sold';
    update public.startup_offers set created_at = created_at - interval '1 day' where id = o;
    perform private.cs_tick();
    -- The run's roll is per day; a later day is stood in for by moving the offer, so its id-and-day hash changes.
    update public.startup_offers set id = gen_random_uuid() where id = o and status = 'open' returning id into o;
  end loop;
  if (select status from public.startup_offers where id = o) <> 'sold' then raise exception 'nobody bought a fairly priced offer'; end if;
  select * into p from pg_temp.paid('buyer', 'startup_share_sale');
  if p.n <> 1 then raise exception 'the seller was paid % times', p.n; end if;
end $$;

-- Once the world's players are removed, their startups close and give real backers their escrow back.
do $$
declare s uuid; inv numeric;
begin
  select st.id into s from public.startups st join public.profiles p on p.id = st.founder_id where p.is_bot and st.status in ('raising', 'live') and st.milestones < 3 limit 1;
  perform pg_temp.as_user(pg_temp.id('investor'));
  inv := round(private.cs_stage_target((select x from public.startups x where x.id = s), (select milestones from public.startups where id = s)) * 0.05, -2);
  perform public.invest_in_startup(s, inv, 'NOK', 'inv-ref-000300');
  insert into public.world_flags (key, value) values ('fakes_removed', 'true'::jsonb) on conflict (key) do update set value = 'true'::jsonb;
  perform private.cs_tick();
  if exists (select 1 from public.startups st join public.profiles p on p.id = st.founder_id where p.is_bot and st.status in ('raising', 'live')) then
    raise exception 'startups of the world stay open after the removal';
  end if;
  if not exists (select 1 from public.settlements where recipient_id = pg_temp.id('investor') and kind = 'startup_refund' and ref = s::text and amount = inv) then
    raise exception 'the escrow in a startup of the world was not returned';
  end if;
  if private.cs_fill_open('NOK') <> 0 then raise exception 'the world opened startups after the removal'; end if;
end $$;
