# Store

Branch `claude/w-m-store`, joined with claude/next-build on 25 Dec. The app has not been compiled; only a Swift parse of the changed app files, design-guard and keep-guard were run. The engine was not changed. No XCTest or UI tour was run.

## First stage, screen by screen

| Screen | State |
|---|---|
| Front, event day | Rebuilt after round2-home-group-profile-company-store-5 and -6 (D121). Event hall with turning rays and snow (Winter Gala and the alpine event only), the player in a top outfit of the event (Winter Gala: monarch robe, ice palace hall, snowflake star, bells, ballroom and frost cape, as drawn), four floating prizes of the event, the chosen chest, number of prizes and real days left, three sizes with prices, chances, one open button, boxes row. Below: cards, home backgrounds, today only, gold, season pass, More |
| Front, quiet day | Approved pictures 6a and 6b. The player with gold rays behind three chests with prices. Nothing waiting: "No event today", "See every prize" beside the line, chance bar, "Open for N gold". Boxes waiting: chance bar and "Rare or better" under each chest, "Open N boxes" |
| Boxes | Built. Gold bar with "Open all", list rows with price, "Next event" |
| Looks | Built. "You wear ..." or "You use ...", owned first, coloured foot on backdrop tiles |
| One backdrop or bank card | Built (`StoreLookPage`): yours, for sale, only won. "See it on" opens the old try-on. "More looks" goes back |
| Plans and pass | Built. Ticket art, reward headline, bar, "Collect it", rewards row, four price rows. Season Pass row opens the old pass shelf with its terms |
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
| Gold band | Gold |
| Season pass band | Plans and pass |
| Free gold | Free gold |
| More | Chances, rules, restore, help |

The front sells nothing itself except opening a box. The gold figure at the top is a figure, not a button. These second ways were taken out: the event card on Boxes, "More free gold" on the Gold page and the wardrobe door in More (the Looks page links to My look), and the doors at the bottom of More to homes, other players' looks and cars (Phone: Marketplace and Luxury).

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
| Chances page per box, worth pages with guarantee bars | Old info sheet |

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
