-- Fresh world, December 2026. Run by the helper on the owner's PC with native/tools/ops/world_reset.sh, never from CI.
-- Keeps every account with its gold, gold history, purchases, cosmetics, season pass, store records and the real-gold allow-list.
-- Wipes the game world: saves, marketplace, supply, ventures, exchange, elections, news, leaderboard and every computer player's state.
-- Ends in ROLLBACK unless the runner passes -v do_commit=1. "Success" with the rollback line means every check passed.

\set ON_ERROR_STOP on
begin;

create temp table reset_before on commit drop as select
  (select count(*) from auth.users) as users,
  (select count(*) from public.profiles where not is_bot and id not in (select user_id from private.computer_players)) as players,
  (select coalesce(sum(balance), 0) from public.gold_wallets) as gold,
  (select count(*) from public.gold_ledger) as gold_ledger,
  (select count(*) from public.gold_purchases) as purchases,
  (select count(*) from public.cosmetic_grants) as cosmetics,
  (select count(*) from public.artifact_pieces) as pieces,
  (select count(*) from private.store_testers) as testers,
  (select count(*) from public.admins) as admins,
  (select count(*) from public.username_reservations r join public.profiles p on p.id = r.owner_id where not p.is_bot and p.id not in (select user_id from private.computer_players)) as names;

create temp table reset_kept(t text primary key) on commit drop;
insert into reset_kept select t from unnest(array['public.home_designs', 'private.home_flip_materials', 'private.sale_customs']) t where to_regclass(t) is not null;
insert into reset_kept values
  ('private.ledger_updates'),
  ('private.ad_views'),
  ('private.apple_links'),
  ('private.attest_challenges'),
  ('private.attest_keys'),
  ('private.attest_sessions'),
  ('private.gate_counts'),
  ('private.gate_rules'),
  ('private.launch_config'),
  ('private.start_holds'),
  ('private.crash_reports'),
  ('private.admin_event_force'),
  ('private.auction_ticks'),
  ('private.computer_player_countries'),
  ('private.computer_player_demand'),
  ('private.computer_player_recipe_inputs'),
  ('private.computer_player_recipes'),
  ('private.computer_player_seed'),
  ('private.computer_player_seed_assets'),
  ('private.gift_codes'),
  ('private.gift_redemptions'),
  ('private.pass_settlements'),
  ('private.redeem_attempts'),
  ('private.redeem_codes'),
  ('private.store_box_bundles'),
  ('private.store_box_kinds'),
  ('private.store_box_rows'),
  ('private.store_collections'),
  ('private.store_config'),
  ('private.store_cosmetics'),
  ('private.store_event_boxes'),
  ('private.store_event_items'),
  ('private.store_matching_sets'),
  ('private.store_club'),
  ('private.store_undrawn'),
  ('private.store_event_sets'),
  ('private.store_flags'), ('private.start_cash'),
  ('private.store_gold_products'),
  ('private.store_items'),
  ('private.store_level_cards'),
  ('private.store_level_rewards'),
  ('private.store_money_packs'),
  ('private.store_offer_limits'),
  ('private.store_pass_rewards'),
  ('private.store_price_overrides'),
  ('private.store_rarity_prices'),
  ('private.purchase_claims'),
  ('private.store_first_buys'), ('private.plan_gold'),
  ('private.store_regions'),
  ('private.store_retired'),
  ('private.store_seasons'),
  ('private.store_services'),
  ('private.store_testers'),
  ('private.review_window'), ('private.test_grants'),
  ('public.ad_claims'),
  ('public.admin_audit'),
  ('public.admin_code_attempts'),
  ('public.admin_codes'),
  ('public.admins'),
  ('public.apple_tokens'),
  ('public.artifact_collections'),
  ('public.artifact_defs'),
  ('public.artifact_pieces'),
  ('public.auction_bids'),
  ('public.auction_notices'),
  ('public.auctions'),
  ('public.blocks'),
  ('public.bot_settings'),
  ('public.chat_messages'),
  ('public.chat_reads'),
  ('public.cosmetic_grants'),
  ('public.currency_scales'),
  ('public.device_leases'),
  ('public.device_tokens'),
  ('public.exchange_calendar'),
  ('public.exchange_holidays'),
  ('public.feature_levels'),
  ('public.feedback'),
  ('public.friend_gifts'),
  ('public.friend_invites'),
  ('public.friend_goal_claims'),
  ('public.friendships'),
  ('public.gold_box_stock'),
  ('public.gold_ledger'),
  ('public.gold_packs'),
  ('public.gold_purchases'),
  ('public.gold_wallets'),
  ('public.land_countries'),
  ('public.city_rules'),
  ('public.city_lists'),
  ('public.city_rates'),
  ('public.city_area_kinds'),
  ('public.city_mix'),
  ('public.city_trades'),
  ('public.city_streets'),
  ('public.city_cities'),
  ('public.city_cells'),
  ('public.city_area_settings'),
  ('public.city_styles'),
  ('public.city_floor_caps'),
  ('public.city_zones'),
  ('public.city_categories'),
  ('public.city_zone_rules'),
  ('public.city_building_categories'),
  ('public.city_extra_rules'),
  ('public.city_inland'),
  ('public.city_service_kinds'),
  ('public.city_trade_uses'),
  ('public.grant_notices'),
  ('public.job_runs'),
  ('public.level_card_grants'),
  ('public.link_reward_claims'),
  ('public.market_refs'),
  ('public.mission_drops'),
  ('public.mission_gold'),
  ('public.money_claims'),
  ('public.pass_bonus_claims'),
  ('public.pass_claims'),
  ('public.pass_owners'),
  ('public.pass_season_xp'),
  ('public.player_market_base_prices'),
  ('public.player_market_countries'),
  ('public.player_market_rules'),
  ('public.race_gold_claims'),
  ('public.reports'),
  ('public.store_cabinet'),
  ('public.store_collections_done'),
  ('public.store_imports'),
  ('public.store_offer_buys'),
  ('public.store_perks'),
  ('public.store_plans'),
  ('public.store_refunds'),
  ('public.store_requests'),
  ('public.store_transactions'),
  ('public.supply_trade_lines'),
  ('public.tester_rewards'),
  ('public.username_reservations'),
  ('public.world_flags'),
  ('public.world_rules'),
  ('public.xray_scans');
