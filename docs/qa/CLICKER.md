# Clicker walk: menus seen with a player's eyes (25 Dec)

Build: origin/claude/next-build **b549e491e**, debug, iPhone 17e simulator. Test server only (`-showcase`). Pictures are in `docs/qa/clicker/`.
Real taps through a temporary driver test; nothing in the game was changed.

Builds that do not compile: eaedb692a (`SupplyDealScreens.swift:220` cannot find 'deals'), 9fb12bbd7 (`DayReportLines.swift:115` DayAccrual has no member 'oneOffBooks'). b549e491e builds the app, but `LedgerTests/NavCompanyBackTests.swift:71` (cannot find 'text') stops the unit tests; I set that one file aside to build.

Walked so far: first launch and founding (cafe), Home (top), company pages, Home shortcuts, days 2-3, days 4-10, Phone apps, Map, Store, Group (locked). Batch 39 replaces many of these screens, so the several-companies player and the Pro Max pass are done on batch 39 instead

## Faults, worst first

1. **First day report says 'Cash changed today −£4,173' when cash went up £140**  
   Pictures: [e01-next](clicker/e01-next.jpg), [e03-more](clicker/e03-more.jpg)  
   Steps: New player, press Next day the first time: '+£103 earned today', 'Cash after £2,827' (was £2,687), 'Cash changed today −£4,173' (that is £7,000 start money minus £2,827). Home then says net worth 'Up £855 since yesterday' when it went £7,715 to £7,855.  
   Code: native/App/Ledger/Features/ day report (DayReportLines.swift) and Home bank card

2. **Founding charges for a two-person team that is never hired**  
   Pictures: [n25-step4](clicker/n25-step4.jpg), [c11-team](clicker/c11-team.jpg)  
   Steps: New player, open a café with Standard size: step 4 says 'Core team 2 people, £6,500 a month'. After opening, Manage > Team says 'No staff yet'.  
   Code: native/App/Ledger/Features/Founding/ and the engine opening code

3. **'You pay each month £1,869' leaves out the wages**  
   Pictures: [n26-sign](clicker/n26-sign.jpg), [n27-details](clicker/n27-details.jpg)  
   Steps: Founding step 5 and 'See details': rent, running costs, filings and loan only, while step 4 listed £6,500 a month for the team.  
   Code: native/App/Ledger/Features/Founding/

4. **The team paid for at founding is still not there on day 10**  
   Pictures: [h02-team](clicker/h02-team.jpg), [h01-company](clicker/h01-company.jpg)  
   Steps: Same player on 14 Oct: company badge 'No staff yet', Team says 'No staff yet', bank shows no wages.  
   Code: native/App/Ledger/Features/Founding/ and engine

5. **The new-player place offered on the map cannot be afforded, and the next step says 'Rent instead' for a rental**  
   Pictures: [n20-placetap](clicker/n20-placetap.jpg), [n22-after](clicker/n22-after.jpg)  
   Steps: Founding > Pick a place > tap the 'Reserved for new players' shop (30 Walker Road, £3k a month) > Choose this place: 'You are £3,604 short', 'Take this place' is greyed.  
   Code: native/App/Ledger/Features/Founding/ (premises step)

6. **Edge swipe on the price page changes the price instead of going back**  
   Pictures: [n34-price](clicker/n34-price.jpg), [n35-back](clicker/n35-back.jpg)  
   Steps: Café > Manage > Sales > coffee, swipe from the left edge at mid-height: the slider takes it and £7 becomes £11. A swipe lower down does go back.  
   Code: native/App/Ledger/Features/Company/ price page

7. **The first-run hint points at Back while the player is doing the right thing**  
   Pictures: [n13-coach](clicker/n13-coach.jpg)  
   Steps: Founding > See all trades > Food and leisure: the hint says 'Go back. Tap the arrow at the top.'  
   Code: native/App/Ledger/Features/Home/CoachTourHost.swift

8. **'Pick a place' map leaves the top third of the screen black**  
   Pictures: [n19-sign](clicker/n19-sign.jpg)  
   Steps: Founding step 2 on the map (iPhone 17e).  
   Code: native/App/Ledger/Features/Founding/ map step

9. **Home top bar has no background: figures run under the name and date**  
   Pictures: [n32-home-low](clicker/n32-home-low.jpg)  
   Steps: Home with one company, scroll up a little.  
   Code: native/App/Ledger/Features/Home/HomeCards.swift (HomeTopBar)

