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
create function pg_temp.mk_player(nm text, cc text default 'NO', age int default 40) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - make_interval(days => age), cc, now());
  return u;
end $$;
create temp table cast_ids (k text primary key, id uuid);
insert into cast_ids values ('a', pg_temp.mk_player('Ane Tru')), ('b', pg_temp.mk_player('Bjorn Tru')), ('c', pg_temp.mk_player('Cathy Tru', 'NO', 2));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;

do $$
declare a uuid := pg_temp.id('a'); r jsonb; lv int;
begin
  perform pg_temp.as_user(a);
  r := public.share_progress(1000, null, 100000, 99999, null);
  if (r ->> 'level')::int >= 1000 or (select level from public.profiles where id = a) > 20 then raise exception 'level must come from the server, got %', r ->> 'level'; end if;
  if (select trades_completed from public.profiles where id = a) <> 0 then raise exception 'trades are counted by the server'; end if;
  if (select game_week from public.profiles where id = a) > 1040 then raise exception 'weeks cannot jump without limit'; end if;
  if private.level_pace(a) <> private.server_level(a) then raise exception 'level gold pace must follow the server level'; end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); r jsonb;
begin
  perform pg_temp.as_user(a);
  r := public.publish_leaderboard(9900000000, 5000000000, 400);
  if (select net_worth from public.leaderboard_entries where user_id = a) <> 0 then raise exception 'board worth must be the server worth'; end if;
  perform pg_temp.set_wallet(a, 100000);
  update public.leaderboard_entries set updated_at = now() - interval '1 hour' where user_id = a;
  r := public.publish_leaderboard(1, 1, 401);
  if (select net_worth from public.leaderboard_entries where user_id = a) <> 100000 or (select trading_result from public.leaderboard_entries where user_id = a) <> 0 then raise exception 'board worth must follow the account: %', (select net_worth from public.leaderboard_entries where user_id = a); end if;
end $$;

do $$
declare a uuid := pg_temp.id('a'); r jsonb;
begin
  perform pg_temp.as_user(a);
  perform public.update_my_profile(p_country_code => 'SE');
  perform pg_temp.expect_error($q$select public.update_my_profile(p_country_code => 'DE')$q$, 'country_cooldown');
  update public.profiles set country_changed_at = now() - interval '40 days' where id = a;
  perform public.update_my_profile(p_country_code => 'DE');
  update public.profiles set country_changed_at = now() - interval '40 days' where id = a;
  perform pg_temp.fund(a, 100000);
  insert into public.player_holdings (owner_id, kind, item_id, good, quantity, value) values (a, 'stockLot', 99, 'flour', 10, 100);
  insert into public.player_market_base_prices (country_code, subject, price) values ('DE', 'good:flour', 10) on conflict (country_code, subject) do update set price = 10;
  perform public.player_market_create('goods', 'DE', 'flour', '[]', 10, 10, null, null, null);
  perform pg_temp.expect_error($q$select public.update_my_profile(p_country_code => 'FR')$q$, 'country_locked');
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); v jsonb;
begin
  update public.profiles set level = 25 where id = b;
  perform pg_temp.as_user(b);
  v := public.create_venture('own.1', 'Ghost Works', 85000000, 'NOK');
  if (v ->> 'value')::numeric <> 0 then raise exception 'a venture of an unbacked company must be worth nothing, got %', v ->> 'value'; end if;
  perform pg_temp.fund(b, 100000);
  perform public.create_venture('own.2', 'Two', 1000, 'NOK');
  perform public.create_venture('own.3', 'Three', 1000, 'NOK');
  perform pg_temp.expect_error($q$select public.create_venture('own.4', 'Four', 1000, 'NOK')$q$, 'too_many_ventures');
end $$;

do $$
declare a uuid := pg_temp.id('a'); b uuid := pg_temp.id('b'); c uuid := pg_temp.id('c'); vid uuid; inv uuid; before_a numeric; before_c numeric;
begin
  perform pg_temp.fund(a, 5000000);
  insert into public.friendships (requester_id, addressee_id, status) values (a, c, 'accepted');
  update public.profiles set level = 25 where id in (a, c);
  perform pg_temp.as_user(a);
  vid := (public.create_venture('own.9', 'Ane Works', 1000000, 'NOK') ->> 'id')::uuid;
  update public.ventures set value = 1000000 where id = vid;
  inv := (public.invite_venture_partner(vid, c, 30, round(private.jv_fair_price(1000000, 30), 2)) ->> 'id')::uuid;
  perform pg_temp.as_user(c);
  perform pg_temp.set_wallet(c, 10000);
  perform pg_temp.expect_error(format('select public.reply_to_venture_offer(%L, true, ''NOK'')', inv), 'insufficient_funds');
  if exists (select 1 from public.venture_partners where venture_id = vid and member_id = c) then raise exception 'a partner joined without paying'; end if;
  perform pg_temp.fund(c, 5000000);
  before_a := private.money_balance(a);
  perform public.reply_to_venture_offer(inv, true, 'NOK');
  if private.money_balance(a) <> before_a then raise exception 'capital goes to the company, not to the chair wallet'; end if;
  if (select amount from public.settlements where recipient_id = a and kind = 'venture_capital' and ref = vid::text) <> round(private.jv_fair_price(1000000, 30), 2) then
    raise exception 'the chair game must be told what the partner paid';
  end if;
  perform pg_temp.as_user(a);
  update public.ventures set dividend_policy = 'low' where id = vid;
  perform pg_temp.set_wallet(a, 0);
  perform pg_temp.expect_error(format('select public.pay_venture_dividend(%L, 1000, %L)', vid, 'div-ref-1'), 'insufficient_funds');
  if exists (select 1 from public.venture_payouts where venture_id = vid) then raise exception 'a dividend was recorded without funds'; end if;
end $$;

do $$
declare c uuid := pg_temp.id('c'); lid uuid; offer uuid; stored numeric;
begin
  perform pg_temp.set_wallet(c, 100000);
  perform pg_temp.as_user(c);
  perform public.report_company_cash(1000000000000);
  if exists (select 1 from public.company_offers where buyer_id = c and buyer_cash > 100000 / private.market_fx('NOK') + 1) then raise exception 'reported cash was believed'; end if;
  if private.cash_ceiling(c, 'NOK') <> 100000 then raise exception 'ceiling must be the wallet, got %', private.cash_ceiling(c, 'NOK'); end if;
end $$;