insert into reset_kept select t from unnest(array['private.analytics_salt', 'private.analytics_names', 'private.analytics_events',
  'private.analytics_players', 'private.analytics_player_days', 'private.analytics_funnel', 'private.analytics_daily',
  'private.push_categories', 'private.push_players', 'private.push_local', 'private.usage_counters', 'private.usage_weeks']) t where to_regclass(t) is not null;
insert into reset_kept select t from unnest(array['private.market_classes', 'private.market_goods']) t where to_regclass(t) is not null;
insert into reset_kept select t from unnest(array['private.together_uses', 'private.popup_kinds', 'private.city_gifts', 'private.funding_kinds', 'private.build_specs']) t where to_regclass(t) is not null;
insert into reset_kept select t from unnest(array['private.look_trade_sources', 'private.look_trade_kinds', 'public.look_listings', 'private.look_bids', 'private.look_sales']) t where to_regclass(t) is not null;
create temp table reset_special(t text primary key) on commit drop;
insert into reset_special values ('public.profiles'), ('public.association_clubs'), ('public.bots'), ('public.bot_trades'), ('private.computer_players'), ('private.computer_player_assets');
insert into reset_special select t from unnest(array['private.goods_prices', 'private.goods_price_days', 'private.economy', 'private.economy_days', 'private.economy_events', 'private.trade_countries', 'private.trade_goods', 'private.trade_exports', 'private.trade_requests', 'private.trade_shipments']) t where to_regclass(t) is not null;
create temp table reset_wiped(t text primary key) on commit drop;
insert into reset_wiped values
  ('public.land_plots'), ('public.land_registrations'),
  ('private.company_devices'),
  ('private.city_fake'), ('private.city_known_companies'), ('public.city_growth'), ('public.city_holds'), ('public.city_opened'), ('public.city_next'), ('public.city_places'), ('public.city_areas'), ('public.city_requests'), ('public.city_registrations'), ('public.city_service_offers'), ('public.city_service_jobs'), ('public.city_service_done'), ('public.city_service_mutes'), ('public.city_service_authority'), ('public.city_service_deals'), ('public.city_service_customers'), ('public.city_agent_mandates'), ('public.goods_deals'), ('public.warehouse_spaces'), ('public.warehouse_tenants'),
  ('public.money_entries'), ('public.pitch_escrow'), ('public.pitches'), ('public.company_profit_records'), ('public.money_accounts'), ('public.holding_registrations'), ('public.holding_retired'), ('public.venture_votes'), ('public.election_ballots'), ('public.supply_complaints'), ('public.supply_orders'), ('public.venture_items'), ('public.venture_meeting_shares'), ('public.accountant_hires'), ('public.bot_ledger'), ('public.company_offers'), ('public.desk_requests'), ('public.election_candidates'), ('public.election_voters'), ('public.exchange_holdings'), ('public.exchange_orders'), ('public.exchange_trades'), ('public.exchange_value_log'), ('public.franchise_applications'), ('public.market_offers'), ('public.player_market_leases'), ('public.player_market_trades'), ('public.supply_contracts'), ('public.supply_reports'), ('public.treasury_entries'), ('public.venture_buybacks'), ('public.venture_invites'), ('public.venture_meetings'), ('public.venture_partners'), ('public.venture_payouts'), ('public.venture_value_log'), ('public.account_signals'), ('public.accountant_offices'), ('public.association_applications'), ('public.association_bans'), ('public.association_members'), ('public.bot_companies'), ('public.companies_public'), ('public.company_listings'), ('public.convictions'), ('public.country_offices'), ('public.country_policy'), ('public.elections'), ('public.exchange_listings'), ('public.franchise_listings'), ('public.friend_challenges'), ('public.friend_goal_units'), ('public.friend_notices'), ('public.friend_race_scores'), ('public.gov_confirmations'), ('public.leaderboard_entries'), ('public.leaderboard_flags'), ('public.live_feed'), ('public.market_listings'), ('public.player_accounts'), ('public.player_activity'), ('public.player_events'), ('public.player_holdings'), ('public.player_market_listings'), ('public.push_outbox'), ('public.save_blobs'), ('public.settlements'), ('public.supply_listings'), ('public.supply_wants'), ('public.treasuries'), ('public.ventures'),
  ('private.save_history'), ('private.supply_calls'), ('private.supply_wanted');