10. **Every trade card shows the same empty room as its picture; locked trades show £0**  
   Pictures: [n11-all](clicker/n11-all.jpg), [n12-food](clicker/n12-food.jpg)  
   Steps: Founding > See all trades; filter Food and leisure.  
   Code: native/App/Ledger/Features/Founding/ trade grid

11. **Jobs and offers is an empty page with one line and no button; the bottom bar turns white**  
   Pictures: [c25-services](clicker/c25-services.jpg)  
   Steps: Café > Manage > Jobs and offers (guest).  
   Code: native/App/Ledger/Features/Company/ services page

12. **Licences show an American court with US flags in a London game; both say 'Unlocks Beer and wine'**  
   Pictures: [c13-licences](clicker/c13-licences.jpg)  
   Steps: Café > Manage > Licences.  
   Code: native/App/Ledger/Features/Company/ licences page

13. **Licence counts disagree: tile '0 of 2 held', settings '2 of 4 held'**  
   Pictures: [c04-manage](clicker/c04-manage.jpg), [c37-settings](clicker/c37-settings.jpg)  
   Steps: Compare Manage tiles with Settings.  
   Code: native/App/Ledger/Features/Company/

14. **Closing a decision opened from the day report lands in Inbox**  
   Pictures: [e04-decide](clicker/e04-decide.jpg), [e08](clicker/e08.jpg)  
   Steps: Day report > Decide > (celebrations) > close: you are in Inbox > All, not the day report or Home. The two answer cards are cut: '−£2 profi...'.  
   Code: native/App/Ledger/Features/Home/ and Inbox

15. **Tapping the weather line opens News on the World tab, not Weather**  
   Pictures: [d17-weather](clicker/d17-weather.jpg)  
   Steps: Home, scroll to 'Rainy, 11°C in London', tap.  
   Code: native/App/Ledger/Features/Home/

16. **Small: 'More' jumps to the Phone tab with no Back; bell shows 'Nothing needs you' while Phone shows a 1 badge; season tiers read 'Premium: No reward'; card says 'step 0' and the page says 'Tier 0'**  
   Pictures: [d09-more](clicker/d09-more.jpg), [d10-bell](clicker/d10-bell.jpg), [d16-season](clicker/d16-season.jpg)  
   Steps: Home on day 1.  
   Code: native/App/Ledger/Features/Home/

17. **'Close the week' gives no week summary**  
   Pictures: [g7-b](clicker/g7-b.jpg), [g8-a](clicker/g8-a.jpg)  
   Steps: Day 7 the button reads 'Close the week'; the next screen is an ordinary day report ('You lost money today', cash −£1,057).  
   Code: native/App/Ledger/Features/day report

18. **Badges pile up fast and the same choice comes back every day**  
   Pictures: [g8-b](clicker/g8-b.jpg), [i01-phone](clicker/i01-phone.jpg)  
   Steps: By day 8 Phone shows 9+ (26 new), Marketplace 9+; 'A steady day is coming' is offered on most day reports.  
   Code: native/App/Ledger/Features/Home/, Inbox, engine decisions

19. **Locked Luxury and Rankings give no answer when tapped**  
   Pictures: [i07-Luxury](clicker/i07-Luxury.jpg), [i08-Rankings](clicker/i08-Rankings.jpg)  
   Steps: Phone > Luxury or Rankings: the screen does not change (no message seen after 2 s).  
   Code: native/App/Ledger/Features/Phone/

20. **The same pages have two ways in**  
   Pictures: [d09-more](clicker/d09-more.jpg), [i01-phone](clicker/i01-phone.jpg)  
   Steps: Inbox: bell and Phone. Profile: avatar and Phone. Bank and Invest: Home and Phone. 'More' on Home is the Phone tab.  
   Code: native/App/Ledger/Features/Home/ and Phone/

## Pages visited

