# Characters from parts (night job, 26 Dec 2026)

Includes claude/w-79-join (merged 26 Dec).

## Built
- Composer: `native/Engine/Sources/CharacterArt`, a Swift port of `avatar2/tools/compose.py`. Drawings packed by `native/tools/art/character_pack.py` into `Resources/Content/art/character`.
- One composer and one cache (`Design/CharacterPictures.swift`) behind `HalfBodyAvatar`, `AvatarHead` and the player card still. The old composer, the drawn-in-code fallback and the 585 old pictures are removed.
- Old faces and hairstyles map to the new people and styles from SET.json. Ids, ownership and the look code are unchanged, so nothing owned changes.
- Mood: smile on a day with more profit than every stored day (up to 30, at least 8), proud on the day of or after a net worth milestone and on the new rank popup, worried while the money trouble screen applies, calm otherwise. Shown on the Home face and the rank popup. The day report shows no character.
- My look has a fourth choice, Extras: trimmed beard (male bodies), 3 glasses, 5 hats and caps, 2 scarves, all free, and 6 work hats. One per kind, Take off removes it. Work hats are earned and cannot be traded.
- Sizes: 8.2 MB of drawings added, 5.1 MB of old pictures removed, net 3.0 MB.

## Proof
- `CharacterArtTests` (Linux, 12 tests, passed): stacking order, hair colours and placement numbers for all 18 people against `reference.json` from compose.py; every old id resolves; mood and work hat rules.
- 18 full characters composed by the Swift code against compose.py: mean colour difference 1.3 to 3.7 of 255 at 0.75 and 1.3 to 3.5 at 0.25.
- Mac compile (`which=build`): run 51909549802, success. Later commits change tests only; their proof runs compiled the app.
- Mac tests: `CharacterPictureTests` (8 characters drawn by the app against the reference, run 51909552401), `IdentityTests`, `PageWidthTests`, `LookMarketTests` (run 51916422982, 44 tests, 0 failures), `CharacterScreenTests` (run 51926873239).
- Pictures from the Mac: Home, Profile, My look with each of the four choices (runs 51893841635 rerun, 51909552401, 51916422982); Extras worn, a friend's profile and ranking rows are the app's own views hosted by `CharacterScreenTests` with sample players (run 51926873239), not a signed-in account.
- SQL: every file in `supabase/tests` against all migrations including 0596 passed on a local database except `admin_reset.sql`, which fails the same way without 0596. `look_market.sql`, `look_market_race.sql` now trade a drawn outfit.
- Not filmed to the end: tapping "Wear it" in Extras on the running app; the UI test runs past the 10 minute limit of one film.
- App tests that fail on claude/w-79-join's own code and were not changed: `OneWayLookTests` testCompanySettingsLeadsToTheLookOnlyWhenTheBrushIsGone and testMyLookHoldsEveryPartOfThePlayer (the `cosmeticTryOn` line), `StoreOneWayInTests` testClothesAreWordsAndTheRaceIsInRankings.
- In My look the small clothes tiles cut the top of a tall hat.

## Outfits without a drawing (217 ids)
The list: `Engine/Sources/Simulation/Resources/Content/cosmetics/undrawn.json`, written by `native/tools/art/character_undrawn.py`. Run it again when outfits are drawn, then regenerate or add a migration.

Closed in the app and engine (the app chooses): offline boxes and event boxes, Store rotation, deals, prices, collection shelf, level, rank and goal rewards, Battle Pass claims and season settlement, look market buying and bidding. Level, rank and goal outfits a save had already reached are kept (taken once, on first launch).

Closed on the server only when `supabase/migrations/0596_undrawn_outfits.sql` is applied (not applied): paid and free boxes, daily deals, season picks, the shelf, `store_buy`, pass claims and settlement, look market buys and new bids. `supabase/tests/undrawn_outfits.sql`.

Until it is applied the live server can still give them:
- Boxes, chance per cosmetic-capable prize for a player who owns none of them: free 4.8%, cabinet 9.9%, grand 9.1%, elite 16.3%, event basic 22.5%, event premium 24.0%, event elite 30.6%, card boxes 0%. These are the winter event sets, live on 26 Dec 2026. The app's own chance page describes the filtered pool, so for server boxes it is wrong until the migration is applied.
- Season 1 pass, when the season closes: rewards earned and not claimed are added by the server. Undrawn ones are free tier 33 and premium tiers 17, 27, 30, 31, 34, 37, 41, 44, 47. The app now refuses to claim them during the season.
- Deals and the shelf: 31 of 125 deal items and 2 of 6 shelf items on 26 Dec. The app hides them and cannot buy them; a build 77 phone can.
- Gift codes and admin grants give whatever the operator puts in them.

Owned ones stay owned, can be worn and changed away from, and can be listed. Conflict: a listing of an undrawn outfit is not shown to buyers in this build, and after 0596 nobody can buy or bid on it. It can be listed but in practice not sold until it is drawn.

## Not done
- The 29 hats, masks, glasses and necklaces for gold (Store and boxes) are not offered. They need a new item kind, server catalogue rows, a migration with SQL test and trading; none of that was written. Their drawings are packed. Necklaces are therefore not wearable yet.
- Load time and memory were not measured on a phone. On this Linux machine a character takes 0.05 s at head size and up to 0.6 s at the largest size.
- `supabase/tests/admin_reset.sql` fails on the local database the same way with and without 0596.

## Choices to confirm
- Worn extras are saved beside the 4-part look code (`wr=` in the shared code), so older builds still read the look. SET.json suggested putting them inside the code.
- Work hat: a company of that trade open at least 4 weeks with reputation 55 or more. Clinic means dental, physio or vet; farm means farm or vineyard. Once earned it stays.
- Free extras are the common items in SET.json.
- The tab is named Extras.
- My look shows more of the space above the head, so tall hats and hair are not cut; the figure area is a little taller.
- Trimmed beard only on male bodies.