insert into reset_wiped select t from unnest(array['private.market_reports', 'private.market_report_lines']) t where to_regclass(t) is not null;
insert into reset_wiped select t from unnest(array['private.home_flip_faults', 'public.home_flips', 'public.home_listings', 'public.home_shows', 'public.home_likes', 'public.home_notes', 'private.sealed_bids', 'private.sealed_lots', 'private.rare_places']) t where to_regclass(t) is not null;
insert into reset_wiped select t from unnest(array['public.private_offers', 'public.board_positions', 'public.company_looks']) t where to_regclass(t) is not null;
insert into reset_wiped select t from unnest(array['public.agencies', 'public.agency_briefs', 'public.agency_orders']) t where to_regclass(t) is not null;
insert into reset_kept select t from unnest(array['private.late_rules', 'private.landmark_goods']) t where to_regclass(t) is not null;
insert into reset_wiped select t from unnest(array['private.late_requests', 'public.museum_visits', 'public.museum_loans', 'public.museum_likes', 'public.company_first_seen', 'public.sponsorships', 'public.help_points', 'public.event_visits', 'public.event_stands', 'public.hosted_events', 'public.landmark_supplies', 'public.landmarks', 'private.delivered_out']) t where to_regclass(t) is not null;

insert into reset_wiped select t from unnest(array['private.town_ledger']) t where to_regclass(t) is not null;
insert into reset_wiped select t from unnest(array['private.city_deals', 'private.listing_worths', 'private.company_deals']) t where to_regclass(t) is not null;
insert into reset_wiped select t from unnest(array['private.auction_holds', 'private.auction_limits']) t where to_regclass(t) is not null;
insert into reset_wiped select t from unnest(array['private.growth_ceiling_days']) t where to_regclass(t) is not null;

insert into reset_kept select t from unnest(array['public.road_trips', 'public.road_rooms']) t where to_regclass(t) is not null;
insert into reset_wiped select t from unnest(array['private.road_night', 'private.road_ledger', 'private.road_paid', 'private.road_bonus', 'private.road_jams', 'private.road_projects', 'private.road_takings', 'private.road_taken']) t where to_regclass(t) is not null;

create temp table reset_together(t text primary key) on commit drop;
insert into reset_together select t from unnest(array['private.city_centre_rents', 'private.city_centre_units', 'private.city_centres', 'private.city_ventures', 'private.city_party', 'private.city_rivalries',
  'private.city_popups', 'private.city_landmarks', 'private.city_pledges', 'private.city_funding', 'private.funding_invites', 'private.use_changes', 'private.together_events', 'private.together_seen']) t where to_regclass(t) is not null;
