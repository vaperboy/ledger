# Starting a company and marketing: what is built

Branch `claude/w-m-start`. The app was not compiled by this helper (no Mac); parse-check, design-guard, keep-guard and file_map passed on its commits. Engine tests `Founding|StartPayback` on d98c3a35a (batch 40, with these changes): 44 run, 0 failures. Before batch 39 was joined, `StartPaybackTests.testTrialRunsSetTheBusinessUpSoThatItOpens` failed here; it passes now.

## First stage (start-marketing)

| Picture | State |
|---|---|
| a1 marketing wish | built; also shown while only loose ads run, with them under "Running now" |
| a2 three ideas | built |
| m1 ad running | built |
| m2 ad result | built with one bar per week (the engine keeps no daily figures) |
| l1 make it yours (no shop) | built; backdrop row is the trade picture plus owned backdrops |
| l2 make it yours (shop sign) | built |
| p1 place on the map | card with count and "See them in a list"; no price pins or dimmed pins (map renderer is another part) |
| p2 place card | built without "people pass a day" and reasons (no such figure per listing) |
| p3 place list | built, nothing picked for you |
| p4 city | built in the places 4a layout, "Choose <city>" when one city is open |
| r1 ready to open | built; the signature box is pinned above the button so it never needs scrolling |
| r2 change parts | built; "Who does the work?" instead of "Who teaches?" |
| r3 signed | built with the existing stamp and "Signed today" |

Also: four steps everywhere (tab bar already hidden on this flow), one word "Backdrop". Motion builder: MOTION move 9 should use width*step/4.

## Second stage (group-start-a-company)

| Sheet | State |
|---|---|
| 1, 1b to 1e trade list, filter, sector, nothing found, loading | built |
| 2 to 2g price details, cheaper ways, "Start smaller" now works | built |
| 3, 3b, 3c brand page, compare, who decides | built in a first pass with existing brand data |
| 3d application | wording only; the signing popup is the existing one |
| 3e ready to send stamp, 3g "Not sent" stamp | not built |
| 3f application sent | existing step list kept, no new page |
| 4 start under a brand | name and city rows on one page with places and cost, not split in pages |
| 4b places | existing place cards with Rent/Buy; no "not on these terms" rows |
| 4c to 4f cost and risks | Cost/Risks switch and "You need"; no expandable set-up groups |
| 4g short, pay a little each day | only the "You are X short" line; the daily payment stays on the deal page |
| 4h terms too old | plain words, no stamp |

## Faults (start-founding-world)

| No. | State | Test |
|---|---|---|
| 0 | fixed for buttons in the bottom bar | StartWorldFaultTests |
| 1, 3, 4, 18, 192, 193, 260, 261, 262 | fixed | StartWorldFaultTests |
| 2 | fixed | FoundingPaybackTests.testAServiceTradeDoesNotPromiseBulkOrders |
| 11 | "to open" added | none |
| 16, 17 | bar moved to price details with names, amounts and paid-from-savings | none |
| 88, 91 | building words only for building firms | FoundingNameWordsTests |
| 178 | the signature box is always on screen, so no scroll tip there | FoundingPaybackTests.testTheSignStepIsOneSheetWithThePadAndNoRiskEssay |
| 262 | only the sentence; the four steps did not get a line each | |

Neon signs: already allowed anywhere, nothing changed. Police paper: free papers are now signed with the founding.
"Cost to open" equals what is listed: FoundingSigningTests.

## Owner shots

65, 74, 186, 187, 227, 228, 231, 232 addressed by the new pages. 233 not: old manager ads do not say who started them.

## Where a compile error is most likely

FoundCompanySteps.swift, FoundingPlaces.swift, FoundingTradeList.swift, FoundingDetailsSheet.swift, MarketingPage.swift, BrandPage.swift.

## Not checked

Sizes on iPhone 17e and large text, UI tours (edited, not run), app tests (Mac only).
