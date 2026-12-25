# Rule choices made without the owner

## 25 Dec, package staff-facts

- Pay: the rule is unchanged (short by more than 10 % of the city wage against city wage x (0.7 + skill/160), perks counted). The screens now show that skill figure ("people this good get X") and colour by the same test, because the flat city average alone contradicted the mood.
- NOT changed, for the owner: the game's own setup hire pays 1.02 times the asking wage and the person can be Unhappy about pay at once.
- Price setting (owner choice still open): with a manager, the manager keeps setting prices even when someone holds the market advisor duty. With an advisor and no manager, no price moves on its own (as before); the price page and the duty row now say so.
- Courses: "a course is not offered to someone at the top skill" is applied at skill 100 (Pay is disabled, nothing can be gained). At 5 of 5 below 100 the choice stays and the screen says there is little to gain, because the course still improves their work.
- Duties: only words changed. Whether Accountant and Cleaner should differ, or the accountant should help with tax audits instead of safety checks, is for the owner.
- Raise date: kept under a new key "rw", written by the raise paths. In an older save a raise is read from the mood clock only when it is later than the hiring week.
- One back control: the header arrow goes back one step (ManagerPage pattern) and each step has its own header title. The "Profile" link is no longer drawn, so its spoken label "Back to the profile" is gone too: MBScreen.swift has no label option and belongs to design-kit.
- Fault 12 layout (course opening in place), fault 47 (grouped contract page), fault 9 nesting of Full report: wait for an owner picture.

- Team branches: w-o-company-pages is merged in. On the price page its layout is kept, and the advisor line reads "Your market advisor does not move this price." because the advisor moves no price. w-o-manager-hiring is not merged: it conflicts with newer next-build work in ManagerPage.swift and ManagerHomeRow.swift, which this package never touched; ManagerPeople.swift, the one shared file, merges cleanly. Branches that share only the request log or this file are left to the integrator.

# Rule choices made without the owner (owner may overrule)

## 25 Dec: manager behind target
- A manager behind target offers up to three things: more money to work with, more time, an easier target. Why: these are the three a real owner gives, and each already maps to something the manager is judged or limited by.
- More money is one budget step a week more (a manager who asks first gets the current budget to spend without asking; Full trust has no limit, so it is not offered). Why: a step is what the budget stepper already moves.
- More time lasts to the first month end at least 4 weeks away: that month end cannot lower how much they like the job, count as a bad month or start the "do we keep them" talk; liking the job rises by 4 at once. Why: months are 4 or 5 weeks, so this always covers one judgment.
- An easier target is half way between today and the old target (profit), or one tenth of a star up (rating). Why: half way is a step a ten-year-old can follow and is never "already done".
- Stepping in for a week was not added. Why: a company with a manager takes none of the owner's hours, so it would need a second rule for the same thing; the three above cover support and time.
- "Use this price" compares whole cents inside the slider's range with the saved price. Why: a price outside today's range, or a fraction of a cent, is not something the player changed.
- The price page names a wages-and-rent loss only when the item keeps less than nothing after wages, rent and other costs and the last 7 days would lose money at that margin. Why: one weak item in a company that earns is not "the company loses money".

## 25 Dec: day moves and offers
- A company that serves less than one customer on a usual day gets no day card: nothing a single day does can be counted in part-customers by a player.
- A day card needs at least 50 kr (scaled to the country) at stake in one of its two options: below that there is nothing worth stopping a player for. The owner's "+13 kr" is under it; 100 kr would have removed the card from starting cafés.
- Flyers cost 5% of the day's expected sales and never less than 100 kr (scaled to the country): about what printing 100 leaflets costs.
- No move or paid press story is promised a whole customer any more; the expected part of a customer is booked by chance, so the average equals the card.
- A change under one customer is written as "about 6 in 100 fewer customers", which a ten-year-old can follow.
- An offer is open for 7 game days, the day it arrives included, as a written quote usually is; it then leaves with an inbox note. It also leaves early if it can no longer be honoured.
- An offer saved before this change has no end day and stays until answered: nothing is taken away from an old save.
- No offer is made when its money is under the same 50 kr, or when a press story would not be expected to earn back its fee.
- A new offer pops up once, on the day it arrives; after that it waits under "Needs you" on Home and on the company page, so it does not nag every day.
- The third button stays as the quiet "Decide later" (the ruling asked for one), renamed from "Later".
- News is off Home altogether, as claude/w-o-home-inbox did it: the bell and the Inbox carry the messages, so nothing is shown twice.
- The 90-day season is not changed here: it is already built on claude/w-v-plans (decision D111), with its server files; doing it twice would collide.