insert into reset_wiped select t from reset_together;
insert into reset_wiped select t from unnest(array['public.city_additions', 'public.city_staff_posts', 'public.city_shop_tax', 'public.city_street_votes', 'private.building_layouts', 'private.place_looks', 'private.building_floors', 'private.building_works']) t where to_regclass(t) is not null;
insert into reset_kept select t from unnest(array['private.sanctions']) t where to_regclass(t) is not null;
insert into reset_kept select t from unnest(array['public.apple_revocations']) t where to_regclass(t) is not null;
insert into reset_kept select t from unnest(array['public.race_stakes', 'public.race_pots']) t where to_regclass(t) is not null;
insert into reset_wiped select t from unnest(array['public.city_shop_tax_paid', 'public.city_surveys', 'private.city_closures', 'private.rent_months']) t where to_regclass(t) is not null;
insert into reset_kept select t from unnest(array['public.storefront_rules', 'private.player_storefronts']) t where to_regclass(t) is not null;

do $$
declare unknown text; missing text;
begin
  select string_agg(table_schema || '.' || table_name, ', ') into unknown from information_schema.tables
   where table_schema in ('public', 'private') and table_type = 'BASE TABLE'
     and table_schema || '.' || table_name not in (select t from reset_kept union select t from reset_special union select t from reset_wiped);
  if unknown is not null then raise exception 'reset stopped: tables nobody decided about (add them to the keep or wipe list): %', unknown; end if;
  select string_agg(t, ', ') into missing from (select t from reset_kept union select t from reset_special union select t from reset_wiped) x
   where to_regclass(t) is null;
  if missing is not null then raise exception 'reset stopped: the lists name tables that do not exist: %', missing; end if;
  if exists (select 1 from public.auctions where status = 'live') then raise exception 'reset stopped: auctions are still running; wait until they end'; end if;
  if to_regclass('public.race_stakes') is not null and exists (select 1 from public.race_stakes r
       where not exists (select 1 from public.race_pots p where p.week = r.week and p.host_id = r.host_id)) then
    raise exception 'reset stopped: race stakes are not settled; settle them or hand the gold back first';
  end if;
end $$;

-- PREVIEW: what goes and what stays
select 'wiped: ' || t as what, (xpath('/row/n/text()', query_to_xml(format('select count(*) as n from %s', t), false, true, '')))[1]::text::bigint as rows from reset_wiped order by 1;
select * from reset_before;

-- Players keep who they are and what they bought; game progress starts again (before the wipe, because a level change writes a news row).
update public.profiles set level = 1, game_week = 0, trades_completed = 0 where not is_bot and id not in (select user_id from private.computer_players);

