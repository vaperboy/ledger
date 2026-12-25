# Store

Branch `claude/w-m-store`, joined with claude/next-build and claude/w-m-crash on 25 Dec. The app has not been compiled; only a Swift parse of the changed app files, design-guard and keep-guard were run. In the engine one unused text was removed (`Monetisation.paywallTitle`). No XCTest or UI tour was run.

## One page and one way in (D122, D123): the rows of "store"

| Row in docs/qa/ONE_WAY_IN.md | State |
|---|---|
| Premium pass page | Done. Its steps, terms and prizes are on Store > Plans and pass > Season Pass. "See premium" in Goals opens that page |
| Paywall and its host | Done. "No ads for a day" is on Plans. The legal links and the starter offer stay, in `StarterOffer.swift` |
| Buying in the try-on | Done. The try-on only shows. `StoreLookPage` shows the price, box chance, "See it on" and more looks, and is the one item page for the Store, My look and box prizes |
| StoreBeyond shelf | Already gone |
| "Clothes and hair are in My look" | Done. Words, no link |
| Free gold race row | Done. Opens Rankings > Friends. Rankings opens later than the Store, so until then the row opens the Friends page |
| Gold door on the front | Done. Gold packs are sold there instead |
| Gold amount opens the Gold page | Done, everywhere the amount is a button |
| Supporter club row | Done. This and next month's flair are on the Plus page |
| Second link to the Battle Pass | Done. A tap on a prize shows the prize |
| Odds sheet | Done. One page per box, `StoreBoxChances.swift`: full table, "Only in this box", worth, guarantee counter |
| "The chances of all boxes" | Done. Goes back |
| Dead code: lock path, PieceGrid, ArtifactRow, StoreRow targets, RarityTag | Done. featuredMiddle and backgroundsHeading are in use and stay |
| Store > More shows the renewal date and the result of Restore | Done. The date is in the plan row; the result is the "Purchase" card that opens over the page |
| Settings: Manage and Restore | Not done here: the phone part owns that card. "See plans" is gone |
| docs/qa/OLDER_MOCKUPS.md | It has no "store" heading, so no gaps to build |

Changed for the player: a tap on Today only, Season picks or a collection opens the item page instead of buying at once. Buying asks first only above 500 gold, the rule of the whole game. Sets and bundles are still bought where they stand.

Tests: StoreOneWayInTests, NavStoreTests, BoxOddsShownTests, StoreShelfTests. Written or changed, not run.

Second check (by reading the code, not run): what the removed pages could do was looked up again. Put back: "Get free gold" when an item costs too much, and the premium rewards that wait, shown after buying the pass too (before, only while it was not bought). LookTests still named the removed member card, so the app tests would not have compiled; that test is gone. The gold amount no longer acts as a button on the three places where it opens nothing (box opening, set offer, Gold page).

## First stage, screen by screen

| Screen | State |
|---|---|
| Front, event day | Rebuilt after round2-home-group-profile-company-store-5 and -6 (D121). Event hall with turning rays and snow (Winter Gala and the alpine event only), the player in a top outfit of the event (Winter Gala: monarch robe, ice palace hall, snowflake star, bells, ballroom and frost cape, as drawn), four floating prizes of the event, the chosen chest, number of prizes and real days left, three sizes with prices, chances, one open button, boxes row. Below: cards, home backgrounds, today only, gold, season pass, More |
| Front, quiet day | Approved pictures 6a and 6b. The player with gold rays behind three chests with prices. Nothing waiting: "No event today", "See every prize" beside the line, chance bar, "Open for N gold". Boxes waiting: chance bar and "Rare or better" under each chest, "Open N boxes" |
| Boxes | Built. Gold bar with "Open all", list rows with price, "Next event" |
| Looks | Built. "You wear ..." or "You use ...", owned first, coloured foot on backdrop tiles |
| One backdrop or bank card | Built (`StoreLookPage`): yours, for sale, only won. "See it on" opens the try-on, which only shows. More looks of the same kind are at the bottom |
| Plans and pass | Built. Ticket art, reward headline, bar, "Collect it", rewards row, four price rows. Season Pass row opens the one Season Pass page with its terms |
| Plus page | Built. Trial headline, period switch, checklist, one button, terms and privacy |
| Box and gala page | Built in part. Gala headline and end time, four prizes with "All N", gold pill with plus, one rules row. Order of chest and tiers as before |
| More | Built. Chance table with chevrons and dividers, "All the rules", restore, terms, privacy, renew, feedback row. Ends there, as in both approved pictures |
| All the rules | Built (`StoreRulesPage`) |
| Free gold | Built. Five ways, yellow ad bar, Supporter box |
| Gold | Built. Ad line, "more gold" comparison on the packs |
| Swap | Built. Pack names, gold to money line |
| Not enough gold | Built in part. Picture and price sentence from a box, "Get free gold" row, still a sheet |
| Won, several boxes | Built in part. One prize at a time with "Prize N of M", "Next prize", "Skip to the end", then the old full result |
| Logo, banner, name pages in the `store` mockup folder | Not this part. They belong to the look builder and are not on this branch |

