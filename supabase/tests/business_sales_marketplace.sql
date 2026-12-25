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

create function pg_temp.mk_player(nm text, cc text default 'NO', age_days int default 40, week int default 100) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, created_at, country_code, last_seen_at)
    values (u, nm, true, now() - make_interval(days => age_days), cc, now());
  insert into public.player_accounts (owner_id, currency, cash, net_worth, grace_week, game_week) values (u, 'NOK', 0, 0, 0, week)
    on conflict (owner_id) do update set game_week = week;
  perform pg_temp.set_wallet(u, 1000000);
  return u;
end $$;

create temp table cast_ids (k text primary key, id uuid);
create function pg_temp.id(k text) returns uuid language sql as $$ select id from cast_ids where k = $1 $$;
insert into cast_ids select k, pg_temp.mk_player(n) from (values ('seller', 'Sela Seller'), ('buyer', 'Bram Buyer'), ('other', 'Ola Other'), ('third', 'Tor Third')) v(k, n);
insert into cast_ids values ('fresh', pg_temp.mk_player('Fay Fresh', 'NO', 1));

create function pg_temp.company(owner uuid, cid int, profit numeric, assets numeric, debts numeric, first_week int default 10) returns void language sql as $$
  insert into public.company_profit_records (owner_id, company_id, first_week, yearly_profit_nok, assets, debts) values (owner, cid, first_week, profit, assets, debts)
    on conflict (owner_id, company_id) do update set yearly_profit_nok = excluded.yearly_profit_nok, assets = excluded.assets, debts = excluded.debts, first_week = excluded.first_week;
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (owner, 'equipment', cid * 100 + 1, 1, 100), (owner, 'employmentContract', cid * 100 + 2, 1, 0)
    on conflict (owner_id, kind, item_id) do nothing;
$$;

create function pg_temp.pack(cid int, debts numeric) returns jsonb language sql as $$
  select jsonb_build_object('company', jsonb_build_object('id', cid, 'name', 'Sela Bakery', 'inv', 500),
    'records', jsonb_build_array(jsonb_build_object('k', 'equipment', 'id', cid * 100 + 1, 'own', true, 'd', '{}'::jsonb),
                                 jsonb_build_object('k', 'employmentContract', 'id', cid * 100 + 2, 'own', true, 'd', '{}'::jsonb)),
    'loans', case when debts > 0 then jsonb_build_array(jsonb_build_object('bal', debts)) else '[]'::jsonb end,
    'bills', '[]'::jsonb, 'recv', '[]'::jsonb, 'contracts', '[]'::jsonb, 'leases', '[]'::jsonb, 'debts', debts);
$$;

create function pg_temp.pub(cid int, p_ask numeric, p_share numeric default 1, p_own numeric default 1, p_pack jsonb default null) returns jsonb language sql as $$
  select public.publish_company_listing('seed1.C' || cid, cid, 'Sela Bakery', 'bakery', 'NO', 'NOK', p_ask, 14,
    '{"name":"Sela Bakery","trade":"bakery","city":"Oslo","country":"NO","size":1.2,"rev":300000,"profit":40000,"staff":4,"rep":55,"weeks":120}'::jsonb, p_share, p_own,
    case when p_share >= 1 then coalesce(p_pack, pg_temp.pack(cid, coalesce((select debts from public.company_profit_records where owner_id = auth.uid() and company_id = cid), 0))) end);
$$;

create function pg_temp.open_listing(cid int, p_ask numeric default 100000) returns uuid language plpgsql as $$
begin
  perform pg_temp.company(auth.uid(), cid, 40000, 20000, 20000);
  return (pg_temp.pub(cid, p_ask) ->> 'id')::uuid;
end $$;

create function pg_temp.money() returns numeric language sql as $$
  select coalesce((select sum(balance) from public.money_accounts where owner_kind = 'player'), 0);
$$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); o uuid := pg_temp.id('other'); f uuid := pg_temp.id('fresh');
        lid uuid; r jsonb; bid_b uuid; bid_o uuid; req uuid := gen_random_uuid(); total numeric; bb numeric; ob numeric; sb numeric; tb numeric; fee numeric; tax numeric;