## 25 Dec: day report
- Day report costs: a day carries one seventh of each item the last weekly run booked, because those are the bills that come back every week.
- Day report one-offs: oth, acc and fin payments booked during the day outside the weekly run get their own line 'One-off costs', because they will not come back.
- Day report payments made by hand between two days stay out of the day result, as before, and are listed by name under 'Cash changed today'.
- Day report weekly true-up: the gap between what the days counted and what the week booked is its own line 'Last week's final count', so no cost line swells on that day.
- Day report loss: when no proven cause explains a loss, the sentence gives money out, money in and the biggest cost, because those are always true.

## 25 Dec: services and suppliers
- Bought hours are paid as they are used and billed with the other running costs: that is how a real firm is invoiced. Your own firm is paid at once, as before.
- Hours beyond the contract, or with no contract, cost 1.5 times the list price: the rule that already existed.
- Hours in stock in an old save are paid back at what they cost, to the business that held them: nobody loses money and nothing is charged twice.
- Power is treated like the other bought services: nobody keeps electricity on a shelf.
- Traders are named from the country's own word lists (for example "... Supply", "... & Co"): made-up people no longer front a sale of goods.
- This replaces "Government imports" (14 Dec) for computer goods sellers only, following 19 Dec (computer players appear as players). Machines and land stay the government's.
- For hours the last-resort seller is "Government help desk": nobody imports an hour of accounting.
- The Marketplace shows goods sellers under the same names as Suppliers: one seller, one name.
- A weekly order smaller than a pack is priced per piece, hour, kg or litre; "pcs" is written "pieces".
- The sales line stays weekly history and is labelled so: seven daily points say less than twelve weeks.
- Sales under one a day are counted by the week.
- With no premises of your own, distance in your town is measured from the city centre.
- "Would cost less" appears only for a seller that covers as much of the need and saves at least 1 a week.
- While the server lacks warehouse renting, the renting part is hidden without a message: there is nothing the player can do.
# Rule choices made without the owner

# Rule choices, 25 Dec, package cities

- A saved company whose town is closed stays unplaced by city_register, not moved to the capital. A capital place would move the premises the player already has in that town; unplaced changes nothing of theirs. Such a company is not placed later, because registration happens once.
- Migration number 0570: none was given; 0565 was the highest on any branch.
- Towns already opened by the old city_register stay open, so nobody loses access. They also count when the server picks the newest town for the next opening.
- A town where you live but hold nothing can be opened from the map list, as a plain page. Nothing new can start there (buy land and founding), and the map does not open on it by itself.
- A new player in CA, AU, BR, CH or AE starts with a home in the first city of the country data, which is not the capital. The map and founding therefore start in the capital. Moving the starting home is left to the owner.
- A closed town where you hold or run something shows a page listing it, not a map.
- The map list shows your own towns, the home town, open towns and only the next closed one (plus towns that already had places for rent). Buy land and founding list the home country's towns.
- Without an answer from the server only the capital counts as open. The last answer is kept for the session.

# Rule choices

## Package design-kit (25 Dec)

- The bar's fade colour comes from `LookPanel`, not only `LookPage`: Home and Group draw the same panel and had the same white strip.
- The colour is the panel as it looks over the page floor (`PlayerLook.ground`), not the see-through panel: a see-through fade would let text show under the bar.
- A look page hands its colours to the bar only while it is on screen, so a page opened on top of it is not tinted by it.
- The soft edge under the look page header appears only while scrolled, so the panel's rounded top is whole at rest.
- A screen background's stand-in uses that look's accent and panel colour from `look-tones.json`.
- Feedback uses a megaphone: `exclamationmark.bubble` is still a speech bubble.
- "Behind every screen" was also in one box event item and two season items. They are changed too, because the sentence was just as untrue there.
- Branches that only share the plan documents with this one were not merged: it would have pulled other teams' unfinished work into this package.
- Commit messages carry the model that wrote them, not the line quoted in the brief.

