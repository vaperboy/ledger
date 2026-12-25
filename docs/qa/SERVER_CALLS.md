# Every server call the app makes, checked against the migrations (25 Dec 2026)

Arguments are compared with the newest definition of each function, and with `private.dispatch` for the actions sent through `run_once`. `native/App/LedgerTests/ServerCallTests.swift` repeats the name and argument check on every test run.

Reply fields were checked by script: every field the app requires has to appear as a key in the function or in a helper it calls. That does not prove the nesting, and nothing was run against a live server. "fields not checked" marks replies the app reads by hand.

Result: nine `run_once` actions sent argument names the server does not read (friend request, accept, and the seven player marketplace actions), and the stale-row check `expect` was sent flat. All are fixed on the app side. The same names are on `origin/main`, so these are broken in the live game today. No other name or argument mismatch was found.

## Direct calls (354)

| Call site | Function | Defined in | Arguments match | Reply fields match |
|---|---|---|---|---|
| Core/Online/AccountSyncService.swift:42 | `sync_player_account` | 0331 | yes | yes (AccountSyncReceipt) |
| Core/Online/AgencyOrdersService.swift:28 | `agency_publish` | 0291 | yes | not read |
| Core/Online/AgencyOrdersService.swift:34 | `agency_brief_post` | 0291 | yes | yes (AgencyBriefWire) |
| Core/Online/AgencyOrdersService.swift:38 | `agency_rate` | 0291 | yes | not read |
| Core/Online/AveragesOnlineService.swift:46 | `place_market` | 0340 | yes | yes (MarketStats) |
| Core/Online/AveragesOnlineService.swift:50 | `company_price` | 0341 | yes | yes (MarketStats; `sales` is optional and not sent) |
| Core/Online/AveragesOnlineService.swift:54 | `property_market` | 0341 | yes | yes (MarketStats; `sales` is optional and not sent) |
| Core/Online/AveragesOnlineService.swift:58 | `listing_market` | 0341 | yes | yes (MarketStats?; `sales` is optional and not sent) |
| Core/Online/AveragesOnlineService.swift:62 | `auction_market` | 0341 | yes | yes (MarketStats; `sales` is optional and not sent) |
| Core/Online/BuildingOnlineService.swift:66 | `building_get` | 0346 | yes | yes (BuildingServerRead) |
| Core/Online/BuildingOnlineService.swift:70 | `building_mine` | 0346 | yes | yes ([BuildingFloorOffer]) |
| Core/Online/BuildingOnlineService.swift:74 | `building_offers` | 0346 | yes | yes ([BuildingFloorOffer]) |
| Core/Online/BuildingOnlineService.swift:80 | `building_offer` | 0346 | yes | not read |
| Core/Online/BuildingOnlineService.swift:84 | `building_take` | 0346 | yes | not read |
| Core/Online/BuildingOnlineService.swift:88 | `building_end` | 0346 | yes | not read |
| Core/Online/BuildingOnlineService.swift:92 | `building_divide` | 0346 | yes | not read |
| Core/Online/BuildingOnlineService.swift:96 | `building_join` | 0346 | yes | not read |
| Core/Online/BuildingOnlineService.swift:100 | `building_separate` | 0346 | yes | not read |
| Core/Online/BuildingOnlineService.swift:104 | `building_rebuild` | 0346 | yes | yes (BuildingRebuildAnswer) |
| Core/Online/CityNeighboursService.swift:104 | `city_changes` | 0300 | yes | yes (CityChangesRead) |
| Core/Online/CityNeighboursService.swift:108 | `party_list` | 0304 (body patched in 0354) | yes | yes (CityPartyRead) |
| Core/Online/CityNeighboursService.swift:111 | `party_visit` | 0304 | yes | not read |
| Core/Online/CityNeighboursService.swift:113 | `rivalry_mine` | 0304 | yes | yes ([CityRivalry]) |
| Core/Online/CityNeighboursService.swift:116 | `rivalry_ask` | 0304 | yes | yes (CityRivalry) |
| Core/Online/CityNeighboursService.swift:120 | `rivalry_answer` | 0304 | yes | yes (CityRivalry) |
| Core/Online/CityNeighboursService.swift:124 | `use_quote` | 0303 (body patched in 0354) | yes | yes ([CityUseQuote]) |
| Core/Online/CityNeighboursService.swift:128 | `bargain_list` | 0354 | yes | yes (CityBargainRead) |
| Core/Online/CityNeighboursService.swift:137 | `bargain_sell` | 0304 | yes | yes (Made) |
| Core/Online/CityNeighboursService.swift:141 | `bargain_name` | 0354 | yes | not read |
| Core/Online/CityService.swift:120 | `city_browse` | 0207 (body patched in 0340) | yes | yes (CityBrowseRead) |
| Core/Online/CityService.swift:124 | `city_records` | 0203 | yes | yes (CityRecordsRead) |
| Core/Online/CityService.swift:128 | `city_register` | 0207 | yes | yes (CityRegisterRead) |
| Core/Online/CityService.swift:132 | `city_link` | 0207 (body patched in 0302) | yes | not read |
| Core/Online/CityService.swift:136 | `city_mine` | 0203 | yes | yes (CityMineRead) |
| Core/Online/CityService.swift:142 | `city_ask` | 0203 (body patched in 0302) | yes | not read |
| Core/Online/CityService.swift:146 | `city_build` | 0207 (body patched in 0302) | yes | not read |
| Core/Online/CityService.swift:150 | `city_style` | 0207 | yes | not read |
| Core/Online/CityServicesOnline.swift:210 | `city_service_inbox` | 0450 | yes | yes (CityServiceInbox) |
| Core/Online/CityServicesOnline.swift:214 | `city_service_more` | 0321 | yes | yes (CityServiceMore) |
| Core/Online/CityServicesOnline.swift:218 | `city_service_map` | 0320 | yes | yes ([CityServiceJob]) |
| Core/Online/CityServicesOnline.swift:222 | `city_service_desk` | 0321 | yes | yes (CityServiceDesk) |
| Core/Online/CityServicesOnline.swift:226 | `city_service_providers` | 0321 | yes | yes ([CityServiceProvider]) |
| Core/Online/CityServicesOnline.swift:230 | `city_service_streets` | 0321 | yes | yes ([CityServiceCustomerRow]) |
| Core/Online/CityServicesOnline.swift:234 | `city_agent_list` | 0321 | yes | yes (CityAgentList) |
| Core/Online/CityServicesOnline.swift:238 | `city_agent_page` | 0321 | yes | yes (CityAgentProfile) |
| Core/Online/CityServicesOnline.swift:242 | `city_agent_jobs` | 0321 | yes | yes ([CityAgentJob]) |
| Core/Online/CityStreetService.swift:30 | `city_street` | 0380 | yes | yes (CityStreetRead) |
| Core/Online/CityStreetService.swift:34 | `city_street_vote` | 0380 | yes | yes (CityStreetRead) |
| Core/Online/CityWorkService.swift:108 | `city_job_market` | 0355 | yes | yes (CityJobMarketRead) |
| Core/Online/CityWorkService.swift:113 | `city_staff_report` | 0355 | yes | not read |
| Core/Online/CityWorkService.swift:117 | `city_additions` | 0355 | yes | yes (CityAdditionsRead) |
| Core/Online/CityWorkService.swift:121 | `city_admin_state` | 0355 | yes | yes (AdminCityState) |
| Core/Online/CityWorkService.swift:125 | `city_admin_next_town` | 0355 | yes | not read |
| Core/Online/CityWorkService.swift:129 | `city_admin_shop_tax` | 0355 | yes | not read |
| Core/Online/CityWorkService.swift:133 | `city_admin_street` | 0355 | yes | not read |
| Core/Online/CityWorkService.swift:137 | `city_admin_add` | 0355 | yes | not read |
| Core/Online/CityWorkService.swift:141 | `city_admin_remove` | 0355 | yes | not read |
| Core/Online/CityWorkService.swift:145 | `city_admin_tax` | 0355 | yes | not read |
| Core/Online/FundingService.swift:33 | `funding_read` | 0306 | yes | yes ([CityFunding]) |
| Core/Online/FundingService.swift:43 | `funding_friends` | 0395 | yes | yes ([CityFunding]) |
| Core/Online/FundingService.swift:47 | `funding_project` | 0395 | yes | yes (CityFunding) |
| Core/Online/FundingService.swift:51 | `funding_plaque` | 0395 | yes | yes (CityPlaque?) |
| Core/Online/FundingService.swift:57 | `funding_badge` | 0395 | yes | yes (CityFunderBadge) |
| Core/Online/FundingService.swift:61 | `funding_owner` | 0395 | yes | yes (CityFunderBadge?) |
| Core/Online/FundingService.swift:65 | `funding_friend_states` | 0395 | yes | yes ([CityFriendState]) |
| Core/Online/FundingService.swift:69 | `funding_tell` | 0395 | yes | not read |
| Core/Online/FundingService.swift:73 | `venture_fund` | 0307 | yes | not read |
| Core/Online/FundingService.swift:77 | `venture_cancel` | 0302 | yes | not read |
| Core/Online/GoodsDealsService.swift:77 | `goods_deal_inbox` | 0353 | yes | yes (GoodsDealInbox) |
| Core/Online/GoodsDealsService.swift:81 | `goods_deal_prospects` | 0353 | yes | yes ([GoodsDealProspect]) |
| Core/Online/GoodsDealsService.swift:85 | `goods_deal_offer` | 0353 | yes | not read |
| Core/Online/GoodsDealsService.swift:89 | `goods_deal_answer` | 0353 | yes | not read |
| Core/Online/GoodsDealsService.swift:93 | `goods_deal_stop` | 0353 | yes | not read |
| Core/Online/GoodsDealsService.swift:97 | `warehouse_space_board` | 0353 | yes | yes (WarehouseBoardWire) |
| Core/Online/GoodsDealsService.swift:101 | `warehouse_space_offer` | 0353 | yes | not read |
| Core/Online/GoodsDealsService.swift:105 | `warehouse_space_take` | 0353 | yes | not read |
| Core/Online/GoodsDealsService.swift:109 | `warehouse_space_leave` | 0353 | yes | not read |
| Core/Online/GoodsDealsService.swift:113 | `warehouse_space_close` | 0353 | yes | not read |
| Core/Online/HomeFlipOnlineService.swift:82 | `home_flips` | 0253 | yes | yes (HomeFlipBoard) |
| Core/Online/HomeFlipOnlineService.swift:87 | `home_flip_inspect` | 0253 | yes | not read |
| Core/Online/HomeFlipOnlineService.swift:88 | `home_flip_buy` | 0253 | yes | not read |
| Core/Online/HomeFlipOnlineService.swift:89 | `home_flip_stop` | 0253 | yes | not read |
| Core/Online/HomeFlipOnlineService.swift:90 | `home_flip_finish` | 0253 | yes | not read |
| Core/Online/HomeFlipOnlineService.swift:91 | `home_flip_sell` | 0253 | yes | not read |
| Core/Online/HomeFlipOnlineService.swift:99 | `home_flip_start` | 0254 | yes | not read |
| Core/Online/HomeFlipOnlineService.swift:104 | `home_flip_contractors` | 0253 | yes | yes ([HomeFlipContractor]) |
| Core/Online/HomeSaleOnlineService.swift:115 | `sale_state` | 0255 | yes | yes (HomeSaleState) |
| Core/Online/HomeSaleOnlineService.swift:121 | `player_market_browse` | 0117 (body patched in 0256) | yes | yes ([PlaceSaleRow]) |
| Core/Online/HomeSaleOnlineService.swift:124 | `sale_places` | 0256 | yes | yes ([PlaceSaleRow]) |
| Core/Online/HomeSaleOnlineService.swift:126 | `player_market_buy` | 0132 (body patched in 0189, 0256, 0351) | yes | not read |
| Core/Online/HomeSaleOnlineService.swift:128 | `player_market_withdraw` | 0101 (body patched in 0256) | yes | not read |
| Core/Online/HomeSaleOnlineService.swift:131 | `sale_list_place` | 0256 | yes | yes (PlaceSaleRow) |
| Core/Online/HomeSaleOnlineService.swift:145 | `sale_repossess` | 0257 | yes | not read |
| Core/Online/HomeSaleOnlineService.swift:150 | `sealed_read` | 0257 (body patched in 0303) | yes | yes ([StateLandRow]) |
| Core/Online/HomeSaleOnlineService.swift:153 | `sealed_bid` | 0257 | yes | not read |
| Core/Online/HomeSaleOnlineService.swift:162 | `sale_choose` | 0256 | yes | not read |
| Core/Online/HomeSaleOnlineService.swift:166 | `sale_offer` | 0256 | yes | not read |
| Core/Online/HomeSaleOnlineService.swift:170 | `sale_bid` | 0256 | yes | not read |
| Core/Online/HomeSaleOnlineService.swift:174 | `sale_answer` | 0256 | yes | not read |
| Core/Online/HomeSaleOnlineService.swift:177 | `sale_seller` | 0255 | yes | not read |
| Core/Online/HomeSaleOnlineService.swift:179 | `sale_pay` | 0255 | yes | not read |
| Core/Online/HomeSaleOnlineService.swift:183 | `player_market_lease_notice` | 0254 | yes | not read |
| Core/Online/HomesOnlineService.swift:93 | `home_browse` | 0255 | yes | yes ([HomeListingRow]; nested parts are JSON the app stored itself, or decoded by hand) |
| Core/Online/HomesOnlineService.swift:97 | `home_mine` | 0255 | yes | yes ([HomeListingRow]; nested parts are JSON the app stored itself, or decoded by hand) |
| Core/Online/HomesOnlineService.swift:101 | `home_terms` | 0250 | yes | yes (HomeTerms) |
| Core/Online/HomesOnlineService.swift:106 | `home_list` | 0250 | yes | not read |
| Core/Online/HomesOnlineService.swift:111 | `home_withdraw` | 0255 (body patched in 0256) | yes | not read |
| Core/Online/HomesOnlineService.swift:114 | `player_market_browse` | 0117 (body patched in 0256) | yes | yes ([HomeRentRow]; nested parts are JSON the app stored itself, or decoded by hand) |
| Core/Online/HomesOnlineService.swift:119 | `player_market_mine` | 0117 (body patched in 0134) | yes | yes (HomeRentMine; nested parts are JSON the app stored itself, or decoded by hand) |
| Core/Online/HomesOnlineService.swift:123 | `home_rent_publish` | 0250 | yes | not read |
| Core/Online/HomesOnlineService.swift:127 | `player_market_withdraw` | 0101 (body patched in 0256) | yes | not read |
| Core/Online/HomesOnlineService.swift:130 | `player_market_start_lease` | 0134 | yes | not read |
| Core/Online/HomesOnlineService.swift:134 | `home_leases` | 0250 (body patched in 0254) | yes | yes ([HomeLeaseRow]) |
| Core/Online/HomesOnlineService.swift:137 | `player_market_evict` | 0103 | yes | not read |
| Core/Online/HomesOnlineService.swift:140 | `home_buy` | 0255 | yes | yes (HomeListingRow; nested parts are JSON the app stored itself, or decoded by hand) |
| Core/Online/HomesOnlineService.swift:144 | `home_confirm` | 0250 | yes | not read |
| Core/Online/HomesOnlineService.swift:149 | `home_share` | 0250 | yes | not read |
| Core/Online/HomesOnlineService.swift:153 | `home_visit` | 0250 (body patched in 0270) | yes | yes ([FriendHome]; nested parts are JSON the app stored itself, or decoded by hand) |
| Core/Online/HomesOnlineService.swift:157 | `home_like` | 0250 | yes | not read |
| Core/Online/HomesOnlineService.swift:161 | `home_note` | 0250 | yes | not read |
| Core/Online/HomesOnlineService.swift:164 | `home_note_remove` | 0250 | yes | not read |
| Core/Online/HomesOnlineService.swift:166 | `home_note_report` | 0250 | yes | not read |
| Core/Online/LateGameService.swift:161 | `sponsor_room` | 0361 | yes | yes (SponsorRoomRead) |
| Core/Online/LateGameService.swift:165 | `my_museum_visits` | 0361 | yes | yes (MuseumVisitors) |
| Core/Online/LateGameService.swift:169 | `landmarks_read` | 0313 | yes | yes ([LandmarkRow]) |
| Core/Online/LateGameService.swift:173 | `funding_read` | 0306 | yes | yes ([LandmarkFundingRow]) |
| Core/Online/LateGameService.swift:178 | `city_events` | 0314 | yes | yes ([CityEventRow]) |
| Core/Online/LateGameService.swift:182 | `event_visit` | 0314 | yes | not read |
| Core/Online/LateGameService.swift:186 | `helpful_ranking` | 0311 | yes | yes (HelpfulRead) |
| Core/Online/LateGameService.swift:190 | `my_sponsorships` | 0312 | yes | yes (SponsorshipsRead) |
| Core/Online/LateGameService.swift:194 | `museum_browse` | 0316 | yes | yes ([MuseumListing]; nested parts are JSON the app stored itself, or decoded by hand) |
| Core/Online/LateGameService.swift:198 | `museum_visit` | 0316 | yes | yes (MuseumListing; nested parts are JSON the app stored itself, or decoded by hand) |
| Core/Online/LiveFeedClient.swift:91 | `run_once` | 0126 | yes | yes (RunOnceResult) |
| Core/Online/LiveFeedClient.swift:96 | `request_status` | 0126 | yes | yes (RequestStatus) |
| Core/Online/LiveFeedClient.swift:101 | `claim_device` | 0068 | yes | yes (DeviceClaim) |
| Core/Online/LiveFeedClient.swift:106 | `friends_presence` | 0070 | yes | yes (JSONValue) |
| Core/Online/LiveFeedClient.swift:109 | `send_chat` | 0082 | yes | yes (JSONValue) |
| Core/Online/LiveFeedClient.swift:115 | `chat_since` | 0070 | yes | yes (JSONValue) |
| Core/Online/LiveFeedClient.swift:119 | `chat_read` | 0070 | yes | not read |
| Core/Online/LiveFeedClient.swift:122 | `chat_unread` | 0070 | yes | yes (JSONValue) |
| Core/Online/LiveFeedClient.swift:127 | `save_game` | 0136 | yes | yes (SaveReceipt) |
| Core/Online/LiveFeedClient.swift:131 | `reset_save_slot` | 0136 | yes | not read |
| Core/Online/LiveFeedClient.swift:135 | `save_rev` | 0068 | yes | yes (Int) |
| Core/Online/LiveFeedClient.swift:139 | `reserve_settlements` | 0133 (body patched in 0134) | yes | yes ([OnlineSettlementRow]) |
| Core/Online/LookMarketService.swift:66 | `look_market` | 0375 | yes | yes |
| Core/Online/LookMarketService.swift:67 | `look_price` | 0375 | yes | yes |
| Core/Online/LookMarketService.swift:71 | `look_list` | 0375 | yes | raw JSON, fields not checked |
| Core/Online/LookMarketService.swift:74 | `look_cancel` | 0375 | yes | raw JSON, fields not checked |
| Core/Online/LookMarketService.swift:77 | `look_buy` | 0375 | yes | raw JSON, fields not checked |
| Core/Online/LookMarketService.swift:81 | `look_bid` | 0375 | yes | raw JSON, fields not checked |
| Core/Online/PlayerBusinessMarketService.swift:15 | `company_market` | 0240 | yes | yes (JSONValue) |
| Core/Online/PlayerBusinessMarketService.swift:63 | `publish_company_listing` | 0240 (body patched in 0330) | yes | not read |
| Core/Online/PlayerCompetitors.swift:28 | `market_competitors` | 0175 | yes | yes ([PlayerCompetitor]) |
| Core/Online/PlayerMarketService.swift:51 | `player_market_browse` | 0117 (body patched in 0256) | yes | yes ([ServerListingWire]) |
| Core/Online/PlayerMarketService.swift:55 | `goods_market` | 0206 | yes | yes (GoodsMarketBoard) |
| Core/Online/PlayerMarketService.swift:59 | `world_economy` | 0280 | yes | yes (WorldEconomyBoard; nested parts are JSON the app stored itself, or decoded by hand) |
| Core/Online/PlayerMarketService.swift:63 | `export_quotes` | 0281 | yes | yes (JSONValue) |
| Core/Online/PlayerMarketService.swift:67 | `sell_exports` | 0281 | yes | yes (JSONValue) |
| Core/Online/PlayerMarketService.swift:71 | `market_prices` | 0206 | yes | yes (ItemMarketBoard) |
| Core/Online/PlayerMarketService.swift:76 | `report_goods_week` | 0178 | yes | not read |
| Core/Online/RoadService.swift:138 | `road_state` | 0386 | yes | yes (RoadStateRead) |
| Core/Online/RoadService.swift:142 | `road_plan` | 0386 | yes | yes (RoadPlanRead) |
| Core/Online/RoadService.swift:146 | `road_start` | 0386 | yes | not read |
| Core/Online/RoadService.swift:150 | `road_accept` | 0386 | yes | not read |
| Core/Online/RoadService.swift:159 | `road_sue` | 0386 | yes | not read |
| Core/Online/RoadService.swift:163 | `road_night_set` | 0385 | yes | not read |
| Core/Online/RoadService.swift:167 | `road_vehicle_tax` | 0385 | yes | not read |
| Core/Online/SharedBuildService.swift:67 | `centre_read` | 0301 | yes | yes (CityCentre?) |
| Core/Online/SharedBuildService.swift:71 | `centre_list` | 0350 | yes | yes ([CityCentreRow]) |
| Core/Online/SharedBuildService.swift:75 | `centre_mine` | 0350 | yes | yes ([CityTenancy]) |
| Core/Online/SharedBuildService.swift:79 | `centre_quote` | 0301 | yes | yes (CityCentreQuote) |
| Core/Online/SharedBuildService.swift:83 | `centre_open` | 0301 | yes | yes (CityCentre) |
| Core/Online/SharedBuildService.swift:87 | `centre_leave` | 0301 | yes | not read |
| Core/Online/SharedBuildService.swift:91 | `centre_close` | 0301 | yes | not read |
| Core/Online/SharedBuildService.swift:95 | `venture_quote` | 0350 | yes | yes (CityVentureQuote) |
| Core/Online/SharedBuildService.swift:99 | `venture_offer` | 0302 | yes | yes (CityVenture) |
| Core/Online/SharedBuildService.swift:105 | `venture_fund` | 0307 | yes | yes (CityVenture) |
| Core/Online/SharedBuildService.swift:109 | `venture_cancel` | 0302 | yes | not read |
| Core/Online/SharedBuildService.swift:113 | `venture_mine` | 0302 | yes | yes ([CityVenture]) |
| Core/Online/SharedBuildService.swift:117 | `city_specials` | 0303 | yes | yes (CitySpecials) |
| Core/Online/SharedBuildService.swift:121 | `popup_quote` | 0303 | yes | yes ([CityPopupQuote]) |
| Core/Online/SharedBuildService.swift:125 | `popup_close` | 0303 | yes | not read |
| Core/Online/SupabaseAdmin.swift:4 | `admin_overview` | 0013 | yes | yes (AdminSnapshot) |
| Core/Online/SupabaseAdmin.swift:7 | `admin_set_rule` | 0013 | yes | not read |
| Core/Online/SupabaseAdmin.swift:11 | `admin_decide` | 0013 | yes | not read |
| Core/Online/SupabaseAdmin.swift:17 | `admin_audit_page` | 0013 | yes | yes ([AuditEntry]) |
| Core/Online/SupabaseAdmin.swift:20 | `admin_launch_config` | 0150 | yes | yes (LaunchConfig) |
| Core/Online/SupabaseAdmin.swift:23 | `admin_set_launch_config` | 0150 | yes | not read |
| Core/Online/SupabaseAdmin.swift:28 | `admin_crash_list` | 0150 | yes | yes ([CrashBuild]) |
| Core/Online/SupabaseAdmin.swift:31 | `admin_usage` | 0271 | yes | yes (AdminUsage) |
| Core/Online/SupabaseAdmin.swift:32 | `admin_analytics_retention` | 0177 | yes | yes (AdminRetention) |
| Core/Online/SupabaseAdmin.swift:33 | `admin_analytics_funnel` | 0177 | yes | yes (AdminFunnel) |
| Core/Online/SupabaseAdmin.swift:36 | `admin_health` | 0421 | yes | yes (AdminHealth) |
| Core/Online/SupabaseAdmin.swift:38 | `admin_activity` | 0422 | yes | yes (AdminActivity) |
| Core/Online/SupabaseAdmin.swift:40 | `admin_console` | 0044 | yes | yes (AdminConsole) |
| Core/Online/SupabaseAdmin.swift:45 | `admin_set_limit` | 0044 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseAdmin.swift:50 | `admin_create_gift` | 0044 | yes | yes (AdminNewGift) |
| Core/Online/SupabaseAdmin.swift:55 | `admin_find_players` | 0044 | yes | yes ([AdminPlayer]) |
| Core/Online/SupabaseAdmin.swift:61 | `admin_grant` | 0049 | yes | not read |
| Core/Online/SupabaseAdmin.swift:66 | `admin_force_event` | 0044 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseAdmin.swift:69 | `admin_reports` | 0391 | yes | yes (AdminReports) |
| Core/Online/SupabaseAdmin.swift:74 | `admin_report_act` | 0391 | yes | not read |
| Core/Online/SupabaseAdmin.swift:77 | `admin_computer_players` | 0141 | yes | yes (AdminComputerPlayers) |
| Core/Online/SupabaseAdmin.swift:80 | `admin_computer_player_listings` | 0141 | yes | yes ([AdminComputerListing]) |
| Core/Online/SupabaseAdmin.swift:84 | `admin_computer_player_pause` | 0141 | yes | not read |
| Core/Online/SupabaseAdmin.swift:88 | `admin_computer_players_pause_all` | 0141 | yes | not read |
| Core/Online/SupabaseAdmin.swift:93 | `admin_self` | 0044 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseAssociations.swift:144 | `search_groups` | 0057 | yes | yes ([WireClub]) |
| Core/Online/SupabaseAssociations.swift:145 | `my_group_applications` | 0052 | yes | yes ([WireOwnApplication]) |
| Core/Online/SupabaseAssociations.swift:170 | `club_members` | 0057 | yes | yes ([WireMember]) |
| Core/Online/SupabaseAssociations.swift:173 | `group_applications` | 0057 | yes | yes ([WireApplication]) |
| Core/Online/SupabaseAssociations.swift:195 | `create_player_group` | 0052 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseAssociations.swift:201 | `update_group_rules` | 0052 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseAssociations.swift:207 | `apply_to_group` | 0057 | yes | yes (WireAnswer) |
| Core/Online/SupabaseAssociations.swift:220 | `decide_group_application` | 0052 | yes | not read |
| Core/Online/SupabaseAssociations.swift:225 | `clubs_for_company` | 0008 | yes | not read |
| Core/Online/SupabaseAssociations.swift:228 | `join_club` | 0052 | yes | not read |
| Core/Online/SupabaseAssociations.swift:230 | `my_club` | 0008 | yes | yes (WireClub?) |
| Core/Online/SupabaseAssociations.swift:232 | `leave_club` | 0052 | yes | not read |
| Core/Online/SupabaseAssociations.swift:233 | `join_club` | 0052 | yes | not read |
| Core/Online/SupabaseAssociations.swift:238 | `leave_club` | 0052 | yes | not read |
| Core/Online/SupabaseAuctions.swift:111 | `auctions_snapshot` | 0048 | yes | yes |
| Core/Online/SupabaseAuctions.swift:113 | `list_auction` | 0048 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseAuctions.swift:117 | `place_bid` | 0048 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseAuctions.swift:120 | `buy_now` | 0048 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseAuctions.swift:122 | `cancel_auction` | 0048 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseBoards.swift:23 | `read_friend_leaderboard` | 0332 | yes | yes ([LeaderboardRow]) |
| Core/Online/SupabaseBoards.swift:27 | `read_board_changes` | 0332 | yes | yes (BoardChanges) |
| Core/Online/SupabaseBoards.swift:31 | `publish_leaderboard` | 0135 | yes | not read |
| Core/Online/SupabaseBoards.swift:35 | `read_leaderboards` | 0332 | yes | yes ([LeaderboardRow]) |
| Core/Online/SupabaseBoards.swift:97 | `world_rules_read` | 0014 | yes | yes (WorldRulesSnapshot) |
| Core/Online/SupabaseBoards.swift:151 | `news_feed` | 0089 | yes | yes ([ServerPlayerEvent]) |
| Core/Online/SupabaseExchange.swift:104 | `exchange_board` | 0060 | yes | yes ([LiveListing]) |
| Core/Online/SupabaseExchange.swift:106 | `exchange_book` | 0060 | yes | yes (LiveBook) |
| Core/Online/SupabaseExchange.swift:108 | `exchange_me` | 0060 | yes | yes (LiveMe) |
| Core/Online/SupabaseExchange.swift:113 | `place_live_order` | 0135 | yes | yes (LiveOrderResult) |
| Core/Online/SupabaseExchange.swift:116 | `cancel_exchange_order` | 0006 | yes | not read |
| Core/Online/SupabaseExchange.swift:119 | `list_on_exchange` | 0135 | yes | not read |
| Core/Online/SupabaseExchange.swift:122 | `delist_from_exchange` | 0018 | yes | not read |
| Core/Online/SupabaseExchange.swift:124 | `report_exchange_value` | 0135 | yes | not read |
| Core/Online/SupabaseFeedback.swift:5 | `feedback_access` | 0170 | yes | yes (FeedbackAccessInfo) |
| Core/Online/SupabaseFeedback.swift:22 | `submit_feedback` | 0170 | yes | not read |
| Core/Online/SupabaseFeedback.swift:32 | `admin_feedback_list` | 0170 | yes | yes ([FeedbackSummary]) |
| Core/Online/SupabaseFeedback.swift:36 | `admin_feedback_get` | 0170 | yes | yes (FeedbackDetail) |
| Core/Online/SupabaseFeedback.swift:45 | `admin_reward_tester` | 0171 | yes | yes (TesterRewardResult) |
| Core/Online/SupabaseFeedback.swift:49 | `admin_tester_rewarded` | 0171 | yes | yes (Bool) |
| Core/Online/SupabaseFriendPlay.swift:16 | `read_race` | 0024 | yes | yes ([RaceRow]) |
| Core/Online/SupabaseFriendPlay.swift:21 | `read_goal_units` | 0024 | yes | yes ([Double]) |
| Core/Online/SupabaseFriendPlay.swift:26 | `submit_race_score` | 0330 | yes | not read |
| Core/Online/SupabaseFriendPlay.swift:31 | `submit_goal_units` | 0330 | yes | not read |
| Core/Online/SupabaseFriendPlay.swift:35 | `claim_friend_goal` | 0024 | yes | yes (Bool) |
| Core/Online/SupabaseFriendPlay.swift:39 | `my_friend_invite` | 0181 | yes | yes (InviteRow) |
| Core/Online/SupabaseFriendPlay.swift:43 | `renew_friend_invite` | 0181 | yes | yes (InviteRow) |
| Core/Online/SupabaseFriendPlay.swift:46 | `revoke_friend_invite` | 0181 | yes | not read |
| Core/Online/SupabaseFriendPlay.swift:49 | `friend_invite_profile` | 0181 | yes | yes (PlayerProfile) |
| Core/Online/SupabaseFriendPlay.swift:53 | `read_friend_challenges` | 0181 | yes | yes ([FriendChallenge]) |
| Core/Online/SupabaseFriendPlay.swift:57 | `send_friend_challenge` | 0181 | yes | not read |
| Core/Online/SupabaseFriendPlay.swift:61 | `answer_friend_challenge` | 0181 | yes | not read |
| Core/Online/SupabaseFriendPlay.swift:64 | `cancel_friend_challenge` | 0181 | yes | not read |
| Core/Online/SupabaseFriendPlay.swift:67 | `send_friend_gift` | 0084 | yes | not read |
| Core/Online/SupabaseFriendPlay.swift:71 | `received_friend_gifts` | 0024 | yes | yes ([GiftRecord]) |
| Core/Online/SupabaseFriendPlay.swift:76 | `accept_friend_gifts` | 0032 | yes | not read |
| Core/Online/SupabaseFriendPlay.swift:81 | `send_pass_notices` | 0024 | yes | not read |
| Core/Online/SupabaseFriendPlay.swift:85 | `take_pass_notices` | 0024 | yes | yes ([String]) |
| Core/Online/SupabaseJointVenture.swift:20 | `my_ventures` | 0028 | yes | yes ([VentureInfo]) |
| Core/Online/SupabaseJointVenture.swift:23 | `create_venture` | 0135 | yes | yes (VentureInfo) |
| Core/Online/SupabaseJointVenture.swift:27 | `report_venture_value` | 0135 | yes | not read |
| Core/Online/SupabaseJointVenture.swift:31 | `invite_venture_partner` | 0005 | yes | yes (VentureCreated) |
| Core/Online/SupabaseJointVenture.swift:40 | `my_venture_offers` | 0005 | yes | yes ([VentureOffer]) |
| Core/Online/SupabaseJointVenture.swift:43 | `reply_to_venture_offer` | 0005 | yes | not read |
| Core/Online/SupabaseJointVenture.swift:47 | `venture_meeting` | 0028 | yes | yes (VentureMeetingInfo) |
| Core/Online/SupabaseJointVenture.swift:53 | `propose_venture_change` | 0028 | yes | yes (VentureProposeResult) |
| Core/Online/SupabaseJointVenture.swift:56 | `close_venture_meeting` | 0028 | yes | not read |
| Core/Online/SupabaseJointVenture.swift:59 | `offer_venture_buyback` | 0028 | yes | yes (VentureCreated) |
| Core/Online/SupabaseJointVenture.swift:63 | `request_venture_exit` | 0028 | yes | yes (VentureCreated) |
| Core/Online/SupabaseJointVenture.swift:67 | `reply_to_venture_buyback` | 0028 | yes | not read |
| Core/Online/SupabaseJointVenture.swift:70 | `withdraw_venture_buyback` | 0028 | yes | not read |
| Core/Online/SupabaseJointVenture.swift:72 | `my_venture_buybacks` | 0028 | yes | yes (VentureBuybacks) |
| Core/Online/SupabaseJointVenture.swift:82 | `pay_venture_dividend` | 0029 | yes | not read |
| Core/Online/SupabaseMarketplace.swift:8 | `market_browse` | 0027 | yes | yes ([PlayerListing]) |
| Core/Online/SupabaseMarketplace.swift:11 | `market_mine` | 0027 | yes | yes (MarketState) |
| Core/Online/SupabaseMarketplace.swift:15 | `market_list` | 0034 | yes | yes (PlayerListing) |
| Core/Online/SupabaseMarketplace.swift:18 | `market_cancel` | 0027 | yes | not read |
| Core/Online/SupabaseMarketplace.swift:21 | `market_buy` | 0027 | yes | yes (MarketDeal) |
| Core/Online/SupabaseMarketplace.swift:25 | `market_offer` | 0027 | yes | yes (MarketDeal) |
| Core/Online/SupabaseMarketplace.swift:31 | `market_respond` | 0027 | yes | yes (MarketResult) |
| Core/Online/SupabaseMarketplace.swift:35 | `market_answer` | 0027 | yes | yes (MarketResult) |
| Core/Online/SupabaseMarketplace.swift:39 | `market_withdraw` | 0027 | yes | yes (MarketResult) |
| Core/Online/SupabaseOnlineService.swift:121 | `account_deletion_preview` | 0033 | yes | yes (DeletionPreview) |
| Core/Online/SupabaseOnlineService.swift:143 | `account_status` | 0035 | yes | yes (AccountStatus) |
| Core/Online/SupabaseOnlineService.swift:145 | `online_access` | 0119 | yes | yes (OnlineAccess) |
| Core/Online/SupabaseOnlineService.swift:148 | `launch_status` | 0150 | yes | yes (LaunchStatus) |
| Core/Online/SupabaseOnlineService.swift:152 | `report_crash` | 0150 | yes | not read |
| Core/Online/SupabaseOnlineService.swift:159 | `track_events` | 0177 | yes | not read |
| Core/Online/SupabaseOnlineService.swift:180 | `ensure_profile` | 0022 | yes | yes (PlayerProfile) |
| Core/Online/SupabaseOnlineService.swift:183 | `claim_link_reward` | 0013 | yes | yes (LinkRewardResult) |
| Core/Online/SupabaseOnlineService.swift:194 | `delete_my_account` | 0033 | yes | not read |
| Core/Online/SupabaseOnlineService.swift:198 | `export_my_data` | 0181 (body patched in 0192, 0197, 0203, 0291, 0305, 0306, 0315, 0316, 0355, 0380, 0386, 0395) | yes | raw JSON, fields not checked |
| Core/Online/SupabaseOnlineService.swift:200 | `view_profile` | 0001 | yes | yes (PlayerProfile) |
| Core/Online/SupabaseOnlineService.swift:208 | `update_my_profile` | 0135 | yes | not read |
| Core/Online/SupabaseOnlineService.swift:209 | `update_my_profile` | 0135 | yes | not read |
| Core/Online/SupabaseOnlineService.swift:222 | `username_available` | 0026 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseOnlineService.swift:227 | `claim_username` | 0095 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseOnlineService.swift:235 | `view_profile` | 0001 | yes | yes (PlayerProfile) |
| Core/Online/SupabaseOnlineService.swift:236 | `profile_by_code` | 0034 | yes | yes (PlayerProfile) |
| Core/Online/SupabaseOnlineService.swift:239 | `search_players` | 0061 | yes | yes ([PlayerProfile]) |
| Core/Online/SupabaseOnlineService.swift:243 | `my_friends` | 0001 | yes | yes (FriendsOverview) |
| Core/Online/SupabaseOnlineService.swift:245 | `send_friend_request` | 0034 | yes | not read |
| Core/Online/SupabaseOnlineService.swift:246 | `accept_friend_request` | 0001 | yes | not read |
| Core/Online/SupabaseOnlineService.swift:285 | `heartbeat` | 0072 (body patched in 0177) | yes | yes (WorldPulse) |
| Core/Online/SupabaseOnlineService.swift:290 | `register_device` | 0016 | yes | not read |
| Core/Online/SupabaseOnlineService.swift:292 | `friend_activity` | 0016 | yes | yes (FriendActivity) |
| Core/Online/SupabaseOnlineService.swift:294 | `pending_settlements` | 0133 | yes | yes ([OnlineSettlementRow]) |
| Core/Online/SupabaseOnlineService.swift:298 | `ack_settlements` | 0019 | yes | not read |
| Core/Online/SupabasePlayerDealsService.swift:89 | `publish_franchise_listing` | 0054 | yes | not read |
| Core/Online/SupabasePlayerDealsService.swift:108 | `withdraw_franchise_listing` | 0054 | yes | not read |
| Core/Online/SupabasePlayerDealsService.swift:119 | `apply_to_franchise` | 0054 | yes | not read |
| Core/Online/SupabasePlayerDealsService.swift:217 | `franchise_market` | 0054 | yes | yes (MarketRow) |
| Core/Online/SupabasePlayerDealsService.swift:260 | `answer_franchise_applicant` | 0054 | yes | not read |
| Core/Online/SupabasePlayerDealsService.swift:273 | `ack_franchise` | 0054 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseSocialTrade.swift:56 | `player_profile_extras` | 0272 | yes | yes (ProfileExtras) |
| Core/Online/SupabaseSocialTrade.swift:63 | `share_company_looks` | 0272 | yes | not read |
| Core/Online/SupabaseSocialTrade.swift:67 | `offer_targets` | 0192 | yes | yes (OfferTargets) |
| Core/Online/SupabaseSocialTrade.swift:71 | `read_private_offers` | 0192 (body patched in 0255) | yes | yes ([PrivateOffer]) |
| Core/Online/SupabaseStore.swift:210 | `store_state` | 0032 | yes | yes |
| Core/Online/SupabaseStore.swift:212 | `store_buy` | 0127 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:215 | `open_boxes` | 0038 | yes | yes |
| Core/Online/SupabaseStore.swift:217 | `xray_scan` | 0063 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:218 | `xray_pending` | 0063 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:219 | `xray_buy` | 0063 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:220 | `claim_free_money` | 0032 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:221 | `confirm_money_claims` | 0032 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:223 | `claim_pass_tier` | 0086 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:226 | `claim_pass_bonus` | 0090 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:228 | `claim_level_gold` | 0086 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:229 | `claim_login_day` | 0086 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:230 | `claim_race_gold` | 0086 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:231 | `claim_challenge_gold` | 0181 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:232 | `take_grant_notices` | 0171 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:233 | `claim_refund_retired` | 0032 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:236 | `quick_sell` | 0032 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:240 | `import_local_store` | 0136 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:242 | `claim_ad_gold` | 0086 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:244 | `claim_mission_gold` | 0086 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseStore.swift:249 | `admin_set_price` | 0038 | yes | raw JSON, fields not checked |
| Core/Online/SupabaseWorld.swift:51 | `election_state` | 0059 | yes | yes (ServerElection; nested parts are JSON the app stored itself, or decoded by hand) |
| Core/Online/SupabaseWorld.swift:56 | `stand_for_election` | 0059 | yes | not read |
| Core/Online/SupabaseWorld.swift:59 | `withdraw_candidacy` | 0011 | yes | not read |
| Core/Online/SupabaseWorld.swift:61 | `country_overview` | 0010 | yes | yes (ServerCountry) |
| Core/Online/SupabaseWorld.swift:64 | `set_country_policy` | 0059 | yes | not read |
| Core/PushAlerts.swift:277 | `register_push_token` | 0084 | yes | not read |
| Core/PushAlerts.swift:281 | `push_plan` | 0180 | yes | raw JSON, fields not checked |
| Features/Founding/StartChoicesLoading.swift:12 | `start_city_supply` | 0232 | yes | yes ([ServerTradeCount]) |
| Features/Founding/StartChoicesLoading.swift:17 | `hold_start_choices` | 0232 | yes | not read |

