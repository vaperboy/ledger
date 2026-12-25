# Supplies (package "company": supplies, milk, sup-furniture, sup-hours, more-supplier, warehouse, warehouse-yours)

Branch `claude/w-m-supplies`, with `claude/w-o-suppliers` and `claude/next-build` joined in. The app has not been compiled and no app or UI test has been run. No Mac run was started. Work stopped on 25 Dec in finishing mode.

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

## Screens (24 Dec pictures count where a page was drawn twice, D121)
| Picture | State | Differs, and why |
|---|---|---|
| suppliers-equipment-manager: what needs a supplier | built (title "Suppliers", lasting bar, price per unit, dashed box and "Choose") | Keeps the runs-out headline and the order button of the D115 rule. |
| suppliers-equipment-manager: everyone who sells it | built (price now, sort tabs, a tap opens the seller) | Adds run-out line, order button with arrival day, "Yours", More. |
| suppliers-equipment-manager: one seller | unchanged page (`SupplierProfileScreen`), already that design | |
| suppliers-equipment-manager: Milk did not come | built: the existing question now reads "did not come" with "Buy from the city today", "Find a new supplier", "Sell without ..."; without a manager it is asked when a hand order's seller cannot deliver | An inbox decision, not a new popup. No "you have milk until noon": the game has no hours of stock. |
| suppliers-equipment-manager: equipment | not reworked | Not compared picture by picture. |
| approved-2026-12-25/company: warehouse, warehouse-yours, more-supplier | built earlier | No "sell" row. |
| city-life/deliveries 3, local or imported | not built | Needs origin name, foreign price and exchange rate, which the engine does not have. |
| hiring-stores-buying-homes: stock shelf and fill slider | not built | Today's supplies list with the order button stands. |
| thirteen-screens: what you sell | not mine to change | |

Feedback is the last row of every More on these pages.

## Tester and owner-shot items
| Item | State |
|---|---|
| No drawn way to order | done: one button on the sellers list and one for all that is short, with price and arrival day |
| Home says what to order | Home calls `GameEngine.supplyAlerts()`; the company page uses `supplyOutlook(companyID:)` and `supplyShortage(companyID:)`. `SupplyOutlook.short` lists the goods, `runsOutInDays` and `lastOrderInDays` are days from today (negative: too late) |
| Managed firm asked to order | not the case: every shortage value needs `byHand` |
| 210 sellers told apart | done: a different harbour picture per government seller |
| 214 warehouse says nothing when the server lacks it | done |
| 223 building cost and upkeep before buying | done |
| 219 page and bar colours differ | not done (RootView, not on these files) |

## Doubles (docs/qa/ONE_WAY_IN.md, part 2 "supplies")
Not done. The message came with the order to finish and start nothing new. `claude/w-m-crash` is not merged into this branch.

## Marketplace sheets (second stage)
See `docs/built/supplies-marketplace.md`.

## Not merged: the newest next-build (batch 42)
Merging it into this branch conflicts in `Features/Marketplace/PlaceListingPage.swift`, `Features/Marketplace/TradeListingEditor.swift`, `FILE_MAP.md`, `OWNER_REQUESTS.md` and `REMOVALS.md`: both sides rebuilt those two pages. It was left for the join.

## Engine tests (Linux)
- New rule tests, supplier, delivery, add-on, board and money-literal suites pass.
- Failing the same way on the untouched next-build: MissionPaceTests (9), MileageAndCommissionFloorTests, GovernmentNamesTests, ComputerPlayerWorldTests, AccountRewardsTests, CityReachTests, ClockScanTests, DayReportExplainsTests, DeterminismSavesDatesTests, EconomyCircleTests, EmploymentTests, GoldenSaveGeneratorTests.
- Seen failing earlier and not run again after their fix: HiringPaybackTests, LadderTests, MarketOnlyRestockTests (their scripted players now order what is short).
- Not run on this code: the balance guard suites, test groups NOPQ to Z, and SupplierServiceListTests and SupplierProfileTests after the batch 40 merge changed them.
- The golden save fixture was not regenerated.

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
`SupplierListScreen.swift`, `CompanySuppliers.swift`, `WarehouseScreen.swift`, `SupplierMoreScreen.swift`, `CompanyAddOns.swift`, `CompanyItemsFaultTests.swift`, `SupplierListModelTests.swift`.