-- WIPE (children before parents)
delete from public.venture_votes;
delete from public.election_ballots;
delete from public.supply_complaints;
delete from public.supply_orders;
delete from public.venture_items;
delete from public.venture_meeting_shares;
delete from public.accountant_hires;
delete from public.bot_ledger;
select format('delete from %s', t) from unnest(array['public.private_offers', 'public.board_positions', 'public.company_looks']) t where to_regclass(t) is not null
\gexec
select format('delete from %s', t) from unnest(array['public.agency_orders', 'public.agency_briefs', 'public.agencies']) t where to_regclass(t) is not null
\gexec
delete from public.company_offers;
delete from private.company_devices;
delete from public.desk_requests;
delete from public.election_candidates;
delete from public.election_voters;
delete from public.exchange_holdings;
delete from public.exchange_orders;
delete from public.exchange_trades;
delete from public.exchange_value_log;
delete from public.franchise_applications;
delete from public.market_offers;
delete from public.player_market_leases;
delete from public.player_market_trades;
delete from public.supply_contracts;
delete from public.supply_reports;
delete from public.treasury_entries;
delete from public.venture_buybacks;
delete from public.venture_invites;
delete from public.venture_meetings;
delete from public.venture_partners;
delete from public.venture_payouts;
delete from public.venture_value_log;
delete from public.account_signals;
delete from public.accountant_offices;
delete from public.association_applications;
delete from public.association_bans;
delete from public.association_members;
delete from public.bot_companies;
delete from public.companies_public;
delete from public.company_listings;
delete from public.convictions;
delete from public.country_offices;
delete from public.country_policy;
delete from public.elections;
delete from public.exchange_listings;
delete from public.franchise_listings;
delete from public.friend_challenges;
delete from public.friend_goal_units;
delete from public.friend_notices;
delete from public.friend_race_scores;
delete from public.gov_confirmations;
delete from public.leaderboard_entries;
delete from public.leaderboard_flags;
delete from public.live_feed;
delete from public.market_listings;
delete from public.company_profit_records;
delete from public.pitch_escrow;
delete from public.pitches;
select format('delete from %s', t) from unnest(array['private.growth_ceiling_days']) t where to_regclass(t) is not null
\gexec
delete from public.land_plots;
delete from public.land_registrations;
delete from public.museum_visits;
delete from public.museum_loans;
delete from public.museum_likes;
delete from public.company_first_seen;
delete from public.event_visits;
delete from public.event_stands;
delete from public.hosted_events;
delete from public.landmark_supplies;
delete from public.landmarks;
delete from private.delivered_out;
delete from public.sponsorships;
delete from public.help_points;
delete from private.late_requests;
delete from private.city_fake;
delete from private.city_known_companies;
delete from public.city_agent_mandates;
delete from public.city_service_deals;
delete from public.city_service_customers;
delete from public.city_service_offers;
delete from public.city_service_jobs;
delete from public.city_service_done;
delete from public.city_service_mutes;
delete from public.city_service_authority;
delete from public.goods_deals;
delete from public.warehouse_tenants;
delete from public.warehouse_spaces;
delete from public.city_growth;
select format('delete from %s', t) from reset_together where t <> 'private.together_events'
\gexec
delete from public.city_holds;
select format('delete from %s', t) from unnest(array['private.city_deals', 'private.listing_worths', 'private.company_deals']) t where to_regclass(t) is not null
\gexec
select 'delete from private.together_events' where to_regclass('private.together_events') is not null
\gexec
delete from public.city_requests;
delete from public.city_registrations;
delete from public.city_places;
delete from public.city_areas;
delete from public.city_opened;
delete from public.city_next;
delete from public.money_entries;
delete from public.money_accounts;
delete from public.holding_registrations;
delete from public.holding_retired;
delete from public.player_accounts;
delete from public.player_activity;
delete from public.player_events;
delete from public.player_holdings;
delete from public.player_market_listings;
delete from public.push_outbox;
delete from public.save_blobs;
delete from public.settlements;
delete from public.supply_listings;
delete from public.supply_wants;
delete from public.treasuries;
delete from public.ventures;
delete from private.save_history;
delete from private.supply_calls;
delete from private.supply_wanted;
delete from public.association_clubs where owner_id is not null;

-- Old fake players, supplier bots and startup bots go for good; auction collectors stay (the auctions stay as they are).
create temp table reset_old_bots on commit drop as
  select b.user_id from public.bots b where not b.collector
  union select p.id from public.profiles p where p.is_bot and not exists (select 1 from public.bots x where x.user_id = p.id);
delete from public.chat_messages where sender_id in (select user_id from reset_old_bots);
delete from public.reports where reporter_id in (select user_id from reset_old_bots) or target_id in (select user_id from reset_old_bots);
delete from public.auction_bids where bidder_id in (select user_id from reset_old_bots);
delete from public.username_reservations where owner_id in (select user_id from reset_old_bots);
delete from public.bots where user_id in (select user_id from reset_old_bots);
delete from auth.users where id in (select user_id from reset_old_bots);
delete from public.username_reservations where owner_id not in (select id from public.profiles);

-- Goods prices start again at their base, before the computer players price their offers.
do $$
begin
  if to_regclass('private.economy') is not null then
    delete from private.economy_days;
    delete from private.trade_exports;
    delete from private.trade_requests;
    delete from private.trade_shipments;
    delete from private.economy_events;
    update private.economy set step = 0, phase = 'steady', phase_left = 14 + floor(random() * 43)::int, next_phase = null, demand = 1, inflation = 0.025,
      policy_rate = base_rate, previous_rate = base_rate, rate_step = 0, fx = 1, unemployment = 0.05, wage_index = 1, sales_usual = null, wages_usual = null,
      build_usual = null, sales_ratio = 1, wages_ratio = 1, build_ratio = 1, updated_at = now();
  end if;
  if to_regclass('private.goods_prices') is not null then
    delete from private.market_report_lines;
    delete from private.market_reports;
    delete from private.goods_price_days;
    update private.goods_prices set price = null, demand = null, supply = null, import_share = 0, updated_at = now();
    perform private.goods_market_update();
  end if;
end $$;