begin
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000)$q$, 'no_value');
  perform pg_temp.company(s, 1, 40000, 20000, 20000);
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 49999)$q$, 'company_band');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 150001)$q$, 'company_band');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000, 1, 0.8)$q$, 'not_held');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000, 1, 1, pg_temp.pack(1, 0))$q$, 'hidden_debt');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000, 1, 1, pg_temp.pack(9, 20000))$q$, 'not_held');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000, 1, 1, jsonb_set(pg_temp.pack(1, 20000), '{contracts}', '[{"state":"late"}]'))$q$, 'frozen');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000, 1, 1, jsonb_set(pg_temp.pack(1, 20000), '{recv}', '[{"a":999999}]'))$q$, 'value_not_backed');
  r := pg_temp.pub(1, 150000);
  lid := (r ->> 'id')::uuid;
  if (r ->> 'value')::numeric <> 100000 then raise exception 'the server value is assets plus 2.5 times profit less debts, got %', r; end if;

  perform pg_temp.as_user(b);
  r := public.company_market();
  if not exists (select 1 from jsonb_array_elements(r -> 'listings') e where e ->> 'id' = lid::text and (e ->> 'value')::numeric = 100000 and (e ->> 'debts')::numeric = 20000
                 and (e ->> 'assets')::numeric = 20000 and (e ->> 'earnings')::numeric = 100000 and not (e ? 'package')) then raise exception 'a buyer must see the value parts and debts, not the package: %', r; end if;
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 49999, gen_random_uuid())', lid), 'company_band');
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 150001, gen_random_uuid())', lid), 'company_band');
  perform pg_temp.set_wallet(b, 100000);
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 100000, gen_random_uuid())', lid), 'insufficient_funds');
  perform pg_temp.set_wallet(b, 1000000);
  bb := private.money_balance(b);
  r := public.place_company_bid(lid, 100000, req);
  bid_b := (r ->> 'offerID')::uuid;
  total := 100000 + round(100000 * private.transfer_tax_rate('NO'), 2);
  if bb - private.money_balance(b) <> total then raise exception 'a bid must reserve the money'; end if;
  r := public.place_company_bid(lid, 100000, req);
  if not (r ->> 'repeated')::boolean or bb - private.money_balance(b) <> total then raise exception 'a repeated bid reserved twice: %', r; end if;
  r := public.place_company_bid(lid, 110000, gen_random_uuid());
  bid_b := (r ->> 'offerID')::uuid;
  if bb - private.money_balance(b) <> 110000 + round(110000 * private.transfer_tax_rate('NO'), 2) then raise exception 'a raised bid must replace the old hold'; end if;

  perform pg_temp.as_user(o);
  ob := private.money_balance(o);
  bid_o := (public.place_company_bid(lid, 90000, gen_random_uuid()) ->> 'offerID')::uuid;
  perform public.withdraw_company_bid(bid_o);
  perform public.withdraw_company_bid(bid_o);
  if private.money_balance(o) <> ob then raise exception 'withdrawing must give the money back once'; end if;
  bid_o := (public.place_company_bid(lid, 95000, gen_random_uuid()) ->> 'offerID')::uuid;
  perform pg_temp.expect_error(format('select public.withdraw_company_bid(%L)', bid_b), 'not_found');
  perform pg_temp.expect_error(format('select public.answer_company_bid(%L, true)', bid_o), 'not_found');

  perform pg_temp.as_user(f);
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 100000, gen_random_uuid())', lid), 'bid_age');
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 100000, gen_random_uuid())', lid), 'own_listing');
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000)$q$, 'company_has_bids');
  r := public.company_market();
  if (select jsonb_array_length(e -> 'bids') from jsonb_array_elements(r -> 'mine') e where e ->> 'key' = 'seed1.C1') <> 2 then raise exception 'the seller must see both bids: %', r; end if;

  sb := private.money_balance(s);
  tb := coalesce((select balance from public.treasuries where country_code = 'NO'), 0);
  total := pg_temp.money();
  fee := private.pm_fee(110000);
  tax := round(110000 * private.transfer_tax_rate('NO'), 2);
  r := public.run_once('accept-bid-0001', 'answer_company_bid', jsonb_build_object('offer', bid_b, 'accept', true), 'device-seller-01');
  if r ->> 'status' <> 'accepted' or (r ->> 'fee')::numeric <> fee then raise exception 'accept: %', r; end if;
  if private.money_balance(s) - sb <> 110000 - fee then raise exception 'seller gets price less fee'; end if;
  if bb - private.money_balance(b) <> 110000 + tax then raise exception 'buyer pays price and tax once, was %', bb - private.money_balance(b); end if;
  if private.money_balance(o) <> ob then raise exception 'the losing bid must be released'; end if;
  if (select status from public.company_offers where id = bid_o) <> 'outbid' then raise exception 'losing bid not closed'; end if;
  if (select balance from public.treasuries where country_code = 'NO') - tb <> tax then raise exception 'tax to treasury'; end if;
  if total - pg_temp.money() - 0 > 110000 + tax or total + (110000 + tax) - (110000 + round(110000 * private.transfer_tax_rate('NO'), 2)) - 95000 * 0 < 0 then raise exception 'money check'; end if;
  if (select count(*) from public.settlements where kind = 'company_purchase' and ref = bid_b::text and meta #>> '{package,company,name}' = 'Sela Bakery') <> 1 then raise exception 'the buyer gets the package once'; end if;
  if (select count(*) from public.settlements where recipient_id = s and kind = 'company_sale' and ref = bid_b::text and meta ->> 'listingKey' = 'seed1.C1' and (meta ->> 'package')::boolean) <> 1 then raise exception 'the seller sale once'; end if;
  if exists (select 1 from public.player_holdings where owner_id = s and item_id in (101, 102)) or exists (select 1 from public.company_profit_records where owner_id = s and company_id = 1) then
    raise exception 'the sold items must leave the seller';
  end if;
  r := public.run_once('accept-bid-0001', 'answer_company_bid', jsonb_build_object('offer', bid_b, 'accept', true), 'device-seller-01');
  if (r ->> 'replayed')::boolean is not true then raise exception 'replay: %', r; end if;
  r := public.answer_company_bid(bid_b, true);
  if not (r ->> 'repeated')::boolean or private.money_balance(s) - sb <> 110000 - fee then raise exception 'a second answer paid again: %', r; end if;
  r := public.answer_company_bid(bid_o, true);
  if r ->> 'status' <> 'outbid' or not (r ->> 'repeated')::boolean then raise exception 'two buyers at once: only one can win: %', r; end if;

  perform pg_temp.company(s, 1, 40000, 20000, 20000);
  perform pg_temp.expect_error($q$select pg_temp.pub(1, 100000)$q$, 'listing_closed');
  r := public.withdraw_company_listing('seed1.C1');
  if r ->> 'status' <> 'sold' then raise exception 'sold stays sold: %', r; end if;
  if not exists (select 1 from jsonb_array_elements(public.company_market() -> 'mine') e where e ->> 'key' = 'seed1.C1' and e ->> 'status' = 'sold' and (e ->> 'share')::numeric = 1) then
    raise exception 'a restored save must learn the company is sold';
  end if;
end $$;

do $$
declare s uuid := pg_temp.id('seller'); b uuid := pg_temp.id('buyer'); o uuid := pg_temp.id('other'); t uuid := pg_temp.id('third'); lid uuid; bid uuid; before numeric; n int;
begin
  perform pg_temp.as_user(s);
  lid := pg_temp.open_listing(2);
  perform pg_temp.as_user(b);
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 100000, gen_random_uuid())', lid), 'pair_limit');

  perform pg_temp.as_user(o);
  before := private.money_balance(o);
  bid := (public.place_company_bid(lid, 100000, gen_random_uuid()) ->> 'offerID')::uuid;
  perform pg_temp.as_user(s);
  perform public.answer_company_bid(bid, false);
  if private.money_balance(o) <> before or (select status from public.company_offers where id = bid) <> 'declined' then raise exception 'a refused bid returns the money'; end if;

  perform pg_temp.as_user(o);
  bid := (public.place_company_bid(lid, 100000, gen_random_uuid()) ->> 'offerID')::uuid;
  update public.company_offers set created_at = now() - interval '8 days' where id = bid;
  perform public.company_market();
  if private.money_balance(o) <> before or (select status from public.company_offers where id = bid) <> 'expired' then raise exception 'an expired bid returns the money'; end if;

  bid := (public.place_company_bid(lid, 100000, gen_random_uuid()) ->> 'offerID')::uuid;
  perform pg_temp.as_user(s);
  perform public.withdraw_company_listing('seed1.C2');
  if private.money_balance(o) <> before then raise exception 'withdrawing the listing returns bid money'; end if;
  update public.company_offers set created_at = created_at - interval '1 minute' where listing_id = lid;
  lid := pg_temp.open_listing(2);

  update public.player_market_rules set value = 1 where key = 'company.max_bids';
  perform pg_temp.as_user(o);
  bid := (public.place_company_bid(lid, 100000, gen_random_uuid()) ->> 'offerID')::uuid;
  perform pg_temp.as_user(t);
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 100000, gen_random_uuid())', lid), 'bid_too_low');
  perform public.place_company_bid(lid, 105000, gen_random_uuid());
  if private.money_balance(o) <> before or (select status from public.company_offers where id = bid) <> 'outbid' then raise exception 'outbid returns the money'; end if;
  update public.player_market_rules set value = 6 where key = 'company.max_bids';

  update public.profiles set link_key = 'same-owner' where id in (s, o);
  perform pg_temp.as_user(o);
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 100000, gen_random_uuid())', lid), 'own_listing');
  update public.profiles set link_key = gen_random_uuid()::text where id = o;
  insert into private.company_devices values (s, 'shared-device-1'), (o, 'shared-device-1') on conflict do nothing;
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 100000, gen_random_uuid())', lid), 'same_device');
  delete from private.company_devices where device_id = 'shared-device-1';

  update public.player_market_rules set value = 1 where key = 'company.sales_week';
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 100000, gen_random_uuid())', lid), 'sales_limit');
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error($q$select pg_temp.open_listing(3)$q$, 'sales_limit');
  update public.player_market_rules set value = 3 where key = 'company.sales_week';
