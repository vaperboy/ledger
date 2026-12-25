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

### Batch 41 (b5dbcb16b): new player with one café

**The loading-screen crash from batch 39 is gone** (created a player, closed and reopened: Home appears).

Done so far: founding, order goods, post a job ad, company tiles and More, Places, Map list and filters, first day, Store boxes and cards, change look. Buying, renting a second place, dressing a plot and opening a box need money or gold, so they are done with the several-companies player.

**Faults, worst first**

1. **A swipe to scroll signs the contract**  
   Pictures: [m15](clicker/b41-m15.jpg), [m16](clicker/b41-m16.jpg)  
   Steps: Founding step 4 "Ready to open": swipe up from the lower half to read on. The swipe lands on the signature box.  
   Saw: The swipe draws a line and the paper is SIGNED.  
   Expected: Page scrolls; signing needs a deliberate drawing.  
   Code: `native/App/Ledger/Features/Founding/`

2. **Price details says "You have £61,211 now" to a player with £7,000**  
   Pictures: [m17](clicker/b41-m17.jpg)  
   Steps: Founding step 4 > price details > To open.  
   Saw: "Paid from your savings £4,348. You have £61,211 now".  
   Expected: £7,000.  
   Code: `native/App/Ledger/Features/Founding/`

3. **Back button on Customers does nothing**  
   Pictures: [o10-cust](clicker/b41-o10-cust.jpg), [o11-back](clicker/b41-o11-back.jpg)  
   Steps: Café > Manage > Customers > tap the back arrow (tried by id and by position, twice). Edge swipe works.  
   Saw: Page stays.  
   Expected: Back to Manage.  
   Code: `native/App/Ledger/Features/Company/` Customers page

4. **The monthly cost at signing still leaves out wages, and the team is never there**  
   Pictures: [m15](clicker/b41-m15.jpg), [m20](clicker/b41-m20.jpg), [m25](clicker/b41-m25.jpg)  
   Steps: Found a Standard café: "2 people work with you". After opening, open Team.  
   Saw: "About £1,816 each month" is rent, running, bookkeeping and loan only; Team says "No staff yet".  
   Expected: Wages in the total and two people in Team, or no mention of them.  
   Code: `native/App/Ledger/Features/Founding/` and engine

5. **Day one says nine supplies run out tomorrow; the Supplies page says in 7 days**  
   Pictures: [m23](clicker/b41-m23.jpg), [n02-order](clicker/b41-n02-order.jpg)  
   Steps: Open the new café > Today, then tap Order.  
   Saw: "9 supplies run out tomorrow" against "9 run out in 7 days", although founding listed opening goods £2,100.  
   Expected: One true date, and stock on day one.  
   Code: `native/App/Ledger/Features/Company/` and engine stock

6. **Home says "£711 more than yesterday" after the first day**  
   Pictures: [q05](clicker/b41-q05.jpg)  
   Steps: Press Next day once.  
   Saw: Net worth went £7,678 to £7,711, but the line says £711 (compares with £7,000).  
   Expected: £33.  
   Code: `native/App/Ledger/Features/Home/`

7. **Customers says "Open the Map tab to place this business" although it is placed**  
   Pictures: [o06-back](clicker/b41-o06-back.jpg)  
   Steps: Café > Manage > Customers, after founding in a rented unit.  
   Saw: The line under Regulars.  
   Expected: Regulars, or no such line.  
   Code: `native/App/Ledger/Features/Company/` Customers page

8. **Signed stamp lies over the text, and the signature box covers part of the paper**  
   Pictures: [m16](clicker/b41-m16.jpg), [m15](clicker/b41-m15.jpg)  
   Steps: Founding step 4.  
   Saw: "SIGNED" over "Rent: Small" and "Signed today"; "3 free papers" hidden behind the box.  
   Expected: Nothing overlapping.  
   Code: `native/App/Ledger/Features/Founding/`

9. **Two ways in for one thing**  
   Pictures: [o12-more](clicker/b41-o12-more.jpg), [m09-place](clicker/b41-m09-place.jpg), [r05-look](clicker/b41-r05-look.jpg)  
   Steps: See the pages named.  
   Saw: Licences (More > Grow) and Papers and licences (More > Settings) both show "0 of 2 held"; "Find a manager" on Manage and Manager in Settings; the founding map has both "List" and "See them in a list"; backdrops are changed from the Home pencil and from Store > Looks; a place is "Rent this place" then again "Take this place".  
   Expected: One way in each.  
   Code: `native/App/Ledger/Features/Company/,` Founding/, Store/

