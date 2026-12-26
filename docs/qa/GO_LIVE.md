# Server go-live list

This list belongs to the commit it is in: it is written from the files of that commit before every push.
Live today: every migration up to 0185, plus 0189, 0190 and 0191 (146 files). To apply at go-live, in this order: 162 files.

## Order of the go-live
1. The Mac proves this commit: compile, start, old save, fresh start, five tabs, Next day.
2. The full SQL suite is green on this commit, and the upgrade rehearsal (the 146 live files, then the list below) passes.
3. Migrations below, in order, in one run of supabase-migrate, which takes a backup first. The job applies every file in the folder.
4. Edge functions, after the migrations: store-purchase, store-notify, send-push, apple-revoke, admob-ssv, attest.

## Cautions
- 0240_company_bids.sql drops buy_company_listing and gives publish_company_listing new arguments. Build 74 calls the old ones and can no longer list or buy a company after go-live; build 75 and later send the new ones. It is the only function build 74 or 75 names whose name, arguments, result type or grant changes in a breaking way.
- store-purchase no longer refuses a purchase made for another account token; the server decides instead (0365_guest_plans.sql and 0439_plan_follows_recreated_account.sql). Deploy store-purchase only after both are live.
- store-notify calls restore_purchase for a reversed refund (0440_refund_reversed.sql). Deploy after 0440.
- send-push reads the page of a push (push_outbox.page, 0270_new_feature_pushes.sql). Deploy after 0270.
- apple-revoke keeps and retries unrevoked tokens in apple_revocations (0455_apple_revocations.sql). Deploy after 0455.
- admob-ssv ignores rewards for ad units not listed in the secret ADMOB_AD_UNITS; without the secret it accepts 9022681069, the app's rewarded unit in project.yml.
- _shared/apple_jws.ts wants exactly three certificates; store-purchase, store-notify and attest bundle it, so all three are redeployed.
- 0201_city_data.sql, 0296_store_catalog.sql and 0297_store_catalog.sql are generated files that empty and refill their tables; 0297 replaces 0296.
- Files changed after they were first written, never live, so they apply as they are: 0355_city_work.sql, 0403_one_dividend_per_window.sql, 0461_agents_let_homes_and_sender_rating.sql.
- Edge functions that differ from the live game's code: _shared, admob-ssv, apple-revoke, send-push, store-notify, store-purchase; shared code: admob_ssv.ts, apple_jws.ts, apple_jws_test.ts.
- Numbers not used from 0400 on: 0423 to 0429, 0436, 0443 to 0449, 0452 to 0454, 0458 to 0459, 0463 to 0464, 0467 to 0474, 0481 to 0484, 0486 to 0489, 0493 to 0494, 0496, 0498 to 0499, 0503 to 0504, 0507 to 0509, 0513 to 0514, 0517 to 0519, 0521 to 0529, 0531 to 0539, 0544 to 0549, 0552 to 0554, 0558 to 0559, 0561 to 0564.