-- Computer players: 46 with the same names every time, fresh stock, machines and buildings, then their first week of offers.
select private.cp_seed_world();
select private.cp_seed_holdings(user_id) from private.computer_players where not resident order by cp_key;
update private.computer_players set cash = 0 where resident;
select private.cp_run_all(true);
update public.job_runs set last_run = now() where name = 'computer_players';
delete from public.live_feed;
delete from public.player_activity;
delete from public.player_events;

insert into public.world_flags (key, value) values ('world_reset', to_jsonb(now()::text))
  on conflict (key) do update set value = excluded.value, updated_at = now();

-- CHECKS
do $$
declare b reset_before; t text; n bigint;
begin
  select * into b from reset_before;
  for t in select r.t from reset_wiped r where r.t not in ('public.leaderboard_entries', 'public.player_accounts', 'public.player_holdings', 'public.player_market_listings', 'private.listing_worths') loop
    execute format('select count(*) from %s', t) into n;
    if n <> 0 then raise exception 'check failed: % still has % rows', t, n; end if;
  end loop;
  if exists (select 1 from public.leaderboard_entries where user_id not in (select user_id from private.computer_players))
     or exists (select 1 from public.player_accounts where owner_id not in (select user_id from private.computer_players))
     or exists (select 1 from public.player_holdings where owner_id not in (select user_id from private.computer_players))
     or exists (select 1 from public.player_market_listings where seller_id not in (select user_id from private.computer_players)) then
    raise exception 'check failed: the new world holds rows of someone who is not a computer player';
  end if;
  if to_regclass('private.listing_worths') is not null and exists (select 1 from private.listing_worths w where not exists (select 1 from public.player_market_listings l join private.computer_players c on c.user_id = l.seller_id where l.id = w.listing_id)) then
    raise exception 'check failed: a worth is kept for an offer that is gone';
  end if;
  if (select count(*) from auth.users) < b.players then raise exception 'check failed: a player account is gone'; end if;
  if (select count(*) from public.profiles where not is_bot and id not in (select user_id from private.computer_players)) <> b.players then raise exception 'check failed: the number of players changed'; end if;
  if (select coalesce(sum(balance), 0) from public.gold_wallets) <> b.gold then raise exception 'check failed: gold changed'; end if;
  if (select count(*) from public.gold_ledger) <> b.gold_ledger then raise exception 'check failed: the gold history changed'; end if;
  if (select count(*) from public.gold_purchases) <> b.purchases then raise exception 'check failed: purchases changed'; end if;
  if (select count(*) from public.cosmetic_grants) <> b.cosmetics then raise exception 'check failed: cosmetics changed'; end if;
  if (select count(*) from public.artifact_pieces) <> b.pieces then raise exception 'check failed: collection pieces changed'; end if;
  if (select count(*) from private.store_testers) <> b.testers then raise exception 'check failed: the real-gold allow-list changed'; end if;
  if (select count(*) from public.admins) <> b.admins then raise exception 'check failed: administrators changed'; end if;
  if (select count(*) from public.username_reservations r join public.profiles p on p.id = r.owner_id where not p.is_bot and p.id not in (select user_id from private.computer_players)) <> b.names then raise exception 'check failed: user names changed'; end if;
  if exists (select 1 from public.profiles where not is_bot and id not in (select user_id from private.computer_players) and (level <> 1 or game_week <> 0 or trades_completed <> 0)) then raise exception 'check failed: progress was not reset'; end if;
  if (select count(*) from private.computer_players where not resident) <> 46 then raise exception 'check failed: expected 46 computer players'; end if;
  if exists (select 1 from private.cp_missing_offers()) then raise exception 'check failed: an essential good has no offer'; end if;
  if (select count(*) from public.player_market_listings where status = 'live') < 46 * 30 then raise exception 'check failed: too few offers in the new world'; end if;
  if exists (select 1 from public.land_countries where taken_m2 <> 0) then raise exception 'check failed: land is still counted as taken'; end if;
  if exists (select 1 from public.city_holds) then raise exception 'check failed: city places are still held'; end if;
  if exists (select 1 from public.bots where not collector) then raise exception 'check failed: an old bot remains'; end if;
end $$;

select 'ALL CHECKS PASSED' as result,
       (select count(*) from private.computer_players) as computer_players,
       (select count(*) from public.player_market_listings where status = 'live') as live_offers,
       (select count(*) from public.profiles where not is_bot and id not in (select user_id from private.computer_players)) as players_kept;

\if :{?do_commit}
  commit;
  \echo COMMITTED
\else
  rollback;
  \echo ROLLED BACK (nothing changed). Add -v do_commit=1 to apply.
\endif