## One way in from the front

| On the front | Opens |
|---|---|
| Event picture | The event's box page |
| Boxes row | Boxes |
| Cards | Looks, bank cards |
| Home backgrounds | Looks, backgrounds |
| Today only | Looks, offers |
| Gold amount on top | Gold |
| Gold packs | The purchase itself |
| Season pass band | Plans and pass |
| Free gold | Free gold |
| More | Chances, rules, restore, help |

The front opens boxes and sells gold packs. The gold amount at the top opens the Gold page. These second ways were taken out: the event card on Boxes, "More free gold" on the Gold page and the wardrobe door in More (the Looks page only says so), and the doors at the bottom of More to homes, other players' looks and cars (Phone: Marketplace and Luxury).

Overlap that remains: the three quiet-day chests open the same box pages as the Boxes list, as drawn in 6a and 6b. The tabs on the Looks page reach the other two parts of Looks.

## Motion on the front

Rays and snow are pictures drawn once and moved by the system. They stop when scrolled away, on another tab, under a covering page, during the day change and in the background, and stand still with Reduce Motion. Speed on a phone is not measured.

## Tests for the front

StoreFrontTests (prizes, days left, snow, gold sizes, looks, boxes row, pass mark, one way in) and PageWidthTests (every section at five widths, also with the largest text). Written, not run: they need the Mac.

## Second stage, not built

| Sheet | State |
|---|---|
| Opening: single prize page, set complete page, company chooser page | Old layout |
| Auction page, auction rules, listed state | Old listing card |
| Failure pages 5a to 5d | Old stage texts |
| Popups: buy confirm, it is yours | Old popups |
| Chances page per box, worth pages with guarantee bars | Built (`StoreBoxChances.swift`) |

## Faults

| Fault | State |
|---|---|
| 14, 155, 156, 159 | Fixed. 155, 156 and 159 in StoreWordsTests; 14 has no test |
| 153 | Fixed, StoreWordsTests |
| 161 | Fixed in the plan row, no test |
| 163 | Store loads at start and the gold pill shows no figure until loaded, no test |
| 164 | Fixed, StoreWordsTests |
| 162, 172 | Not fixed, the pictures need to be redrawn |
| 170 | Not checked |
| 259 | The old hero it was about is replaced, no test |

## Differs from the pictures

- The front: the heading over the backgrounds is "Home backgrounds" (fault 151), not "Your Home could be here". The gold and pass bands end with a line that says what is behind them. The boxes row stays when no box is waiting and says "All boxes and card packs". First purchases show the doubled gold (D111).

- The second plan is named "Plus for life" (D111), the picture says "Magnate Pro".
- The Plus page lists the real perks, seven lines, not the five drawn.
- Free gold rows have no pictures. Mission limit figures are not shown, the app does not know them.
- Gold keeps restore, terms and privacy at the bottom. Packs are the three column tiles.
- Looks bank card tiles have no coloured foot.
- "Not enough gold" from an item that is not a box has no picture.
- Founder price row says "Season 1 only, 2 500 gold".

## Where a compile error is most likely

StoreFront.swift, StoreHero.swift, StorePages.swift, StoreLookPage.swift, MBStoreKit.swift, ProPlans.swift, BoxStage.swift (one prize at a time), BoxView.swift.

## Not checked

Fit on 17e and 18 Pro Max, large text, PageWidthTests with the new rows, the UI tours that were moved to the doors.