## Migrations in order
  1. 0192_private_offers.sql
  2. 0193_board_history.sql
  3. 0194_fines_fees_boards_game_money.sql
  4. 0195_goods_prices_match_the_game.sql
  5. 0197_profile_extras.sql
  6. 0198_farm_factory_goods.sql
  7. 0200_city_tables.sql
  8. 0201_city_data.sql
  9. 0202_city_layout.sql
 10. 0203_city_actions.sql
 11. 0204_city_replaces_land_claims.sql
 12. 0205_market_item_prices.sql
 13. 0206_market_item_quotes.sql
 14. 0207_city_zones_rules.sql
 15. 0208_city_live.sql
 16. 0232_start_city_supply.sql
 17. 0240_company_bids.sql
 18. 0250_homes.sql
 19. 0253_home_flips.sql
 20. 0254_home_loose_ends.sql
 21. 0255_property_sales.sql
 22. 0256_place_sales.sql
 23. 0257_forced_and_sealed_sales.sql
 24. 0260_new_trade_equipment_prices.sql
 25. 0261_city_trades_new.sql
 26. 0270_new_feature_pushes.sql
 27. 0271_feature_usage.sql
 28. 0272_company_look_sign.sql
 29. 0280_world_economy.sql
 30. 0281_trade_between_countries.sql
 31. 0282_trade_export_indexes.sql
 32. 0290_agencies.sql
 33. 0291_agency_orders.sql
 34. 0295_store_sets_club.sql
 35. 0296_store_catalog.sql
 36. 0297_store_catalog.sql
 37. 0300_together_base.sql
 38. 0301_together_centres.sql
 39. 0302_together_joint_building.sql
 40. 0303_together_places.sql
 41. 0304_together_social.sql
 42. 0305_together_gates.sql
 43. 0306_together_funding.sql
 44. 0307_together_owner_rounds.sql
 45. 0308_together_backers.sql
 46. 0310_late_game_rules.sql
 47. 0311_helpful.sql
 48. 0312_sponsorship.sql
 49. 0313_landmarks.sql
 50. 0314_hosted_events.sql
 51. 0315_late_game_calls.sql
 52. 0316_museum_visits.sql
 53. 0320_city_services.sql
 54. 0321_city_service_deals.sql
 55. 0330_fair_time.sql
 56. 0331_fair_money.sql
 57. 0332_fair_boards.sql
 58. 0333_fair_friends.sql
 59. 0334_fair_pass.sql
 60. 0340_place_averages.sql
 61. 0341_property_company_look_averages.sql
 62. 0345_building_floors.sql
 63. 0346_building_actions.sql
 64. 0350_together_app_reads.sql
 65. 0351_together_bargain_age.sql
 66. 0352_together_social_pushes.sql
 67. 0353_standing_deals.sql
 68. 0354_together_phone_reads.sql
 69. 0355_city_work.sql
 70. 0360_late_game_pushes.sql
 71. 0361_late_game_app_reads.sql
 72. 0365_guest_plans.sql
 73. 0370_company_team_stays.sql
 74. 0375_look_market.sql
 75. 0380_city_street_votes.sql
 76. 0385_road_traffic.sql
 77. 0386_road_projects.sql
 78. 0390_text_filter.sql
 79. 0391_moderation.sql
 80. 0392_game_name.sql
 81. 0395_funding_pages.sql
 82. 0397_deleted_words.sql
 83. 0400_week_allowance_per_day_base.sql
 84. 0401_broke_buyer_does_not_stop_trading.sql
 85. 0402_guests_hold_no_gold.sql
 86. 0403_one_dividend_per_window.sql
 87. 0404_market_buyer_pays.sql
 88. 0405_market_one_asset_once.sql
 89. 0406_market_listing_privacy.sql
 90. 0407_auction_bid_holds.sql
 91. 0408_city_money_is_game_money.sql
 92. 0409_city_sold_once.sql
 93. 0410_city_auctions_hold_up.sql
 94. 0411_city_sealed_and_twins.sql
 95. 0412_social_money.sql
 96. 0413_social_abuse.sql
 97. 0414_social_text.sql
 98. 0415_no_links_in_titles.sql
 99. 0416_refund_frees_held_bids.sql
100. 0417_xray_guarantee_once.sql
101. 0418_guests_stay_out_of_shared_things.sql
102. 0419_agreed_prices_machine_models_backed_supply.sql
103. 0420_event_pushes.sql
104. 0421_owner_health.sql
105. 0422_project_pushes.sql
106. 0430_road_venture_places.sql
107. 0431_goods_deal_fee_game_money.sql
108. 0432_city_link_holding.sql
109. 0433_company_hidden_debt.sql
110. 0434_company_sale_stock.sql
111. 0435_sales_tick_survives.sql
112. 0437_road_tax_from_fleet.sql
113. 0438_recent_purchase_hold.sql
114. 0439_plan_follows_recreated_account.sql
115. 0440_refund_reversed.sql
116. 0441_app_review_sandbox_window.sql
117. 0442_friend_weeks_from_the_engine.sql
118. 0450_city_service_lapsed_jobs.sql
119. 0451_clubs_for_company_grant.sql
120. 0455_apple_revocations.sql
121. 0456_home_flip_prices.sql
122. 0457_home_places.sql
123. 0460_museum_loans.sql
124. 0461_agents_let_homes_and_sender_rating.sql
125. 0462_company_card.sql
126. 0465_report_authors.sql
127. 0466_storefront_rules.sql
128. 0475_townsfolk.sql
129. 0476_townsfolk_money.sql
130. 0477_townsfolk_profiles.sql
131. 0478_townsfolk_services.sql
132. 0479_townsfolk_renting.sql
133. 0480_townsfolk_bidding_and_hours.sql
134. 0485_place_looks.sql
135. 0490_service_job_poster.sql
136. 0491_centre_shop_rents.sql
137. 0492_funding_friend_towns.sql
138. 0495_museum_likes.sql
139. 0497_company_first_seen.sql
140. 0500_export_arrival.sql
141. 0501_import_freight_and_duty.sql
142. 0502_warehouse_floor_area.sql
143. 0505_import_quotes.sql
144. 0506_world_event_length.sql
145. 0510_auction_highest_bid.sql
146. 0511_rankings_waiting_moves_and_race_stake.sql
147. 0512_city_shop_tax_figures.sql
148. 0515_city_tram_opening.sql
149. 0516_city_raw_goods_land.sql
150. 0520_rent_by_game_month.sql
151. 0530_listed_goods_are_held_back.sql
152. 0540_rebuild_game_weeks.sql
153. 0541_road_notice_real_days.sql
154. 0542_landmark_paid_until.sql
155. 0543_supply_real_days.sql
156. 0550_second_location_feature_level.sql
157. 0551_city_job_supply.sql
158. 0555_rival_lists.sql
159. 0556_rivals_open_and_close.sql
160. 0557_service_jobs_quiet_city.sql
161. 0560_city_service_posting.sql
162. 0565_city_functions_joined.sql