## Calls whose name or arguments are built elsewhere (5)

| Call site | Function | Defined in | Arguments match | Reply fields match |
|---|---|---|---|---|
| Core/Online/CityServicesOnline.swift:161 | `city_service_call, _advertise, _leave, _bid, _approach, _answer, _mute, _authority_set, _standing, _standing_end, city_agent_ask, _answer, _end` | 0320, 0321 | yes | not read |
| Core/Online/PlayerBusinessMarketService.swift:73 | `withdraw_company_listing, renew_company_listing` | see migrations | yes | yes (status) |
| Core/Online/SupabaseAssociations.swift:195 | `create_player_group, update_group_rules (arguments from rules())` | see migrations | yes | yes |
| Core/Online/SupabaseOnlineService.swift:215 | `share_progress (POST /rest/v1/rpc)` | 0135 | yes | not read |
| Core/Online/SupabaseOnlineService.swift:83 | `view_profile (POST /rest/v1/rpc, account switch)` | 0001 | yes | yes (displayName) |

## Actions sent through run_once (49)

| Call site | Function | Defined in | Arguments match | Reply fields match |
|---|---|---|---|---|
| Core/Online/CityNeighboursService.swift:145 | `player_market_buy` | 0126 | yes | not read |
| Core/Online/FriendPlayModel.swift:472 | `claim_friend_goal` | none (the spec sends its own call) | yes | yes |
| Core/Online/JointVentureCoordinator.swift:320 | `cast_venture_vote` | 0126 | yes | not read |
| Core/Online/LateGameActions.swift:25 | `sponsor_company` | 0315 | yes | yes |
| Core/Online/LateGameActions.swift:44 | `event_create` | 0315 | yes | yes |
| Core/Online/LateGameActions.swift:48 | `event_take_stand` | 0315 | yes | not read |
| Core/Online/PlayerMarketGateway.swift:194 | `place_company_bid` | 0240 | yes | not read |
| Core/Online/PlayerMarketGateway.swift:199 | `withdraw_company_bid` | 0240 | yes | not read |
| Core/Online/PlayerMarketGateway.swift:208 | `agency_accept` | 0291 | yes | not read |
| Core/Online/PlayerMarketGateway.swift:212 | `counter_company_bid` | 0240 | yes | not read |
| Core/Online/PlayerMarketGateway.swift:217 | `answer_company_bid` | 0240 | yes | not read |
| Core/Online/PlayerMarketGateway.swift:237 | `player_market_create` | 0126 | yes | not read |
| Core/Online/PlayerMarketGateway.swift:302 | `player_market_buy` | 0126 | yes | not read |
| Core/Online/PlayerMarketGateway.swift:321 | `player_market_renew` | 0126 | yes | not read |
| Core/Online/PlayerMarketGateway.swift:326 | `player_market_withdraw` | 0126 | yes | not read |
| Core/Online/StoreSession.swift:950 | `place_bid` | 0126 | yes | not read |
| Core/Online/StoreSession.swift:960 | `buy_now` | 0126 | yes | not read |
| Features/Build/CityDealing.swift:129 | `city_lease` | 0203 | yes | not read |
| Features/Build/CityDealing.swift:134 | `city_buy` | 0203 | yes | not read |
| Features/Build/CityDealing.swift:160 | `city_give_up` | 0203 | yes | not read |
| Features/Build/CityPartyPages.swift:123 | `party_gift` | 0305 | yes | not read |
| Features/Build/CityUseChangePage.swift:156 | `use_change` | 0305 | yes | yes |
| Features/Build/FundingModel.swift:159 | `funding_pledge` | 0306 | yes | not read |
| Features/Build/FundingModel.swift:166 | `funding_withdraw` | 0306 | yes | not read |
| Features/Build/LandmarkPages.swift:423 | `landmark_upkeep` | 0315 | yes | not read |
| Features/Build/LandmarkPages.swift:578 | `landmark_supply` | 0315 | yes | yes |
| Features/Build/SharedBuildData.swift:147 | `centre_rent` | 0305 | yes | not read |
| Features/Build/SharedBuildData.swift:159 | `venture_sign` | 0305 | yes | not read |
| Features/Build/SharedBuildData.swift:163 | `venture_sell_city` | 0305 | yes | not read |
| Features/Build/SharedBuildData.swift:167 | `venture_buy_out` | 0307 | yes | not read |
| Features/Build/SharedBuildData.swift:173 | `popup_open` | 0305 | yes | not read |
| Features/Friends/FriendPlayViews.swift:264 | `send_friend_gift` | none (the spec sends its own call) | yes | yes |
| Features/Friends/FriendsScreen.swift:350 | `send_friend_request` | 0126 | **was no, fixed** | not read |
| Features/Friends/FriendsScreen.swift:358 | `accept_friend_request` | 0126 | **was no, fixed** | not read |
| Features/Friends/FriendsScreen.swift:376 | `drop_friend_request` | none (the spec sends its own call) | yes | yes |
| Features/Friends/PlayerProfileView.swift:87 | `report_player` | none (the spec sends its own call) | yes | yes |
| Features/Friends/PrivateOffersModel.swift:64 | `make_private_offer` | 0192 | yes | not read |
| Features/Friends/PrivateOffersModel.swift:82 | `answer_private_offer` | 0192 | yes | not read |
| Features/JointVentures/JointVenturePartnerShares.swift:92 | `cast_venture_vote` | 0126 | yes | not read |
| Features/Market/MarketExchangeLive.swift:330 | `cancel_exchange_order` | 0126 | yes | not read |
| Features/Market/MarketOrderTicket.swift:807 | `place_live_order` | 0126 | yes | yes |
| Features/Marketplace/MarketplacePlayers.swift:209 | `market_buy` | 0126 | **was no, fixed** | yes (id) |
| Features/Marketplace/MarketplacePlayers.swift:213 | `market_offer` | 0126 | **was no, fixed** | yes (id) |
| Features/Marketplace/MarketplacePlayers.swift:288 | `market_withdraw` | 0126 | **was no, fixed** | yes (id) |
| Features/Marketplace/MarketplacePlayers.swift:296 | `market_answer` | 0126 | **was no, fixed** | yes (id) |
| Features/Marketplace/MarketplacePlayers.swift:302 | `market_respond` | 0126 | **was no, fixed** | yes (id) |
| Features/Marketplace/MarketplacePlayers.swift:318 | `market_list` | 0126 | **was no, fixed** | yes (id) |
| Features/Marketplace/MarketplacePlayers.swift:355 | `market_cancel` | 0126 | **was no, fixed** | yes (id) |
| Features/World/CivicModels.swift:345 | `cast_ballot` | 0126 | yes | not read |

