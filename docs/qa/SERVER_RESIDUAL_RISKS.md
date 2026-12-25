# Server: what an edited app can still do, and what limits it

The game runs on the phone and reports results. The server cannot prove them, so each is bounded. Limits are rows in `public.player_market_rules` (NOK base).

| Risk | What bounds it |
|---|---|
| Invented cash moved online | `wallet.deposit_day_nok` 250,000 a day, or `wallet.deposit_day_share` 2% if larger; `wallet.max_balance_nok` 100 billion |
| Invented weekly profit and net worth (see the rule below) | `week.profit_base_nok` 20,000 plus `week.profit_share` 1.5% of the day's opening net worth per game week; `week.per_day` 1040 weeks a day. At the full 1040 weeks this is still about 16 times a day |
| Invented holdings (buildings, machines, stock) sold to computer buyers, exports or players | `holdings.register_day_nok` 5,000,000 a day or `holdings.register_day_share` 5%; `holdings.item_max_nok` 5 billion an item; `band.low` 0.5 to `band.high` 2 on listing prices |
| A made-up machine registered as an expensive model | The same registration limits; a stored model cannot be changed later |
| Invented company value in a sale or venture | `company.band_low` 0.5 to `company.band_high` 1.5; `company.sales_week` 3; `company.pair_days` 30; `company.min_age_weeks` 26; `value.nw_multiple` 3; `venture.call_cap_share` 0.25; `venture.max_per_chair` 3 |
| Two accounts of one person, different phones | Price bands above; `home.band_low` 0.85 to `home.band_high` 1.2 with `home.sales_week` 5 and `home.pair_days` 30; `look.pair_max` 3 per `look.pair_days` 30; `agency.pair_cap` 750,000 and `agency.week_cap` 1,000,000 |
| New or re-created accounts for start money and daily claims | Value leaves them only through the limits above; company bids and agencies need an older account (`agency.min_age_days` 4) |
| Rankings, friend races, goal and mission gold rest on reported scores | Weekly caps on race and challenge gold; boards need `board.min_days` 7 and `board.min_game_weeks` 26 |
| Gold from ads without watching one while `ad_verification` is off | The daily ad limit; turn verification on once AdMob callbacks are confirmed |

## The weekly allowance, exactly

Decided by the owner: a high ceiling per real day.

- At the first sync of a UTC day the server notes the player's net worth on the server (never below 0).
- Each new game week reported that day may add at most 20,000 (`week.profit_base_nok`) plus 1.5% (`week.profit_share`) of that noted figure.
- At most 1040 (`week.per_day`) game weeks count in one UTC day.
- The noted figure does not rise during the day, so splitting a report into many does not compound.
- Money the server itself paid in and the player claimed back (`money_claims`) is allowed on top.
- At the full 1040 weeks this is still about 16 times the noted net worth in one real day.
- An honest, very active player who grows faster than 1.5% a week through a long day can be held back. This is accepted.

## Needs a decision, no limit today

- A purchase refunded after its gold was traded away leaves the debt on the refunding account only, and deleting the account removes it.
- `city_build`, `land_claim` and `land_confirm` trust the app to charge; land is bounded by `land.claim_day` 40 and `land.max_m2`, not by money.
- `road_vehicle_tax` adds what the app reports, up to 50,000 a period, without charging anyone.
- Race and goal scores would need the server to compute them.
- An Apple identity moved from one account to another does not link the two while the Apple gate is off.
- Partners of a deleted account can still take back up to what they paid into a venture without the departed chair being charged.
- `sale_repossess` on your own listed home turns a binding auction into a forced sale.
- A seller can block an auction winner during the payment window and unblock before it ends; the winner loses the down payment.
- Leasing an eligible place before anyone has bid skips sealed bidding.
- `join_club` does not check that the company exists (50 memberships at most).
- `track_events` and `report_crash` have no rate limit.
- The text filter misses stretched spellings.
- Belgium and Netherlands blind paid boxes are blocked by the app only.
