# D118: phone-trade-selling and phone-trade-player-deals

The app was not compiled. No app test, tour or screenshot was run. Nothing here has been seen on a screen. No server change, no migration.

## Selling

| Picture | State | What differs |
|---|---|---|
| 0 browse | built | "All listings" stays under "New today". "See all" on "New today" shows today's listings with a removable mark. The shelf is there only when the server has bargains or you have a closed business to clear |
| 0b bargains | built | Places that go to auction are a plain row without a picture. "Sell what your closed business left" stays on top |
| 1 sell | built | Looks row has an icon, not a face. With several companies there is one "Use it in ..." button each |
| 1c on a lease | built | Price sits on the button in one line. The question is the game's usual confirm card (Cancel, no picture) |
| 1d things you own | built | Same confirm card |
| 2, 2b, 2c what to sell | built | Business cards have no logo badge. Lease and at-work rows have icons, not photos |
| 3 put it up for sale, 3a, 3b, 3d | built | 3 says "Others sell it for" with the market reference price, and the average line stays under the range |
| 3c details | partly | Opens in place under "Details", not as its own page. Machine names are always listed, no "7" that opens |
| 3e rent, 3f building, 7g plot | built | The market comparison is the existing strip, not the single "this month +1%" row |
| 4, 4b, 4c your item | built | Repair and dealership rows have icons, not photos |
| 4d repair it first | built | Rows without garage photos |
| 5, 5b list for sale | built | |
| 6 your listing, 7c price is fixed | built | Renew and Withdraw stand at the bottom in both |
| 6b bids on your business | not rebuilt | The existing company bids block is shown inside the new page |
| 6c my listings | built | A new listing has the dot, not a filled row. Held goods, homes and looks follow below |
| 7a, 7b | built | |
| 7d, 7i empty | built | No two pictures on top |
| 7e listing gone | built | |
| 7f no longer yours | not rebuilt | Old empty state |
| 7h not now | partly | Title and reason, no "See it in <company>" button |

## Player deals

| Picture | State | What differs |
|---|---|---|
| 1, 1b, 1c, 1d, 1f player's listing | built | |
| 1e receipt | partly | Full page when you accept from the listing. From Deals or the deal page there is a short message |
| 1g gone | built | Button says "See other listings" |
| 2, 2b to 2e talk to seller | built | "Buy now" asks once with the usual confirm step, not press and hold. 2c shows your old offer only when the listing still carries it |
| 3, 3b, 3c, 3d deals | built | 3d has no pictures. Unread count sits on the Talk button |
| 4, 4c, 4f deal page | built | The lines are made from the listing and the deal. Free messages stay behind "Messages with <name>". No "Read" mark |
| 4b name a price | built | |
| 4d, 4e sign the sale | not rebuilt | Existing sale contract page; the note now says what you get |
| 4g three dots | built | The dots open the game's help card with a "Report or block <name>" button, not a drop-down |
| 5, 5b filter | built | Back arrow, not a cross. No count for Materials, Homes and Looks |
| 5c, 5d | built | |
| 6 browse a country | built | |
| 6b another country | partly | New title and marks. The material rows are the existing ones |

## Lines that need server data

- Deal history written by the server (migration 0079 writes none for item deals). The page shows asked, offered and named price from the deal itself; older steps of a deal are not there.
- End times. "Days left to answer" (3 real days from the offer) and "days left" on your listing (21) are counted in `PlayerDealClock` from the rules in migration 0027, not read from the server.
- A "Read" mark on deal lines.

## Rules added in the engine

- `PlayerMarket/PlayerDealClock.swift` (tests `PlayerDealClockTests`)
- `PlayerMarket/CounterPrice.swift` (tests `CounterPriceTests`)
- `marketWorkingMachines()` (test `testMachinesAtWorkAreCountedApartFromTheOnesToSell`)

## Changed outside Marketplace

- `Design/Components/MBScreen.swift`: the header menu can carry one extra button (`mbHeaderExtra`).
- `Features/Friends/AuthorSafety.swift`: report and block sheets are a modifier both the button and the header use.
- Tests changed for the removed Bargains tab and category chips, and the moved lease buttons: `SectionSlideTests`, `MarketplaceFixTests`, `SweepFaultTests`, `FeatureToursMarket`, `FeatureToursTests`.
- Approved removals are in `native/plans/REMOVALS.md`.

## Where a compile error is most likely

- `SellPages.swift` (`MarketSellView.body`, type-check time), `TradeListingEditor.swift` (`form`), `MarketplaceApp.swift` (routes).
- `PlayerListingPage.swift`, `PlayerDealPage.swift`, `ItemPages.swift`: new files calling many existing signatures.
- `MarketChrome.swift` and `MBScreen.swift`: the new preference and environment entry.

## Not checked

- Page fit on iPhone 17e and 18 Pro Max, large text, dark mode.
- Whether keyboard typing on the price steppers feels right, and whether the header menu appears on pushed pages.
- `PageWidthTests`, `ContrastTests` and the other app tests.