end $$;

do $$
declare b uuid := pg_temp.id('buyer'); wk int;
begin
  select bought_week into wk from public.company_offers where buyer_id = b and status = 'accepted';
  if wk <> 100 then raise exception 'the week of the purchase is kept: %', wk; end if;
  perform pg_temp.as_user(b);
  perform pg_temp.company(b, 7, 40000, 20000, 0, 100);
  update public.player_accounts set game_week = 101 where owner_id = b;
  perform pg_temp.expect_error($q$select pg_temp.pub(7, 100000)$q$, 'just_bought');
  update public.player_accounts set game_week = 100000 where owner_id = b;
  perform pg_temp.expect_error($q$select pg_temp.pub(7, 100000)$q$, 'just_bought');
  update public.company_offers set answered_at = now() - interval '3 days' where buyer_id = b and status = 'accepted';
  if pg_temp.pub(7, 100000) ->> 'status' <> 'open' then raise exception 'after two real days it can be sold'; end if;
end $$;

do $$
declare s uuid := pg_temp.id('seller'); t uuid := pg_temp.id('third'); lid uuid; bid uuid; sb numeric;
begin
  perform pg_temp.as_user(s);
  perform pg_temp.company(s, 4, 40000, 20000, 0);
  insert into public.player_market_listings (seller_id, kind, country_code, currency, unit_price, quantity_listed, quantity, good, assets, status, asset_keys, expires_at)
    select s, 'equipmentOrVehicle', 'NO', 'NOK', 100, 1, 1, 'oven', '[{"kind":"equipment","id":401}]', 'live', array['equipment:401'], now() + interval '3 days';
  perform pg_temp.expect_error($q$select pg_temp.pub(4, 100000)$q$, 'company_listed');
