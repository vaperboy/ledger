# Store

Branch `claude/w-m-store`. The app has not been compiled; only parse-check, design-guard and keep-guard were run. No tests were run.

## First stage, screen by screen

| Screen | State |
|---|---|
| Front, event day and quiet day | Built. Player and chest, event pill, first true headline with one button, four doors, More |
| More | Built. Chance table, rules, restore, plans, feedback, terms, privacy. The showroom, Homes, looks from players and wardrobe doors sit at the bottom |
| Looks | Built with Backdrops, Bank cards, Offers. Offers reuses the old shelves |
| Backdrop and card pages | Not rebuilt. The old try-on page opens |
| Boxes | Built with Boxes, Card packs, Bundles |
| Box and gala page | Partly. New headline, chance bar, rules row. Layout of prizes is the old one |
| Won | Partly. New titles and words. Layout is the old one |
| Gold | Built |
| Free gold | Built |
| Swap | Built |
| Plans and pass | Built from the old pass shelf and plan rows |
| Plus page | Partly. One period at a time. Art and checklist are the old ones |
| Not enough gold | Partly. New words and bar, still a sheet, no picture of the item |

## Second stage

| Sheet | State |
|---|---|
| Opening boxes: opening, one at a time, full list, set complete, company chooser | Not built |
| Opening boxes: auction page, auction rules, listed state | Not built. The old listing card is used |
| Opening boxes: failure pages | Not built. The old texts are used |
| Popups: buy confirm, it is yours, chances and worth pages, guarantee bars | Not built. The old popups are used |
| Popups: free gold states | The old ad button states are used |
| Popups: no event front, not enough gold, More | See the first stage table |

## Faults

| Fault | State |
|---|---|
| 14, 155, 156, 159 | Fixed. 156 and 159 and 155 in StoreWordsTests; 14 has no test |
| 153 | Fixed, StoreWordsTests |
| 161 | Fixed in the plan row, no test |
| 163 | Store loads at start and the gold pill shows no figure until loaded, no test |
| 164 | Fixed, StoreWordsTests |
| 162, 172 | Not fixed, the pictures need to be redrawn |
| 170 | Not checked |
| 259 | The old hero it was about is replaced, no test |

## Differs from the pictures

- Front: the hall has rays and colour, no hall painting. No feedback button or free gold button in the header.
- Looks tiles use the shared picture parts, not the two colour foot.
- Gold: six packs, price buttons as before. "Free gold" line numbers for missions are left out, the app does not know them.
- Plans: no pass ticket art, no "Collect it" card of its own.

## Where a compile error is most likely

StorePages.swift, StoreShop.swift, StoreHero.swift, StoreApp.swift, ProPlans.swift (segmented control), BoxStage.swift (BoxWords).

## Not checked

Fit on 17e and 18 Pro Max, large text, UI tours (FeatureTours that tap old Store ids such as store-free-gold, plan-plus or skin- from the front will need the new doors).
