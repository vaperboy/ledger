create function pg_temp.mk_account(nm text, bot boolean default false) returns uuid language plpgsql as $$
declare u uuid := gen_random_uuid();
begin
  insert into auth.users (id, aud, role) values (u, 'authenticated', 'authenticated');
  insert into public.profiles (id, display_name, adult_confirmed, country_code, is_bot, level, game_week, trades_completed, created_at, last_seen_at)
    values (u, nm, true, 'NO', bot, case when bot then 1 else 7 end, case when bot then 3 else 40 end, case when bot then 0 else 12 end, now() - interval '60 days', now());
  return u;
end $$;

create temp table fx (k text primary key, id uuid);
insert into fx values ('ann', pg_temp.mk_account('Ann Reset')), ('bob', pg_temp.mk_account('Bob Reset')),
  ('fake', pg_temp.mk_account('Fake Fiona', true)), ('supplier', pg_temp.mk_account('Supply Sam', true)), ('startup', pg_temp.mk_account('Startup Sven', true)), ('collector', pg_temp.mk_account('Collector Cleo', true));
create function pg_temp.id(k text) returns uuid language sql as $$ select id from fx where k = $1 $$;

insert into public.bots (user_id, slot, active, supplier, startup, collector) values
  (pg_temp.id('fake'), 801, true, false, false, false), (pg_temp.id('supplier'), 802, false, true, false, false),
  (pg_temp.id('startup'), 803, false, false, true, false), (pg_temp.id('collector'), 804, false, false, false, true);

insert into public.gold_wallets (user_id, balance) values (pg_temp.id('ann'), 500), (pg_temp.id('bob'), 20);
insert into public.gold_ledger (user_id, delta, kind, ref) values (pg_temp.id('ann'), 500, 'purchase', 'p1'), (pg_temp.id('bob'), 20, 'gift', 'g1');
insert into public.gold_purchases (store_transaction_id, user_id, pack_id, gold) values ('tx-1', pg_temp.id('ann'), 'gold.pouch', 500);
insert into public.cosmetic_grants (user_id, cosmetic_id, source) values (pg_temp.id('ann'), 'outfit.s1.pennant', 'pass');
insert into private.store_testers (user_id) values (pg_temp.id('bob'));
insert into public.username_reservations (name_key, owner_id) values ('annreset', pg_temp.id('ann')), ('fakefiona', pg_temp.id('fake'));
insert into public.pass_claims (user_id, season, track, tier, reward_id) values (pg_temp.id('ann'), 1, 'f', 1, 'outfit.s1.pennant');
insert into public.friendships (requester_id, addressee_id, status) values (pg_temp.id('ann'), pg_temp.id('bob'), 'accepted');

insert into public.save_blobs (user_id, slot, payload, version) values (pg_temp.id('ann'), 0, 'save', 1), (pg_temp.id('bob'), 0, 'save', 1);
insert into public.leaderboard_entries (user_id, net_worth, trading_result, game_week) values (pg_temp.id('ann'), 100, 1, 3), (pg_temp.id('fake'), 200, 1, 3);
insert into public.companies_public (owner_id, company_key, name, trade, city, country, health) values (pg_temp.id('ann'), 'own.1', 'Ann Bakery', 'Bakery', 'Oslo', 'NO', 'steady');
insert into public.player_accounts (owner_id, currency, cash, net_worth, game_week) values (pg_temp.id('ann'), 'NOK', 5, 5, 3);
insert into public.player_holdings (owner_id, kind, item_id, quantity) values (pg_temp.id('ann'), 'building', 1, 1);
insert into public.player_holdings (owner_id, kind, item_id, good, quantity) values (pg_temp.id('ann'), 'stockLot', 2, 'flour', 5);
select private.money_post(private.money_wallet(pg_temp.id('ann')), 500, 'test_fund', 'seed');
insert into public.settlements (recipient_id, amount, currency, kind) values (pg_temp.id('ann'), 100, 'NOK', 'market_sale');
insert into public.bot_companies (owner_id, company_key, trade_id, trade, name, city, country, currency, staff, opened_at)
  values (pg_temp.id('fake'), 'bot-1', 'bakery', 'Bakery', 'Bot Bakehouse', 'Oslo', 'NO', 'NOK', 4, now());
