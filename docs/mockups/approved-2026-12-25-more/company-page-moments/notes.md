# company-page-moments (second round)

Sheet: company-page-moments.jpg. Phones: s/*.png. Sources: base.py, gen.py, kit.py, w/scene.py (street pictures), mk_sheet.py, sheet.py. First round: round1/.
All dates start from Saturday 24 October 2026.

## Where is it

### 0. More, on a company page (s/0-more): the way in
- Opens from the line More at the bottom of a company page, as on the approved company pages. There is no switch button at the top of the page any more.
- Switch company: two cards. One tap switches at once. "See all" opens Your companies.
- Brand and research, places, jobs and offers, papers, name and owners, let the manager decide, close for a while, sell, close for good, send feedback: same rows as the approved More page.

### 1. Your companies (s/1-your-companies, s/1b-many-companies)
- "<name> in Group": last row. Opens the Group page of the company you are in, as today.
- Each other company: a card with banner, logo, name, trade and city. Two companies get big cards, three or more get slim ones, and the list scrolls.
- The company you are in: first card, outlined, "You are here". New; today it is not in the list.
- Same tab, sales part and back steps: kept. The sentence names the tab ("It opens on Today, like here").
- Companies you sold or lost: not in this list, as today.

### 2. Company name (s/2-new-name, 2e-no-sign, 2b-while-you-wait, 2c-not-allowed, 2d-not-enough-gold)
- Name field: under the picture. The picture shows the name while you type.
- A trade with its own building (cafe, shop, gym, hotel): the whole shop front with the name on its sign.
- A trade without a sign (tutoring, taxi, farm, a firm at home): banner and logo with the name on them.
- Rename: "Pay 7 500 kr and change it".
- "Change now": the button names both costs, 7 500 kr and 15 gold. The line above it says what you have, and that a new wait of 26 weeks starts.
- "That name is not allowed.": red, under the field. The button is dimmed.
- Other messages under the field: "Another company already has that name.", "Choose a different name of at least two letters.", "You do not have the cash for new signs."
- "Not enough gold", "You need 15 gold to change the name now.", "See gold packs": the same page with other words, no popup. The typed name is kept.
- "Now called X.": short message on the page you return to.

### 3. Close, are you sure (s/3-close-for-good, 3b-debts-are-bigger, 3c-closed)
- "Close <name> for good?", the amount, "you receive about", Close, Cancel: on the page.
- Debts bigger than the assets: the big red figure is what you pay. "Its debts take 17 700 kr from your account. You receive about 0 kr." stands small under it, and the button repeats the sum.
- Loans, bills, other owners' share, line by line: on the page before, unchanged.
- After Close the page waits. Today it leaves by itself after 0.9 seconds. "Go to Group" leaves. If machines were kept, the button opens the closing sale instead. The back arrow also goes to Group.
- "The other owners did not want this.": one more line under the headline on 3c.

### 4. A company that has stopped (s/4-sold, 4b-shut-down, 4d-closed-for-good, 4c-closed-for-a-while, 4e-manage-while-closed, 4f-nobody-works)
- One header rule: back at the left, nothing at the right, on all of them.
- One More rule: it always starts with Switch company. Sold, shut down, closed for good: switch company, papers, feedback. Closed but still yours: switch company, settings, feedback, with look, name, papers, owners, sell and close for good inside settings.
- Look and Name are gone from companies you no longer have. In the code today, settings on such a company still offers both.
- Tabs: Today and Results on a company that is gone. Manage stays on a company that is still yours; 4e shows it.
- Marketing and customers are one row on 4e. It opens the two pages of the approved Manage tiles.
- Contracts, joint venture partners, software and production while closed: the row "Still running" under the picture (4c). On 4f the same row is in More, under settings.
- Sold: buyer and price. The row with the buyer opens the buyer's page.
- Shut down: fine, trading ban, loan ban on the page; the office ban in the row "Your record", which opens the full record. Lengths from the engine: 12 weeks without trading (26 in the gravest cases), 26 weeks without public office (52), two years without new bank loans.
- Pay while closed: staff get full pay for two weeks, then 40%.

Closed, in four cases:
- You closed it: "Closed until 21 November. It opens by itself." Button: Open again.
- Nobody works there: "Closed. Nobody works here." No date. Button: Hire someone. Your own hours open it too. No "Open again", because it would close again.
- Something happened, like a fire: "Closed after the fire until 14 November. It opens by itself." Button: Open again.
- An audit suspension: "The authorities closed it until 5 December. It opens by itself that day." No Open again button.

For the builder:
- The engine lets "Open again" end an audit suspension early (reopenCompany has no check). The drawing assumes it should not.
- The trading ban blocks shady deals and dirty tricks in the code. It does not block founding a company.
- Price and buyer come from the sale record. The date of the end, weeks owned, profit in that time and the fine must be stored or worked out when the company ends. If one is missing, leave that fact out.
- The reason for a forced closure must be stored to write the right sentence.

### 5. This company no longer exists (s/5-no-longer-exists)
- The sentence and Back: on the page. "See your companies" opens Group.
- Used by Equipment, Places and the assistant sheet too. It keeps the colours of the page you came from.

### 6. Research report (s/6-price-benchmark, 6b-competitor-scan, 6c-demand-forecast, 6d-best-next-product)
- Issuer, date, reference, title, company: header and paper.
- "Price benchmark" is now called "Your prices against others". The gold band is labelled "What other cafes ask", the tick "Market price", the blue dot "You".
- Prices: yours against the market, range of the others, items 5% or more away. If none: "All your items are at their market prices."
- Competitors: number, biggest, up to three with owner, size, health and price; the share they take from you. "Selling far below normal prices" goes on that competitor's second line. If none: "No other player runs a cafe here right now."
- Demand: 8 weeks ahead, season, economy, pressure from others now and then. "Open Supplies" is the tile Supplies on the approved Manage page. The code today has Stock and Suppliers as two pages; the approved page joins them.
- Product: best and next best with profit a week and when it can go on sale. If there is nothing: "Nothing new to add. You already sell what fits.", no Add button, the main button is See menu and prices. No cost of adding an item was found in the rules, so none is shown.
- Close: the arrow at the top and "Back to research".

## Pictures I wished existed
- A shutter, a Closed plate and an audit seal for each company building. These were put together by hand on the cafe building.
- An empty, dark room for each trade, for "Nobody works here". This one is the cafe picture, darkened.
- A handover of keys in front of a small Norwegian shop, for a sale.
- A letterhead or emblem for Magnate Market Research.

## Open questions
1. You close a company for good. What does its page say? A: Closed, with the last bill (drawn, advised). B: Sold, as today.
2. The big button on a company you no longer have? A: See your companies (drawn). B: Start a new business. C: No button.
3. The big button under a research report? A: It opens the page where you can act on the advice (drawn). B: Back to research is the only button.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
