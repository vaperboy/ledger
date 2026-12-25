# Starting a company: the pages around the steps (second round)

Static reference pictures. Nothing is built from them yet.

- Sheet: `(designer files) refs/group-start-a-company/group-start-a-company.jpg` (2400 x 18697, 27 phones)
- Phones (PNG, 816 x 1724): `(designer files) refs/group-start-a-company/phones/`
- Made with `gen.py` (phones), `paper.py` (the approved paper with one row reworded), `prep.py`, `prep2.py`, `prep3.py` (pictures, the brand's sign on real houses), `sheet.py`, `shot.js`, `shot_sheet.js`. Round one is in `old/`.

## Settled this round
- **Tax and the 30 000 kr.** The engine taxes profit once, at the home rate (`Finance/ProfitTax.swift`), and there is no second company tax. `CompanySetup.create` only writes the 30 000 kr down as your investment; nothing locks it. So "stays locked, taxed twice" on the approved paper is old text from build 75. That row now reads "30 000 kr of it is still yours. Profit is taxed once." (2-paper), and the details page says the same.
- **For the coders:** `plan.payToday` counts the 30 000 kr as paid and `plan.accountsAfter` takes it off, but `create` never takes it from the account. The approved figures (48 725 and 1 295 980) follow the plan. The code must be made to match one of the two.
- **One total under a brand: 1 204 075 kr.** Everything that is needed, surprises included. "Short" uses the same total.
- **Reserve.** "Short" counts the 25 000 kr you keep as money you cannot use. Today's `plan.shortfall` leaves the reserve out.
- **The brand is renamed from Solvang to Solrik.** There are real bakeries in a town called Solvang, and the rule is no real brands. Solrik is invented; it was not searched.

## Where is it

### 1. Every trade (1, 1b, 1c, 1d, 1e)
- Search: field on top. A cross empties it.
- Fits my cash = "I have enough money for it". Fast payback = "Earns its money back quickly". Hands-off = "Runs without me". Skill = "I do the work myself". All behind Filter; the ones that are on stand as chips (1d).
- "Priced for <city>": the city in the header, and "Prices are for Oslo". Opens the approved city page.
- Sector tabs: All, Services, Shops, Food and fun, Making, More. Filter uses the same names, for all ten.
- Suggested for your cash: two big cards. Also shown when nothing matches (1d).
- Card: picture, name, cost to open, weeks to earn back, how many want it.
- Tags Easier start, Low cost, Needs care: on suggested trades. "Needs care" is not drawn.
- Why it cannot be chosen: amber line in the row (1c). Other refusals use the same place.
- "Recommended ...; you can start with less": same line, in white. Not drawn.
- "Working out payback" and loading: 1e.
- No trade matches, Clear filters: 1d. Clear filters is also on the Filter page.
- "Nothing is guaranteed": last line of every list (1c).

### 2. Price details (2-paper, 2d, 2b, 2c, 2f, 2g, 2e)
- Savings, bank loan with monthly repayment, grant, left in your account: 2b, first company.
- Lines per group: every group row has an arrow and opens in place (2e shows The place). Inside:
  - The place: deposit or first part of the price, making it ready, first property, waiting for a licence.
  - Equipment: what you must have, required vehicles (first part), extra equipment you chose.
  - Opening goods: the stock you chose.
  - Papers: permits, registering, representative and lawyer abroad.
  - A line appears only when it has an amount.
- First pay and buffer: "Keep ready in your account" (2d).
- Share capital: "Money you put in" (2d, 2e).
- Paid later, seller or mortgage: "Still to pay the seller" (2e).
- To open, and how much stays with you: the line under the headline (2d).
- You pay now, You have now, left: headline and sum (2d).
- Reserve: last line of 2d, and the choice "Money you keep for yourself" (2f, 2g).
- Shortfall: headline and bar (2f). "Papers and place are paid first, the rest waits": 2e.
- Use all my money: "Use all 552 000 kr", with a line that nothing is kept back. Keep my reserve: "Keep 25 000 kr".
- Each month, with number of people and total: 2c.
- Cheaper ways: 2f. Each says Enough or Not enough and by how much. One that is not enough cannot be picked. "Use this" became one button, "Use this way" (2g).
- Tax note: last line of To open and Each month.
- The bank's refusal on a first company: takes the headline's place, as in 2f. Not drawn.

### 3. Franchise application (3, 3b, 3c, 3d, 3e, 3f, 3g)
- Brand page before you apply: 3. Fee, share, years, shops, both rows, Apply, Open my own instead.
- "Brand or own name?": 3b. Chart, years 1 to 3, both totals, payback week, verdict. While it is being worked out the headline says so. If the trade cannot be tried: "This trade cannot be tried out ahead here." Neither is drawn.
- "What <brand> decides": 3c. Sign, ways of working, adverts, both fees, what stays yours.
- Brand name, what applying means, price to apply (None is "Free"), one to three weeks: the paper (3d).
- Not signed: "Sign here" and "Sign the paper first" (3d). Signed: name, stamp, "Apply to Solrik" (3e). Together they are today's "Sign and apply".
- Application sent, with the game's four steps: 3f. The fee step has no tick, because nothing is paid. The answer now comes before the fee.
- Both rows stay on the brand page after applying (3f).
- Closed brand: 3g. Other reasons ("They will not talk to you again for 4 weeks.", "This offer has ended.") take the line under the headline.
- They want to talk, terms agreed, turned down for now: the same brand page, with Meet the brand, or Talk again and Start, as the button. Not drawn.

### 4. Start under <brand> (4, 4b, 4c, 4d, 4e, 4f, 4g, 4h)
- City: row in 4, header in 4b. Company name: field in 4, row in 4c. Empty means the game picks one.
- Rent or buy, places, refusals: 4b. It is the approved places list in this flow's colours and with the same bottom bar.
- Total to find: headline of 4c, "You need" in 4d.
- Start-up estimate: "Setting up the shop", opened in 4e. Entry fee: "Price to join Solrik".
- What the brand covers: 150 000 kr, in 4c and 4d, and 40% per line in 4e. The game shows no amount today, but `FranchiseBrands.setupGrant` works it out.
- You have, left afterwards: 4c and 4d.
- 5% and 2%, years, leaving early, rules, earns nothing until open: 4f.
- Shortfall, and paying the fee by contract: 4g.
- Continue: 4c and 4g. Opens the contract.
- Expired, Meet the brand again: 4h.
- City that cannot be priced: 4b empty, one line and the city button. Not drawn.

## Numbers that fit together
- Fjordlund: 30 000 + 9 500 + 8 325 + 900 = 48 725. With 12 000 kept, 60 725. 1 344 705 - 48 725 = 1 295 980.
- Bryggen: 418 000 + 120 000 + 40 000 + 30 000 + 9 825 = 617 825. 552 000 - 25 000 = 527 000. Short 90 825, or 65 825 with nothing kept.
- Bryggen, rent: 347 825. 527 000 - 347 825 = 179 175 to spare. 552 000 - 347 825 = 204 175 left.
- Bryggen, place: price by contract 1 560 000, of which 20% is 312 000 now and 1 248 000 later.
- Solrik: 610 000 + 405 000 + 152 250 + 30 000 + 6 825 = 1 204 075. 1 295 980 - 1 204 075 = 91 905. Plus 150 000 = 241 905.
- Setting up: 339 000 + 110 000 + 72 000 + 45 000 + 36 000 + 8 000 = 610 000. 40% of 339 000 + 36 000 = 150 000.
- Short: 1 204 075 - 900 000 = 304 075. By contract the fee is 4% dearer, 421 200; a fifth now is 84 240, the rest 923 a day for 365 days. 1 204 075 - 405 000 + 84 240 = 883 315.

## Rules taken from the engine
- Answer in one to three weeks. Terms last 16 weeks. Test run is 3 years at most.
- A regional chain allows 11 kinds of advert and leaves the way of baking to you. National and global chains decide it.
- "Start smaller" has a "Use this" button today that does nothing (`FoundCompanyScreen.apply`). It must be built.

## Invented
Solrik, its logo, colours and awning; Nilsen Bakeri, Bryggen Bakeri; addresses, rents and prices other than Fjordlund's; weeks; test run figures; 31 and 8 trades; 34 shops; "two other bakery brands".

## Pictures I wished existed
1. A logo, colours and awning for every franchise brand. Solrik's are drawn here as a pattern to follow.
2. A shop front with an empty sign board, large. The signs are laid on the small map houses.
3. One photo style for all trade pictures. The Making list uses the game's equipment and product photos in place of the drawings.

## Open questions
1. Where do the four filters live? A. Behind one Filter button (drawn). B. Always on the page, as today.
2. A franchise application: A. Signed with your finger, like founding (drawn). B. One button, as today.
3. Money for surprises under a brand, 15% today: A. Counted in the price (drawn). B. The player chooses how much, or nothing.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