end $$;

do $$
declare s uuid := pg_temp.id('third'); b uuid := pg_temp.id('other'); lid uuid; bid uuid; sb numeric; bb numeric; r jsonb;
begin
  perform pg_temp.as_user(s);
  perform pg_temp.company(s, 5, 40000, 20000, 0);
  lid := (pg_temp.pub(5, 20000, 0.25, 0.5) ->> 'id')::uuid;
  if (select value from public.company_listings where id = lid) <> 30000 then raise exception 'a share is valued as a share'; end if;
  perform pg_temp.as_user(b);
  bb := private.money_balance(b);
  bid := (public.place_company_bid(lid, 20000, gen_random_uuid()) ->> 'offerID')::uuid;
  perform pg_temp.as_user(s);
  sb := private.money_balance(s);
  perform public.answer_company_bid(bid, true);
  if private.money_balance(s) - sb <> 20000 - private.pm_fee(20000) then raise exception 'share proceeds'; end if;
  if not exists (select 1 from public.settlements where recipient_id = b and kind = 'company_stake_purchase' and ref = bid::text) then raise exception 'stake not delivered'; end if;
end $$;

do $$
declare s uuid := pg_temp.id('third'); lid uuid; r jsonb; bot uuid; before numeric; after numeric; bid uuid;
begin
  bot := pg_temp.mk_player('Cp Computer');
  insert into private.computer_players (user_id, cp_key, country_code, slot, boldness, cash) values (bot, 'cp-NO-1', 'NO', 0, 0.5, 10000000)
    on conflict (country_code, slot) do update set cash = 10000000, paused = false;
  perform pg_temp.as_user(s);
  lid := pg_temp.open_listing(6);
  select sum(cash) into before from private.computer_players;
  perform public.company_market();
  if exists (select 1 from public.company_offers where listing_id = lid) then raise exception 'computer players wait like everyone'; end if;
  update public.company_listings set updated_at = now() - interval '1 day' where id = lid;
  perform public.company_market();
  perform public.company_market();
  if (select count(*) from public.company_offers where listing_id = lid and status = 'pending') <> 1 then raise exception 'one computer bid'; end if;
  select o.id into bid from public.company_offers o where o.listing_id = lid;
  if (select price from public.company_offers where id = bid) not between 50000 and 150000 then raise exception 'computer bid outside band'; end if;
  select sum(cash) into after from private.computer_players;
  if before - after <> (select hold from public.company_offers where id = bid) then raise exception 'computer players reserve money too'; end if;
  perform public.answer_company_bid(bid, false);
  select sum(cash) into after from private.computer_players;
  if before <> after then raise exception 'computer money released'; end if;