## Tables, edge functions and storage

| Call site | What | Defined in | Request matches | Reply matches |
|---|---|---|---|---|
| Core/Online/SupabaseJointVenture.swift:37 | table `venture_invites` | migrations | yes (columns) | yes |
| Core/Online/SupabaseJointVenture.swift:78 | table `venture_buybacks` | migrations | yes (columns) | yes |
| Core/Online/SupabaseOnlineService.swift:117, 129 | table `save_blobs` | migrations | yes (columns) | yes |
| Core/Online/SupabaseOnlineService.swift:258, 302 | table `friendships` (delete) | migrations | yes | not read |
| Core/Online/SupabaseOnlineService.swift:265, 271 | table `blocks` | migrations | yes | not read |
| Core/Online/SupabaseOnlineService.swift:280 | table `reports` | migrations | yes | not read |
| Core/Online/SupabaseOnlineService.swift:170 | function `attest` | supabase/functions/attest | yes | yes |
| Core/Online/SupabaseOnlineService.swift:189, 193 | function `apple-revoke` | supabase/functions/apple-revoke | yes (action, code) | not read |
| Core/Online/SupabaseStore.swift:246 | function `store-purchase` | supabase/functions/store-purchase | yes (jws) | fields not checked |
| Core/Online/SupabaseFeedback.swift:14, 40 | storage bucket `feedback` | migrations | not checked | not checked |
