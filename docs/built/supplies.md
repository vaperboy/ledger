# Supplies (package "company": supplies, milk, sup-furniture, sup-hours, more-supplier, warehouse, warehouse-yours)

Branch `claude/w-m-supplies`, with `claude/w-o-suppliers` and `claude/next-build` joined in. The app has not been compiled and no app or UI test has been run. No Mac run was started.

## Rule built in the engine (the owner's words, 25 Dec)
- Goods come by themselves only when the company has a hired manager. Without one `SupplyOrders.keepDeals` keeps the deals and buys nothing.
- Waiting time of a hand order: 1 day; 2 days with cheap delivery, and for imports at normal delivery. Weather and traffic do not delay a hand order.
- A good "runs out" when the shelf no longer covers one week of use, because daily trading already sells less from that point. The last day to order is that day minus the waiting time.
- One tap orders every short good up to about two weeks. A second tap orders nothing. Money goes through the ledger when ordered.
- Bought hours are not goods: not in the list, not ordered. They are under More as "Bought hours".
- Old save: one inbox message, "You now order supplies yourself". New games get none.
- For Home: `GameEngine.supplyAlerts()` and `supplyOutlook(companyID:)` (`short`, `runsOutInDays`, `lastOrderInDays`). Home does not read it yet (another builder's screen).

## First 30 days, new player, no manager (engine, UK, average of 5 seeds, sales)
| Trade | Before this rule | Never orders | Orders when told |
|---|---|---|---|
| cafe | 36 218 | 36 218 | 36 218 |
| kiosk | 62 757 | 62 757 | 62 757 |
| grocery | 2 240 160 | 2 083 520 (-7 %) | 2 240 160 |
| restaurant | 298 232 | 217 548 (-27 %) | 298 232 |
| bakery | 60 769 | 60 769 | 60 769 |
| food truck | 26 026 | 26 026 | 26 026 |
| barber | 24 488 | 24 488 | 24 488 |
| boutique | 143 379 | 76 579 (-47 %) | 149 190 |

"Orders when told" means ordering as soon as the page shows something short, or on the last day it names. Small owner-only places live off the opening stock for the whole month, so they see no difference yet.

## Screens
| Picture | Built | Differs from the picture, and why |
|---|---|---|
| supplies | yes | No bought hours in the list (not goods). Button says "Order all three", not "1 week of all three": it tops up to about two weeks. More is at the end of the page, not pinned above the bar. |
| milk, sup-furniture, sup-hours | yes (one screen) | "Runs out ..." without the good's name in the headline (plural names). Seller pictures: one harbour building for every government seller, the company crest or the good for players. Hours have no order button (brief). |
| more-supplier | yes | Also has "Use my own" when own goods exist. |
| warehouse, warehouse-yours | yes | "Rent a corner from a player" opens its own page. More: how it saves, tenants, change the rent, feedback. No "sell" row: the old page had none. |

Feedback is the last row of every More on these pages; the header button is hidden there.

Added parts: `Design/Components/MBMoreLine.swift` (`MBMoreLine`, `MBFeedbackRow`, `MBFacts`, `mbFeedbackBelow`).

## Faults of company-items-suppliers
| Fault | State | Test |
|---|---|---|
| 24 item page blank | fixed (title is the item, price and cost at once; the newest next-build had part of it) | CompanyItemsFaultTests.testTheItemPageIsTitledWithTheItem |
| 39, 45 options sold as licences could not be switched on | fixed: "Extras you can add" on the sales page | AddOnChoiceTests |
| 47, 95 "drinks runs out" | fixed | testARunningOutLineFitsPluralNames |
| 40 flag on the licence page | fixed (paper picture) | none, picture |
| 51 flag in the law picture | fixed (flag painted out) | none, picture |
| 81 licences "missing" | taken from next-build (required and optional) | theirs |
| 62 "Menu and prices" on a gym | fixed | testOnlyFoodTradesHaveAMenu |
| 41, 84 "needs care" for a missing machine | fixed | testAMissingMachineIsNotCalledCare |
| 85 equipment words | fixed | none |
| 42 perks without a price | taken from next-build | theirs |
| 82, 96 wrong and doubled good pictures | fixed: one table; cheese, chocolate and flour cut from the game's own art | testEveryGoodHasOnePictureAndTheCafeGoodsDiffer |
| 83 hours listed before food | fixed | none of its own |
| 90 full showroom picture when empty | fixed | none, view only |
| 92 lowest price stepper in the wrong money | fixed | none, view only |
| 93 rent stepper in the wrong money | fixed | RentStepperTests |
| 141 "in stock" instead of the age | fixed ("new") | MarketCardTextTests |
| 19 bread on a white plate | fixed (cut again) | none, picture |
| 199, 272 van with black boxes | fixed (the clean van already in the game) | none, picture |

Tests named for app code are written and not run. None of them was seen failing before its fix.

## Not checked
- Nothing on a phone: sizes, large text, 17e and 18 Pro Max, colours.
- UI tour `FeatureToursCompany` was edited for the new list; the screenshot tour ids were not re-run.
- Server screens (warehouse renting, player deals) against the live server.

## Where a compile error is most likely
`SupplierListScreen.swift`, `WarehouseScreen.swift`, `SupplierMoreScreen.swift`, `Design/Components/MBMoreLine.swift`, `CompanyAddOns.swift`, `CompanyItemsFaultTests.swift`, `SupplierListModelTests.swift`.
