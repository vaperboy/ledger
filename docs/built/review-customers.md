# Review pages 28 and 29 (part "customers")

## Page 28: the Reviews app (Phone)
Built:
- One app, Reviews, for every company: pick a company (build 75's yellow list), stars and stars given, why people left, complaints to answer, rows for Regulars, Business customers and Who buys, then what customers say.
- Removed ways in: Customers box on Manage, Customers row on Today, Customers row on the closed company page and on the Brand page, the Customers page inside a company, the separate Reviews page. Links that pointed at a company's customers open the app on that company. Rankings had no reviews tab in this build; its help text no longer mentions one.
- The number on the app icon is the complaints waiting.
- Tutorial step "customers" now points at Phone > Reviews.
- Icon: no existing picture fitted as it was. It is the game's own XP star picture, recoloured gold and put on a teal ground with free tools. A real painted icon would be better.

Differs from the drawings:
- The ring shows people against businesses, not office people, neighbours and tourists: the game does not record what kind of person each sale was. Who lives nearby is on the Regulars page.
- Ring, sales and how busy the place is are one row down (Who buys), so the first page stays short.
- Happy, neutral and unhappy shares are gone; "Stars given" shows the same numbers.

Left for the company coder: `SalesPart.customers`, `CompanyLanding.customers`, `CompanyDashboardSummary.Page.customers` and `ManageTile.Target.customers` are no longer reachable and can go when the company pages are redrawn.

## Page 29: marketing and ads
Built:
- Request page as in build 75: stacked sentence with "for <company>", button "Ask agencies for ideas", no picture or heading.
- Three ads. Player agencies come first with their own style and price; the rest are the City print shop, which costs 30 % more for the same reach (paid at once on top of the ads). Invented agencies are gone; your own agency is never shown to you.
- Agency rating and number of jobs on the offer.
- Running and result: new customers, money after the cost, Fresh or Worn, interest bar on the result. No rating stars for the print shop.
- Your own marketing company: its Marketing page has "Your ad offer" (style, price, jobs a week up to two per marketer or designer).
- Server, migration `0598_agency_offers_set_ahead.sql`, test in `supabase/tests/agency_orders.sql`, NOT applied: only agencies with an offer, within budget and under their weekly limit are shown; turns are shared, better rated a bit more often; speed gives nothing; the fee is converted into the agency's money.

Before 0598 is applied the app shows the City print shop only (old server answers have no job count and are ignored). "Your ad offer" then saves in the game but no other player can see it yet.

Differs from the drawings:
- The agency row is not tappable and there is no message button: the server does not give the buyer the agency owner's player id.
- Bars are per week, not per day: the engine counts campaign results by week.
- No "came back" figure: the engine does not track it.
- The button on a finished ad says "Ask agencies for a new one", not "Ask <agency> for a new version": there is no direct request to one agency.

## Second round (asked by the coordinating session)
Done:
- Header buttons on Reviews are round. The second ring on "..." is the normal first-visit hint every Phone app shows until its help has been opened.
- The rating is the big number of the page, with filled stars and "Stars given".
- Reviews are built from what is true for the business that week: sold out, long wait, no wait, price, quality, staff, a late job. Each shows its reason. A review with no real cause says nothing about a cause. No sentence repeats in the list, also for old saves. Star numbers are drawn as before.
- Business customers with none says it once.
- Questions: the footer says which answer is chosen if nobody answers, in the words on the buttons. The choice cards no longer have a gap between name and line.
- Pictured: Regulars, Business customers, a pay request and its answer, the rent question.

Seen and not changed:
- A raise is given with one tap. There is no confirm step before it, and the result says "Agree".
- Regulars says "0 are happy." with one regular.

## Checked
- Film run 51990359007: the Reviews pictures (both films passed). Film run 51991463473: the question pictures, after the footer fix. Both on the rented Mac, commit on this branch.
- App unit tests: the one failure in the last run is `CoachDirectorTests.testEveryTargetIsAnchoredInTheApp` (setUp stops, company setup, not this part). An earlier wider run also failed `AppLookTests.testEveryAppRouteWearsItsOwnLook` (goals) and `RouteHitTests.testCompanyTopBarButtonsAllHaveDifferentIcons`, neither changed here.
- Engine tests on Linux: all 720 classes finished. 17 tests fail beyond the known list; 16 of them fail the same way on `claude/w-80-join` without the second round. The last one, `BalanceGuardTests.testCapitalHeavyTradesEarnModestReturns`, did not finish on that branch in 20 minutes; a longer run is not finished, so whether it also fails there is not known.
- SQL tests: all pass on a local Postgres 16 (first round; no SQL changed since).

## Not checked
- No full screenshot set and no UI tour was run.
- Rankings has the same square header buttons the Reviews app had; not changed.

## Open questions
1. Is 30 % dearer the right mark-up for the City print shop?
2. A player agency's price is in its own money and is converted for the buyer. A buyer company abroad may show it in the company's currency, as agency prices did before.
3. An agency's jobs a week is checked by the app against its team; the server only counts bookings in the last 7 days.
4. Should "message the agency" be added? It needs the server to show the buyer who the agency is.