insert into public.player_market_base_prices (country_code, subject, price) values ('NO', 'good:flour', 10) on conflict do nothing;
insert into public.player_market_listings (seller_id, kind, country_code, currency, good, quantity_listed, quantity, unit_price, expires_at)
  values (pg_temp.id('ann'), 'goods', 'NO', 'NOK', 'flour', 5, 5, 10, now() + interval '5 days');
insert into public.association_clubs (id, name, monthly_fee, discount_cap, standards, owner_id) select 'ann-club', 'Ann Club', 1, 0.05, c.standards, pg_temp.id('ann') from public.association_clubs c limit 1;

do $$
begin
  if (select count(*) from public.association_clubs) < 2 then raise exception 'fixture: expected a seeded club and a player club'; end if;
end $$;

\set do_commit 1
\ir ../admin/2026-12-world-reset.sql

do $$
declare ann uuid := (select id from fx where k = 'ann'); bob uuid := (select id from fx where k = 'bob'); n int;
begin
  if (select balance from public.gold_wallets where user_id = ann) <> 500 or (select balance from public.gold_wallets where user_id = bob) <> 20 then raise exception 'gold changed'; end if;
  if (select count(*) from public.gold_ledger where user_id in (ann, bob)) <> 2 or (select count(*) from public.gold_purchases) <> 1 or (select count(*) from public.cosmetic_grants) <> 1 then raise exception 'history or cosmetics changed'; end if;
  if not exists (select 1 from private.store_testers where user_id = bob) then raise exception 'the real-gold allow-list lost a tester'; end if;
  if not exists (select 1 from public.pass_claims where user_id = ann) or not exists (select 1 from public.friendships where requester_id = ann) then raise exception 'pass or friends lost'; end if;
  if not exists (select 1 from public.username_reservations where owner_id = ann) or exists (select 1 from public.username_reservations where name_key = 'fakefiona') then raise exception 'names wrong'; end if;
  if (select level from public.profiles where id = ann) <> 1 or (select game_week from public.profiles where id = ann) <> 0 or (select trades_completed from public.profiles where id = ann) <> 0 then raise exception 'progress not reset'; end if;
  if exists (select 1 from public.save_blobs) or exists (select 1 from public.companies_public where owner_id = ann) or exists (select 1 from public.settlements where recipient_id = ann) or exists (select 1 from public.bot_companies) then raise exception 'world not wiped'; end if;
  if exists (select 1 from public.leaderboard_entries where user_id = ann) then raise exception 'old leaderboard row remains'; end if;
  if exists (select 1 from public.player_market_listings where seller_id = ann) or exists (select 1 from public.player_holdings where owner_id = ann) or exists (select 1 from public.player_accounts where owner_id = ann) or exists (select 1 from public.money_accounts) or exists (select 1 from public.money_entries) then raise exception 'old market rows remain'; end if;
  if exists (select 1 from public.profiles where id in ((select id from fx where k = 'fake'), (select id from fx where k = 'supplier'), (select id from fx where k = 'startup'))) then raise exception 'old bots remain'; end if;
  if not exists (select 1 from public.profiles where id = (select id from fx where k = 'collector')) then raise exception 'the auction collector was removed'; end if;
  if (select count(*) from public.association_clubs where owner_id is not null) <> 0 or (select count(*) from public.association_clubs) < 1 then raise exception 'clubs wrong'; end if;
  if (select count(*) from private.computer_players) <> 46 or (select count(*) from public.leaderboard_entries) <> 46 then raise exception 'the new world needs 46 computer players and nothing else on the board'; end if;
  if exists (select 1 from public.player_market_listings where status = 'live' and kind = 'goods' and private.is_computer(seller_id)) then raise exception 'computer players must not list goods'; end if;
  if not exists (select 1 from public.world_flags where key = 'world_reset') then raise exception 'reset not recorded'; end if;
  if (select min(runs) from private.computer_players) <> 1 then raise exception 'computer players did not open the world'; end if;
end $$;