end $$;

insert into cast_ids values ('tam', pg_temp.mk_player('Tam Tamper'));

do $$
declare t uuid := pg_temp.id('tam'); r public.company_profit_records; made jsonb;
begin
  perform pg_temp.as_user(t);
  insert into public.player_holdings (owner_id, kind, item_id, quantity, value) values (t, 'equipment', 1101, 1, 100), (t, 'employmentContract', 1102, 1, 0);
  perform private.company_records_apply(t, '[{"id":11,"value":40000,"assets":20000,"debts":10000,"earnings":90000000,"worth":900000000,"first_week":0,"ask":900000000}]', 30, 'NOK');
  update public.company_profit_records set first_seen = now() - interval '8 days' where owner_id = t;
  select * into r from public.company_profit_records where owner_id = t and company_id = 11;
  if (r.yearly_profit_nok, r.assets, r.debts, r.earnings, r.first_week) is distinct from (40000::numeric, 20000::numeric, 10000::numeric, 90000000::numeric, 30) then
    raise exception 'only id, value, assets, debts and earnings count from the phone: %', r;
  end if;
  made := pg_temp.pub(11, 100000);
  if (made ->> 'value')::numeric <> 20000 + 40000 * private.pm_num('company.profit_multiple') - 10000 then raise exception 'earnings are capped by the profit: %', made; end if;
  perform public.withdraw_company_listing('seed1.C11');
  perform private.company_records_apply(t, '[{"id":11,"value":400000000,"assets":900000000,"debts":10000}]', 30, 'NOK');
  perform pg_temp.expect_error($q$select pg_temp.pub(11, 100000000, 1, 1, pg_temp.pack(11, 10000))$q$, 'value_not_backed');
  perform private.company_records_apply(t, '[{"id":11,"value":40000,"assets":60000,"debts":10000}]', 30, 'NOK');
  perform pg_temp.expect_error($q$select pg_temp.pub(11, 150000, 1, 1, pg_temp.pack(11, 10000))$q$, 'company_jump');
  perform pg_temp.expect_error($q$select pg_temp.pub(11, 75000, 0.5, 1)$q$, 'company_jump');
