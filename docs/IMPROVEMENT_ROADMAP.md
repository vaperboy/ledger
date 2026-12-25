# Magnate (Ledger): roadmap

State on 25 Dec 2026. Replaces the roadmap of 19 to 23 Dec (in git history). Decisions: `DESIGN_DECISIONS.md`. Systems: `GAME_SYSTEMS_AUDIT.md`. Tests: `QA_BASELINE.md`.

## Now: the next TestFlight build (number 75)
Branch `claude/next-build` at `a78b6f174` (batch 11). Not compiled as a whole, not uploaded.

In it:
- The shared city: streets, zones, places to rent or buy, your own buildings floor by floor, building together, funding, city services, deliveries, traffic and roads, areas and people.
- Homes: rooms, garage, flipping, selling; looks can be resold.
- Late game: landmarks, events, sponsoring, museum, Most helpful, protection for new players, big-group running cost.
- Group: chain, head office and directors, goals for the year.
- Redrawn company, phone app, Home and Store pages; new start pages and tutorial; guest play.
- World economy and selling abroad; farms and factories earn from their lines; 19 new trades.
- Fair time, name filter and report, more notifications, owner numbers, App Store pack in `docs/appstore/`.
- Richer Missions and Battle Pass pages, motion fixes, a World page reachable from News, homes bought on the contract paper.
- Name "Magnate" and the gold skyline icon.

To do before upload:
1. Engine and SQL tests green on the joined commit (three branch failures listed in `QA_BASELINE.md`).
2. Compile, start, load a build 74 save.
3. Decide what happens to build 74 when `0240` is applied: it drops `buy_company_listing`, against the rule that old server functions stay (D065). Fix by keeping the old function.
4. Hide unfinished screens and write the missing list (D089).
5. Back up, then apply migrations `0192` to `0422` and redeploy functions.

Straight after upload:
- Run tours, pictures and films on that build and compare with the mockups.
- Balance round: hardware too high, first boutique and kiosk near zero; aim 15 to 50% a year for a well run shop.
- Map against the mockups on a device.
- `main` moves only when tests pass.

## Next
- Finish the "partly" rows: imports on the shared freight and duty table, fake players instead of computer city rivals, home styles and furniture in the looks market, other players seeing your building look, year-goal sign and flag, real brand marks removed from vehicle and watch photos.
- Low frame rate while heavy pages slide; slow first open of supplier and market lists with many companies.
- Refresh `GAME_MAP.md` and `context/`.

## Paused or later
| What | State |
|---|---|
| Themed seasons | Paused by the owner 24 Dec |
| Role changes as you grow, one special mechanic per trade, company life stages | Paused by the owner 24 Dec |
| Mini games (premium) | Not in this version; drawings exist, none approved |
| Politics and city votes | 2.0; until then the owner runs the city from Admin |
| Other languages | Not planned yet |

## Waiting on the owner

### Things only the owner can do
- Buy the new web address. Until then the site, invite link and legal links say `ledger` (product ids keep it).
- Publish `privacy.html`, `terms.html`, `support.html`, `invite.html`, `app-ads.txt` and the dashboard.
- App Store Connect: reserve the name; create the 12 purchases; sign Paid Apps; tax and bank; EU trader status (address, phone and email become public); privacy answers (add "Product interaction" and "Purchase history"); age rating 18+.
- AdMob: consent message and maximum ad rating.
- Be an administrator in the app and answer reports within 24 hours.
- Walk the review notes on a phone and record a short video of the late features.

### Open questions
| Question | Options | Suggested |
|---|---|---|
| Selling a company: your 20 Dec rule was "a buyer gets it at once"; the code now takes bids that the seller answers | Keep bids / bring back buy-now / both | Keep bids |
| Marketing: the 23 Dec studio with tabs and two-version testing was not built; agencies were | Agencies only / add the studio later for your own marketing company | Agencies only |
| Home now lists "Needs you" rows (expiring decisions, offers, jobs); you said no decision card on Home | Keep the rows / only a count on the bell / remove | Keep the rows |
| Boxes and tradable looks in Belgium and the Netherlands | Keep as is / block look trading there / do not sell in those countries | Ask a lawyer; block trading there meanwhile |
| Subscriptions | One group / two groups (a player can hold Plus and Pro) | One group |
| Trademark (you chose to keep "Magnate") | Keep / have a lawyer look before the public launch / prepare a second name | Lawyer before launch |
| Report button on exchange names, franchise brands, ventures, centre names | Accept / add | Accept for TestFlight |
| Old company names of deleted accounts in public records | Accept / remove them too | Remove before public launch |
| Choices made for you on 25 Dec: web addresses refused in titles; nightclubs need 1 plot; tolls 35 kr per van per day; road tax everywhere; box looks can be sold; early leaver replaced free | Keep / change | Keep |
| Business page direction A, B or C (19 Dec) | Close it (pages were redrawn since) / still wanted | Close |

Already answered, do not ask again: the second rented Mac.

## Older work still not done
From the 22 and 23 Dec plans, not re-checked in this audit: computer companies not stocking ten goods; the "Acquired" moment for luxury purchases; balance tuning from real player numbers.