10. **Job ad gives no answer where you press**  
   Pictures: [n07-ad](clicker/b41-n07-ad.jpg), [n08-adlist](clicker/b41-n08-adlist.jpg)  
   Steps: Team > a job > Post the ad.  
   Saw: The button stays "Post the ad · £58"; the new ad is two screens further down.  
   Expected: The button changes or the page shows the ad.  
   Code: `native/App/Ledger/Features/Company/` hire page

11. **Small: sign choices cut to "Cor fo...", "1 are yours", "Low cost" badge on a £28,148 trade while £983 ones exist, lock drawing over "More locations" text, marketing still suggests £4,500 with £2,652 in the bank**  
   Pictures: [m13](clicker/b41-m13.jpg), [m07-back](clicker/b41-m07-back.jpg), [o13-places](clicker/b41-o13-places.jpg), [o03-mkt](clicker/b41-o03-mkt.jpg)  
   Steps: Founding sign step; trade list; Places; Marketing.  
   Saw: As named.  
   Expected: Whole words, matching badges, no overlap.  
   Code: `native/App/Ledger/Features/Founding/,` Company/

**The 11 old faults on batch 41:** 1 team never hired: still there. 2 wages missing: still there. 3 unaffordable reserved shop: not seen (no reserved offer in the list; not judged). 4 price slider swipe: not yet checked. 5 wrong hint: not seen. 6 black map at founding: gone. 7 Home text under the top bar: gone. 8 same empty-room picture: gone. 9 Jobs and offers empty page: not yet checked. 10 American court on licences: not yet checked. 11 licence counts disagree: gone (both say 0 of 2). "Cash changed today −£4,173" on the day report: gone (line removed).

### Batch 41 (b5dbcb16b): player with four companies (test data)

Done: Home, Group and its More, a company from Group, Map lists, buy a plot, dress it, rent attempt, Store boxes and opening a box, Inbox. Opening a box, buying a plot and buying a lawn work.

**Faults, worst first**

1. **Your plot, opened from the map: three buttons are white on white**  
   Pictures: [s22](clicker/b41-s22.jpg), [s26](clicker/b41-s26.jpg)  
   Steps: Map > your plot > See the place.  
   Saw: "Rent it out", "Sell it", "Dress it" and the "Your plot" label cannot be read. Right after buying, the same page is readable (s17).  
   Expected: Readable buttons.  
   Code: `native/App/Ledger/Features/Map/ plot page`

2. **A place to rent cannot be rented, and nothing says why**  
   Pictures: [t05-office3](clicker/b41-t05-office3.jpg), [t06-airstay](clicker/b41-t06-airstay.jpg), [t07-airstay2](clicker/b41-t07-airstay2.jpg)  
   Steps: Map > To rent > List > 17 Williams Row > See the place > See it in AirStay. Player has £16 million.  
   Saw: "Rent" is greyed, no reason. The map page has no Rent button at all.  
   Expected: A Rent button that works, or one line saying why not.  
   Code: `native/App/Ledger/Features/Phone/ AirStay, Features/Map/`

3. **The same place is described two opposite ways**  
   Pictures: [t05-office3](clicker/b41-t05-office3.jpg), [t06-airstay](clicker/b41-t06-airstay.jpg)  
   Steps: As above.  
   Saw: "Few people pass by" and "6 609 people pass a day"; AirStay says passing trade "Normal".  
   Expected: One answer.  
   Code: `native/App/Ledger/Features/Map/, Phone/`

4. **Two different company pages**  
   Pictures: [v01-co](clicker/b41-v01-co.jpg), [v05-run](clicker/b41-v05-run.jpg)  
   Steps: Group > a company shows Overview, Boardroom, Owners; Home > the same company shows Today, Manage, Results. "Run the company" on the first opens the second.  
   Saw: Two pages doing one job.  
   Expected: One company page.  
   Code: `native/App/Ledger/Features/Group/, Company/`

5. **Dress your plot: choosing a lawn takes all the trees away**  
   Pictures: [s18](clicker/b41-s18.jpg), [s19](clicker/b41-s19.jpg)  
   Steps: Your plot > Dress it > Lawn > Mown lawn.  
   Saw: The five trees disappear from the preview and the plot.  
   Expected: Only the ground changes.  
   Code: `native/App/Ledger/Features/Map/ dressing`