## 25 Dec, package map-calm
- **Where names, tags and marks live.** In one layer above the map tiles (`CityMapTagLayer`), fed by one plan (`CityMapContent.callouts`). Tiles are drawn at a rounded zoom and cannot know the selection, so sizes, limits and "only the selected place" could not be right there.
- **Every threshold is in `CityMapCalm`.** Far is under zoom 0.55, close is from 1.5. The map opens at 1.0, so a new player sees streets and their own places, and no price tag.
- **No names while a layer or a view is on, also far away.** The ruling lists names and the tint together; the faults say names hide what the layer shows. The layer was asked for, so it wins.
- **Ticks and crosses only in a search with a layer on.** The planner allowed thinned ticks closer in; the owner's ruling is newer and stricter. Crosses then come only close by, and never on Prices or Free.
- **The Prices tint ignores the player's money.** With it, a new player's whole city was red. The rating rule and its tests are unchanged; the tint asks the same rule without a money limit, and ticks in a search still use the money.
- **Free tints only what the player can pay.** Taken places have no colour, because almost the whole city would be red.
- **Price tags with a layer on** only for Prices and Free, and only close by. Those tags are what the layer is about.
- **The legend sentence says "No colour" where it said "Yellow".** The yellow tint is gone, so the old sentence would be untrue.
- **Job, contest and run-down pins** show close by, in the Jobs view, and at middle distance only on the player's own places. The game does not suggest places by itself.
- **Own places that would cover each other** keep one bubble; the others become a small gold dot until there is room.
- **A filter set in the list stays on when the map comes back**, so the map now shows it as a chip with a cross that turns it off (`city-filter-clear`). Jobs got a Done chip (`city-jobs-done`), because nothing on the map could end that view.
- **"Your property and the city" moved into More** with the same identifier. Search stays as the one list button.
- **Traffic's icon is the hourglass** (waiting). There is no road or car icon and design files belong to design-kit.
- **Dead street ends are left out of the drawing only.** The plan, the places and the server's city are the same.
- **Main roads and the railway are not extended past the plan's edge.** They would run through mountains and water that are drawn there.

## 25 Dec, package staff-facts

- Pay: the rule is unchanged (short by more than 10 % of the city wage against city wage x (0.7 + skill/160), perks counted). The screens now show that skill figure ("people this good get X") and colour by the same test, because the flat city average alone contradicted the mood.
- NOT changed, for the owner: the game's own setup hire pays 1.02 times the asking wage and the person can be Unhappy about pay at once.
- Price setting (owner choice still open): with a manager, the manager keeps setting prices even when someone holds the market advisor duty. With an advisor and no manager, no price moves on its own (as before); the price page and the duty row now say so.
- Courses: "a course is not offered to someone at the top skill" is applied at skill 100 (Pay is disabled, nothing can be gained). At 5 of 5 below 100 the choice stays and the screen says there is little to gain, because the course still improves their work.
- Duties: only words changed. Whether Accountant and Cleaner should differ, or the accountant should help with tax audits instead of safety checks, is for the owner.
- Raise date: kept under a new key "rw", written by the raise paths. In an older save a raise is read from the mood clock only when it is later than the hiring week.
- One back control: the header arrow goes back one step (ManagerPage pattern) and each step has its own header title. The "Profile" link is no longer drawn, so its spoken label "Back to the profile" is gone too: MBScreen.swift has no label option and belongs to design-kit.
- Fault 12 layout (course opening in place), fault 47 (grouped contract page), fault 9 nesting of Full report: wait for an owner picture.
# Rule choices

## Rule choices, 25 Dec, package cities
- A saved company whose town is closed stays unplaced by city_register, not moved to the capital. A capital place would move the premises the player already has in that town; unplaced changes nothing of theirs. Such a company is not placed later, because registration happens once.
- Migration number 0570: none was given; 0565 was the highest on any branch.
- Towns already opened by the old city_register stay open, so nobody loses access. They also count when the server picks the newest town for the next opening.
- A town where you live but hold nothing can be opened from the map list, as a plain page. Nothing new can start there (buy land and founding), and the map does not open on it by itself.
- A new player in CA, AU, BR, CH or AE starts with a home in the first city of the country data, which is not the capital. The map and founding therefore start in the capital. Moving the starting home is left to the owner.
- A closed town where you hold or run something shows a page listing it, not a map.
- The map list shows your own towns, the home town, open towns and only the next closed one (plus towns that already had places for rent). Buy land and founding list the home country's towns.
- Without an answer from the server only the capital counts as open. The last answer is kept for the session.

