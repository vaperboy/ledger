# Battle Pass, direction A "The Road"

Branch claude/w-80-pass. Drawings: review79/battlepass-1 and battlepass-3. battlepass-2 is not built.

## Built
- Goals > Battle Pass: season name and days left, the tier 50 prize pill, one reward on top, "Tier n of 50" with points and today's play points, the sideways road with a free and a pass row, "Box chances and rules", Claim all, and "Get the pass" with the App Store price.
- Reward page (tap any reward): your character wears the outfit, what stands between you and it, the season's other outfits, Claim, Use or Get the pass.
- Tier 50 page: the grand prize, and what free players get.
- Get the pass page: one page, reached from the pass and from the Store's pass row. Two offers with the number of pass rewards each opens now, what both give at once, box chances, restore, terms, privacy.
- Last 7 days with rewards waiting: red days pill, warning card, the waiting rewards as large tiles, the tier 50 row, Claim all.
- Goals (both Missions and Battle Pass) now takes the colours and picture of the player's backdrop, as the drawing shows. Before it had its own Goals picture.

## Differs from the drawing
- "tier", not "step".
- Reward names are the real ones from the season file ("Rose silk jacket", not "Rose jacket").
- The outfit count on the buy page says how many are drawn and how many are still being drawn, instead of "15 outfits".
- The buy page keeps the box terms and odds line, Restore purchases, Terms and Privacy under the button.
- The claim-all confirmation sheet stays, as claiming worked before.
- After tier 50 the bonus track card stays.
- "Your season rewards" is one row that replaces the old Collection tab.
- In the last 7 days with nothing waiting, the normal road shows with the warning card.

## Removed
Track and Collection tabs, the old hero and next-reward cards, the old track component, the Store's own pass shelf (see native/plans/REMOVALS.md).

## Rewards with no drawing of their own
They show their two real colours as a round swatch, their real name, and a line saying the drawing is not ready. They cannot be claimed until drawn, as before. The list is Content/cosmetics/undrawn.json.

Season 1 (10): tier 17 Dusk velvet jacket, 27 Ocean captain's coat, 30 Season 1 crown robe, 31 Magnate-green blazer, 33 (free) Magnate clerk vest, 34 Foundry grey coat, 37 Midnight founder suit, 41 Brass-button jacket, 44 Ink and gold waistcoat, 47 Chairman's overcoat. All pass row except 33.

Season 2 (17): 1 free Sprout apron, 1 Mint cardigan, 2 Painted-egg smock, 6 Spring plus jacket, 12 Lilac blouse, 30 free Fair-day coat, 30 Spring crown robe, 31 Daffodil raincoat, 33 free Greenhouse smock, 34 Tulip wrap jacket, 37 Blossom brocade jacket, 40 free Meadow knit, 41 Hare-stitch cardigan, 44 Fair-market linen suit, 47 Orchard gala coat, 50 free Spring finisher coat, 50 Blossom-crown mantle.

Season 3 (24): 1 free Deck-shoe polo, 1 Azure linen suit, 2 Sailor stripe top, 6 Coral polo blazer, 9 Harbour windbreaker, 11 Sunset silk shirt, 12 White regatta jacket, 13 free Terrace shirt, 17 Marina evening jacket, 22 Terracotta linen coat, 26 Yacht-club blazer, 27 Casino-night tux, 30 free Riviera finisher blazer, 30 Riviera crown suit, 31 Pastel seersucker, 33 free Striped boat tee, 34 Cabana robe, 37 Cannes gala jacket, 40 free Linen resort shirt, 41 Sand-dune kaftan, 44 Sapphire dinner jacket, 47 Millionaire's white tux, 50 free Riviera season coat, 50 Sunset yacht robe.

## Checked
- Proof run 52002094836: 38 app unit tests (SegmentInkTests, PageWidthTests, StoreOneWayInTests) pass; F95, F95b, F95c ran to the end and saved eight pictures: road (owner and free), claim sheet, after claiming, reward page, step 50 prize, buy page, last 7 days. The proof job itself is red because the video recording came out empty on all three.
- Linux engine tests for the season pass, plan unlock, season bonus and cosmetics passed before the joins.
- Four engine tests failed the same way with and without this work: StoreOldSaveTests (3 assertions) and GoldenSaveGeneratorTests. Not re-run since.
- design-guard passes.

## Not checked
- The full-width Buy button was changed after those pictures; it is only compiled.
- Other backdrops than the pink one, large text, small phones, a real iPhone.
- Buying was not tried against StoreKit.
- In proof run 51956072917 HomeInboxFaultTests.swift:74 and :157 failed (code outside this part); not re-run since.
- which=check (older Xcode) stops at Features/Founding/FoundingDetailsSheet.swift:113, outside this part.

## Open questions for the owner
1. An undrawn reward that was reached is still not paid when the season ends (old rule). Should it be kept for later instead?
2. The pass is sold while 9 of its 15 season 1 outfits are undrawn. Draw them before selling?
3. Walnut waistcoat and Brass-button vest look alike, and card.gilt and card.p.gilt share a picture (from the drawer's notes, not changed).
4. The box odds page says "You win it, you never buy it" while the pass holds boxes. Change the line?
5. Season 1 starts on 1 January 2027; before that the page counts the days to its end, as before.

## After the join (coordinator's list, 26 Dec)
- Chosen small tab on a player backdrop: dark ink on the backdrop's button colour (MBSegmented, so every page). SegmentInkTests computes both inks on all 26 backdrops.
- PASS label sits above the pass cards; road cards are wider and shorter, the spotlight smaller; "Advisor: patience pays" reads "Patience pays" on the road (full name on the reward page).
- Days left use the real-days wording on the pass page and the Goals card. Season 1: 1 Jan 2027 plus 90 days; "96" today counts the 6 days before it starts.
- A free player with rewards waiting scrolls a little to reach "Get the pass" under the Claim button.
- In the last 7 days the page shows three waiting rewards and how many more, so Claim stays on screen.
- Test events season.ready, season.pass, season.last (there was no handler for season.ready, so F95 could not pass before). Films F95, F95b, F95c keep still pictures.

## Open question
- The coordinator asked for "Step" instead of "Tier". The session brief says the player word is "tier", as in the App Store product "Season Pass + 10 tiers". Left as "tier" until the owner says otherwise.
