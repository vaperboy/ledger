# Starting a company and marketing: what is built

Branch `claude/w-m-start`. The app was not compiled by this helper (no Mac); parse-check, design-guard, keep-guard and file_map passed on its commits. `FoundingSigningTests|FranchiseNeedTests|Franchise|FoundingSmallerStart|FoundingNameWords` pass after the second reader's fixes (36 run, then 3 rerun after a rename, 0 failures). Engine tests `Founding|StartPayback` on d98c3a35a (batch 40, with these changes): 44 run, 0 failures. Before batch 39 was joined, `StartPaybackTests.testTrialRunsSetTheBusinessUpSoThatItOpens` failed here; it passes now.

## First stage (start-marketing)

| Picture | State |
|---|---|
| a1 marketing wish | built on the company backdrop; "Running now" with its total a week, also for one ad |
| a2 three ideas | built; agency row has initials, facts in three columns. The row opens nothing: there is no agency page or job history |
| m1 ad running | built on the company backdrop, agency row with initials, no chevron |
| m2 ad result | built with the poster kept and only the amount coloured; one bar per week (no daily figures) |
| l1 make it yours (no shop) | built; names under backdrops; only the trade picture and owned backdrops are offered |
| l2 make it yours (shop sign) | sign under the trade picture, not on the house front (needs art) |
| p1 place on the map | card with count and "See them in a list", city switcher in the header; price tags are on the map, pins are not dimmed |
| p2 place card | partly: Buy and Rent on the card (also for a place picked on the map), then "Take this place". No people a day, no reasons, not the drawn layout |
| p3 place list | built, titled "<trade> places", nothing picked for you; How you sell, the map button and the price line stay on this page |
| p4 city | the Cities page as it is (one page per feature), not the drawn table |
| r1 ready to open | built; the signature box is pinned above the button so it never needs scrolling |
| r2 change parts | built; "Who does the work?" instead of "Who teaches?" |
| r3 signed | built; size and parts stay, any change clears the signature; generic stamp, no date |

Also: four steps everywhere (tab bar already hidden on this flow), one word "Backdrop". Motion builder: MOTION move 9 should use width*step/4.

## Second stage (group-start-a-company)

| Sheet | State |
|---|---|
| 1, 1b to 1e trade list filter, sector, nothing found, loading | built, titled "Every trade"; loading ends when no trade can be paid for |
| 2 to 2g price details cheaper ways, "Start smaller" now works | built: rows add up to "To open"; short opens on Cheaper ways with the bar; a way that is not enough cannot be picked; Start smaller after the place step goes back to pick a place; Keep my reserve always reachable |
| 3, 3b, 3c brand page compare, who decides | built with existing brand data; no drawn brand house art, no chart line labels, the compare row says no amount |
| 3d application | wording only; the signing popup is the existing one |
| 3e ready to send stamp, 3g "Not sent" stamp | not built |
| 3f application sent | existing step list kept, no new page |
| 4 start under a brand | name and city rows on one page with places and cost, not split in pages |
| 4b places | existing place cards with Rent/Buy; no "not on these terms" rows |
| 4c to 4f cost and risks | Cost/Risks switch, one total (set-up, fee, 15% surprises, registering) that "short" also uses, what the brand covers as an amount; no expandable set-up groups |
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

## Second reader, fixed

The price was counted twice under "Money you put in" (now the share capital only, also on the paper). New app tests in FoundingPaybackTests and MarketingPageTests (not run, no Mac).

## Where a compile error is most likely

FoundCompanySteps.swift, FoundingPlaces.swift, FoundingTradeList.swift, FoundingDetailsSheet.swift, MarketingPage.swift, BrandPage.swift, CampaignViews.swift, FranchiseBrandsView.swift.

## Not checked

Sizes on iPhone 17e and large text, UI tours (edited, not run), app tests (Mac only).