6. **The Buy button is three screens deep**  
   Pictures: [s07-plot](clicker/b41-s07-plot.jpg), [s11](clicker/b41-s11.jpg), [s13](clicker/b41-s13.jpg)  
   Steps: Map > To buy > a plot.  
   Saw: Panel has no Buy; scroll the panel, "See the place", scroll to the bottom, "Buy for £7,014".  
   Expected: Buy visible on the first screen.  
   Code: `native/App/Ledger/Features/Map/`

7. **Group says up £38.7k and down £26.6k for the same 30 days**  
   Pictures: [s03-group](clicker/b41-s03-group.jpg)  
   Steps: Group with four companies.  
   Saw: "Up £38.7k in 30 days" above "Results −£26.6k in 30 days".  
   Expected: Figures that agree, or different labels.  
   Code: `native/App/Ledger/Features/Group/`

8. **A level 30 player is coached like a beginner**  
   Pictures: [s02-home](clicker/b41-s02-home.jpg), [s03-group](clicker/b41-s03-group.jpg)  
   Steps: Home and Group with four companies.  
   Saw: "Pick a trade for your second company", "First steps: Open your first business", goal "Take in £0 at the door of your café".  
   Expected: No beginner hints; real goal figures.  
   Code: `native/App/Ledger/Features/Home/, Core/Coach/`

9. **Small: "Soil found 104%", House and Mansion share one picture, "1 are yours"**  
   Pictures: [s13](clicker/b41-s13.jpg), [s16](clicker/b41-s16.jpg), [m07-back](clicker/b41-m07-back.jpg)  
   Steps: Plot page; Build; trade list.  
   Saw: As named.  
   Expected: Percent up to 100, own pictures, "1 is yours".  
   Code: `native/App/Ledger/Features/Map/`

### Batch 41 on the iPhone 18 Pro Max (several companies)

Seen: Home, Group, Phone, Map, Store. Nothing cut off or overlapping. On the loaded Mac the Map showed only roads and plots for several seconds before the buildings appeared ([w03-map](clicker/b41-w03-map.jpg), [w05-map](clicker/b41-w05-map.jpg)); not judged as a fault. Company pages were not walked on the Pro Max.

## Batch 44 (7bf0ed0a2): re-check of the worst faults

iPhone 17e. A short re-check, not a full walk: founding, day one, company pages, renting, a plot, Group.

**New on this build**

1. **The signing page says "£1 of it is still yours"** and price details "Money you put in £1" (it read £37,441 on batch 41). Steps: found a café, step 4. Expected: the real amount. Pictures: [x05-ready](clicker/b41-x05-ready.jpg), [x07-details](clicker/b41-x07-details.jpg)
2. **Back on the first day report opens a question** ("A question for you") instead of going back. Seen once. Pictures: [y01-home](clicker/b41-y01-home.jpg), [y02](clicker/b41-y02.jpg)

**Still there**

- A swipe to scroll signs the contract, and the stamp covers text: [x06-swipe](clicker/b41-x06-swipe.jpg)
- "You have £61,361 now" with £7,000: [x07-details](clicker/b41-x07-details.jpg)
- Wages left out of the monthly cost and Team says "No staff": [x06-swipe](clicker/b41-x06-swipe.jpg), [x09-manage](clicker/b41-x09-manage.jpg)
- "9 supplies run out tomorrow" on day one: [x08-co](clicker/b41-x08-co.jpg)
- Rent is greyed with no reason; "Few people pass by" against "6 609 people pass a day": [z06-place](clicker/b41-z06-place.jpg), [z07-airstay](clicker/b41-z07-airstay.jpg)
- Plot buttons white on white after leaving and coming back: [z16](clicker/b41-z16.jpg), [z17](clicker/b41-z17.jpg)
- Group and Home open two different company pages: [z04-co](clicker/b41-z04-co.jpg)
- House and Mansion share one picture: [z14](clicker/b41-z14.jpg)

**Fixed**: Back on Customers works; the "Open the Map tab to place this business" line is gone; "more than yesterday" now shows the real change (£133).

Not re-checked on this build: the Buy button depth, lawn removing trees, the Group 30-day figures' labels, hints for a level 30 player, the Pro Max.

## Note for the other Mac sessions

At about 20:49 (Mac clock), as the clicker shut down its own simulator, CoreSimulatorService restarted (`Connection interrupted`). Before it, Crash Debug 18 Pro, Crash Release 18 Pro and Live 18 Pro were booted; afterwards they were not. I do not know whether my shutdown caused it. I did not start or touch them. Anyone who was running on one of them should check their run.