## 25 Dec: what-to-build (claude/w-p-what-to-build)
- The preselected kind is the first allowed one in list order. Reason: a fixed 'Flats' can be forbidden, and no engine rule ranks kinds.
- Where a town has no floor limit the buttons stop at 40, as before. A server cap the phone cannot read is shown when the price is refused.
- The lenders' share is not shown as a figure. Reason: the price quote carries no share; working it out on the phone would copy the server's split rule.
- 'Parking' reads 'Parking house', close to the plot page's 'Parking houses'.
- 'Shopping centre' is named from 1200 m2 of floor area (land x 6/10 x floors), the server's centreMinM2 as a phone constant.
- The town name comes from the bundled country list, so every funding page gets it, also those without the game store.
- A failed price request gets an 'Ask again' button (funding-quote-retry). Reason: a lost connection would otherwise leave Start off until the choice changes.
- Not changed: the server refuses a round below its smallest sum only when 'Start collecting' is pressed; the quote does not carry that sum.

## 25 Dec, package map-plots

- Every place keeps its spot, size and id from the city plan, because the server lays out the same city. The room a building needs is found around its spot instead: the free ground up to the next lot, road, rail or shore. In tight streets the drawn lot may move, at most 1.9 cells, to reach free ground.
- One drawing scale for every building: 0.65 of the picture's own size. Why: it is the largest scale tried at which every building of every bundled city still fits its own ground without shrinking, and only about 5 homes in 100 lose their garden.
- A building that does not fit takes a smaller picture, never a shrunk one: a smaller home, then a smaller block with the same number of floors, then a slim glass house.
- A built lot is the picture's ground plus a yard, with cut corners, so it is not a perfect square. It is not turned with the street, because the pictures cannot turn. Empty plots stay turned and irregular.
- A home of up to 400 m2 and 2 floors is one house; anything larger or taller is a block of flats. Why: the city data has 900 m2 homes with up to 11 floors, and no villa picture is true for those.
- A one-floor home gets a one-floor picture. There is none in the European set, so the Nordic cottage is used there.
- The tests ask that the ground of one building never covers the middle of another. A tall building in front can still hide part of one behind it: that is the viewing angle, not a plot fault.
- "Never see-through" won over "a building in front of a free plot fades". The faded flag stays; it now only drops the shadow and the sign.
- Free view: one thin blue outline (the free-building blue) for plots and buildings alike.
- Under zoom 0.2 a building is a roofed block, not its picture: drawing thousands of small pictures would make the overview slow.
- Paved squares inside the city plan keep their place but are a smaller paved centre on a lawn.
- An unbuilt landmark site that touches water has no ground slab. This includes the bridge site on a river; its name and its tap stay.
- The sea runs on past the scene by moving its two outer corners only. The shoreline and every plot stay the same, and a test holds both.
- A building site is drawn smaller to fit its irregular plot. It is the one picture that is scaled to its ground.
- Branch claude/w-o-map (pushed 13:16 on 25 Dec) was not merged here. It rewrites the same tags, layers and map page as map-calm in another way (28 conflicts in 9 files, most of them on map-calm's lines). Its one plot change, a built lot that is not turned, is already covered here. Joining it belongs with map-calm's owner.
# Rule choices made without the owner

## 25 Dec: faults seen in the Mac's pictures
- One founding price. In all = bank loan + start-up grant + what the player pays; at a later founding it is the sum of the chosen cost lines plus share capital. Reason: it equals the money the founding really spends (tested in FR, UK, NO). "You pay now" stays as the owner asked, with the total and its parts beside it.
- Coach line at the top in its own band, pushing the page down. Reason: searching each page for free space cannot promise it; a reserved band can.
- Face names are short unisex first names. Reason: a name is needed for VoiceOver and the store; a skin colour with a number is not one.
- Company names: one fitting word per trade and language (Café, Boulangerie); the word goes first in German, French, Spanish, Dutch, Portuguese, Italian, Polish and Lithuanian. Consulting words stay only for consulting, marketing, law, accounting, staffing, brokers, engineering consultancy and finance. The wording in the less common languages should be read by a native speaker.
- Number style follows the home country, as money already does.
- Required means the business cannot open or serve without it (machines flagged required or capacity, documents its active setup needs). Everything else is an optional extra.
- Turned away: the sentence comes from the last trading day's count and replaces "Room for more customers"; it suggests stock if stock ran out, a hire if there is no staff, otherwise more staff or equipment.
- Pay figures are not forced to one number: pay is contract pay, "with employer costs" adds employer charges, perks and expenses, and the next pay run is what has built up by pay day.
- A perk with nobody to get it shows the price per person at the country's price level (the car lease is an estimate until a car is chosen).