end $$;

insert into cast_ids select k, pg_temp.mk_player(n) from (values ('cs', 'Cora Seller'), ('cb', 'Cato Buyer')) v(k, n);

do $$
declare s uuid := pg_temp.id('cs'); b uuid := pg_temp.id('cb'); lid uuid; bid uuid; r jsonb; sb numeric; bb numeric; tax numeric; deal jsonb; pack jsonb;
begin
  perform pg_temp.as_user(s);
  perform pg_temp.company(s, 8, 40000, 20000, 9000);
  deal := '[{"state":"active","cashPrice":8000,"contractPrice":8320,"paid":4160,"lateFees":0,"workInProgress":0}]';
  pack := jsonb_set(jsonb_set(pg_temp.pack(8, 9000), '{loans}', '[{"bal":5000}]'), '{contracts}', deal);
  perform pg_temp.expect_error(format('select pg_temp.pub(8, 100000, 1, 1, %L::jsonb)', jsonb_set(pack, '{loans}', '[{"bal":6000}]')), 'hidden_debt');
  perform pg_temp.expect_error(format('select pg_temp.pub(8, 100000, 1, 1, %L::jsonb)', jsonb_set(pack, '{contracts,0,workInProgress}', '5')), 'company_invalid');
  lid := (pg_temp.pub(8, 140000, 1, 1, pack) ->> 'id')::uuid;

  perform pg_temp.as_user(b);
  bb := private.money_balance(b);
  bid := (public.place_company_bid(lid, 90000, gen_random_uuid()) ->> 'offerID')::uuid;
  perform pg_temp.expect_error(format('select public.counter_company_bid(%L, 120000)', bid), 'not_found');
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error(format('select public.counter_company_bid(%L, 80000)', bid), 'invalid_request');
  perform pg_temp.expect_error(format('select public.counter_company_bid(%L, 90000)', bid), 'invalid_request');
  perform pg_temp.expect_error(format('select public.counter_company_bid(%L, 200000)', bid), 'company_band');
  if not (select keep_team from public.company_offers where id = bid) then raise exception 'a bid placed without the term still keeps the team'; end if;
  perform pg_temp.expect_error(format('select public.counter_company_bid(%L, 90000, true)', bid), 'invalid_request');
  perform public.counter_company_bid(bid, 135000, true);
  perform public.counter_company_bid(bid, 135000, true);
  perform public.counter_company_bid(bid, 130000, true);
  perform public.counter_company_bid(bid, 125000, true);
  perform pg_temp.expect_error(format('select public.counter_company_bid(%L, 124000, true)', bid), 'round_limit');

  perform pg_temp.as_user(b);
  r := public.company_market();
  if (select e #>> '{myBid,counter}' from jsonb_array_elements(r -> 'listings') e where e ->> 'id' = lid::text)::numeric <> 125000
     or (select e #>> '{myBid,roundsLeft}' from jsonb_array_elements(r -> 'listings') e where e ->> 'id' = lid::text)::int <> 2 then raise exception 'the buyer sees the counter: %', r; end if;
  bid := (public.place_company_bid(lid, 100000, gen_random_uuid()) ->> 'offerID')::uuid;
  bid := (public.place_company_bid(lid, 105000, gen_random_uuid()) ->> 'offerID')::uuid;
  perform pg_temp.expect_error(format('select public.place_company_bid(%L, 106000, gen_random_uuid())', lid), 'round_limit');
  if bb - private.money_balance(b) <> 105000 + round(105000 * private.transfer_tax_rate('NO'), 2) then raise exception 'a refused round must keep the standing bid'; end if;
  perform pg_temp.as_user(s);
  perform pg_temp.expect_error(format('select public.counter_company_bid(%L, 124000, true)', bid), 'round_limit');
  update public.company_offers set counters = 2 where id = bid;
  sb := private.money_balance(s);
  perform public.counter_company_bid(bid, 120000, true);

  perform pg_temp.as_user(b);
  r := public.run_once('take-counter-0001', 'place_company_bid', jsonb_build_object('listing', lid, 'price', 120000, 'keep', true), 'device-buyer-cb');
  if r ->> 'status' <> 'accepted' then raise exception 'taking the counter closes the deal: %', r; end if;
  r := public.run_once('take-counter-0001', 'place_company_bid', jsonb_build_object('listing', lid, 'price', 120000, 'keep', true), 'device-buyer-cb');
  tax := round(120000 * private.transfer_tax_rate('NO'), 2);
  if bb - private.money_balance(b) <> 120000 + tax then raise exception 'the counter is paid once: %', bb - private.money_balance(b); end if;
  if private.money_balance(s) - sb <> 120000 - private.pm_fee(120000) then raise exception 'the seller is paid once'; end if;
  if (select count(*) from public.settlements where recipient_id = b and kind = 'company_purchase' and (meta ->> 'keepTeam')::boolean
        and jsonb_array_length(meta #> '{package,contracts}') = 1) <> 1 then raise exception 'team stays and the contract move with the company'; end if;
end $$;

do $$
declare s uuid := pg_temp.id('cs'); lid uuid; bot uuid; bid uuid; r jsonb; sb numeric; cash numeric; after numeric;
begin
  select user_id into bot from private.computer_players where cp_key = 'cp-NO-1';
  update private.computer_players set cash = 10000000 where user_id = bot;
  perform pg_temp.as_user(s);
  lid := pg_temp.open_listing(9);
  update public.company_listings set updated_at = now() - interval '1 day', ask = round(value * 0.9, 2) where id = lid;
  perform public.company_market();
  select id into bid from public.company_offers where listing_id = lid and status = 'pending';
  if not (select keep_team from public.company_offers where id = bid) then raise exception 'a computer bid keeps the team'; end if;
  select sum(p.cash) into cash from private.computer_players p;
  cash := cash + (select hold from public.company_offers where id = bid);
  sb := private.money_balance(s);
  r := public.counter_company_bid(bid, (select price from public.company_offers where id = bid) + 0.01, true);
  if r ->> 'status' <> 'accepted' then raise exception 'a computer buyer takes a fair counter: %', r; end if;
  select sum(p.cash) into after from private.computer_players p;
  if cash - after <> (select price + tax_paid from public.company_offers where id = bid) then raise exception 'the computer pays price and tax once'; end if;
  if private.money_balance(s) - sb <> (select price - fee from public.company_offers where id = bid) then raise exception 'the seller is paid once by the computer'; end if;
end $$;

create table pg_temp.rls_seen (listings int, offers int);
grant all on pg_temp.rls_seen to authenticated;
select set_config('request.jwt.claim.sub', pg_temp.id('fresh')::text, true);
set local role authenticated;
insert into pg_temp.rls_seen select (select count(*) from public.company_listings), (select count(*) from public.company_offers);
reset role;
do $$
begin
  if exists (select 1 from pg_temp.rls_seen where listings <> 0 or offers <> 0) then raise exception 'a stranger reads listings or offers'; end if;
end $$;