| Page | Reached by | Back | Verdict |
|---|---|---|---|
| Start menu | launch | - | ok |
| Terms | Play | arrow ok | ok, very long text for a child |
| Face, hair, outfit | Accept | arrow | ok |
| Name | Next | arrow | ok |
| Country | Next | arrow | ok |
| Home, day 1 | Start | - | ok; hint bubble pushes the page down; date has no year |
| First company (four trades) | Start a business | arrow ok | ok |
| All trades | See all trades | arrow and edge ok | fault 5, 8 |
| Trade page (café) | Café card | edge ok | ok |
| Pick a place (map) | Open my own | arrow | fault 6 |
| Pick a place (list) | Choose this place | arrow | fault 3 |
| Make it yours | Take this place | arrow | ok |
| Ready to open | Next | arrow | fault 1 |
| Sign | Next | arrow | fault 2 |
| Price details | See details | close ok | fault 2 |
| Company founded | Found | - | ok |
| Company: Manage > Sales | company card | arrow ok | ok, three rows of switches |
| Price page | coffee row | arrow ok, edge faulty | fault 4 |
| Company: Today | Today tab | arrow ok | ok; a locked level 19 card fills half |
| Company: Manage tiles | Manage tab | arrow ok | ok |
| Team | Team tile | arrow ok | fault 1 |
| Menu and prices | tile | arrow ok | ok |
| Licences | tile | arrow ok | fault 10 |
| Places | tile | arrow ok | ok; lock ring overlaps its text |
| Equipment | tile | arrow ok | ok |
| Suppliers | tile | arrow ok | ok |
| Marketing | tile | arrow ok | ok; suggested spend £4,500 is more than the player has |
| Customers | tile | arrow ok | ok |
| Growth | tile | arrow ok | ok |
| Jobs and offers | tile | arrow ok | fault 9 |
| Company: Results | Results tab | arrow ok | ok |
| Company look | pencil | arrow ok | ok |
| Company settings | cog | arrow ok | fault 11 |
| Papers and licences | settings | arrow ok | fault 10 |
| Owners and dividends | settings | arrow ok | ok |
| Manager | settings | arrow ok | ok |
| Sell the company | settings | arrow ok | ok; says Debts £0 while the £32,043 opening loan is running (check whose debt it is) |
| Close for good | settings | arrow ok | ok; does not mention the loan |
| Bank | Home Bank | arrow ok | ok |
| Invest | Home Invest | arrow ok | ok; own dark style |
| Goals | Home Goals | arrow ok | ok |
| Phone (from More) | Home More | no arrow | fault 14 |
| Inbox | bell | arrow ok | fault 14 |
| Change your look | pencil | arrow ok | ok |
| Profile | avatar | arrow ok | ok |
| Battle Pass | season card | arrow ok | fault 14 |
| News | weather line | arrow ok | fault 13 |
| Day report | Next day | Continue only | fault 1 |
| Decision | Decide | close goes to Inbox | fault 12 |
| Cheaper rent offer | after Next day | Decide later ok | ok |
| Team (day 10) | Manage > Team | - | fault 2 |
| Bank (day 10) | Home Bank | - | ok; a bill of £347 has no minus sign |
| Phone | tab | - | fault 16, 18 |
| Insurance | Phone | - | ok; first-run hint covers the header |
| Marketplace | Phone | - | ok |
| AirStay | Phone | - | ok; same photo on listings |
| Inbox | Phone | - | ok; choice cards cut |
| Settings | Phone | - | ok |
| Luxury, Rankings | Phone | - | fault 17 |
| Map | tab | - | ok |
| Map list | list button | - | ok |
| Store | tab | - | ok; open-box button looks ready at 260 gold with 16 |
| Group (locked) | tab | - | ok |
| Day reports 4-10 | Next day | - | fault 15, 16 |

## Batch 39

Build: origin/claude/mac-fixes **28b0cc7e3**, iPhone 17e simulator, `-showcase`. It builds with `CODE_SIGNING_ALLOWED=NO` (the CI flag). With signing on, my local build fails at CodeSign on the `LedgerEngine_*.bundle` resource bundles.

**The walk on this build stopped early, and batch 39 is not being walked further.** The coordinating session asked for the Mac back. I will walk batch 41 instead, once `docs/qa/MAC_COMPILE.md` says it is green.

### Fault: the game crashes on the loading screen (worst)

Steps: new player: Play, accept terms, face, hair, outfit, name, United Kingdom, Start. Close the app and open it again.
Saw: the loading screen sits at full CPU for about 3 minutes, then the app closes to the iPhone home screen. Both relaunches I checked for a crash log had one (started 17:19 and 17:43).
Expected: Home.

Crash: `KERN_PROTECTION_FAILURE` at the stack guard (stack overflow) on the main thread. Ledger frames in both logs: `CoachAnchorKey.reduce` (`Core/Coach/TutorialTours.swift:18`); one also has `TabBarShape`. A live sample of the stuck app also showed `MBTabBar.body` (`Design/Components/MBTabBar.swift:108`). Batch 39 changed `MBTabBar.swift`. The Mac was heavily loaded at the time, which explains slowness but not a stack overflow.
Logs: `~/Library/Logs/DiagnosticReports/Ledger-2026-12-25-172242.ips` and `-174712.ips` on the Mac.

Pages seen before it: start, terms, face, name, country.

The 11 old faults: not re-checked. They will be checked on batch 41.
