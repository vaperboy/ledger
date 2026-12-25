# Finding a home from other players (map-property-homes-market), round 2

Sheet: map-property-homes-market.jpg (2400 px wide). Phones: phones/*.png (36). Checked against HouseScreen.swift, HomeSalePage.swift, PlaceSalePages.swift, HomeSaleOnlineService.swift and server migrations 0255 and 0256.

## Where is it

### 1. Homes, from players (1, 7a, 7b, 7i)
- Tabs Ready built, From players, Plots, Run-down: under the title. Country: the button beside the headline.
- Homes, then Buildings: cards with picture, name, seller and price. Homes also show the city.
- "No homes from players here yet.": 7a, now the headline, with two ready built homes and their prices.
- "Sign in to see homes from players.": 7b. List did not load: 7i, with Try again.
- Homes to rent from players are in AirStay, Homes (question 1).

### 2. Homes, plots (2)
- Country: beside the headline. Plots from players: two cards, more continue below.
- State land, sealed bids: rows with address, city, "lowest bid" or "your bid". "You have bid" is green.
- Build a home, Buy land: the two buttons at the bottom.
- City chips: NOT drawn on Plots. The game has them on Ready built only, and they stay there. See "Needs a data change".

### 3. Country (3)
- Every country, names only. The chosen one is green with a tick. One picture of a home from the chosen country at the top.

### 4. A player's home for sale
- Price, district, size, parking, how it is sold: 4. Buy for: 4, then the contract 4f.
- Offer slider and Offer: 4b, with the warning that a second offer starts a bidding round.
- Waiting, Take your offer back, change the offer, buy at the full price: 7c, as quiet rows.
- Counter-offer, Pay or Say no: 4c. Say no also gives the held money back, the same result as Take your offer back, so 4c has one button for both.
- Bidding before you bid: 4k (round, somebody has bid), 4l (auction, no bids).
- You lead, your highest bid, time left: 4d. Raise your limit brings back the number and slider of 4k in the same place, starting above your own limit.
- Time is up and the bid is under the asking price: 7m.
- Time to pay, Pay the rest: 4e. Room list: 4, then 4g.
- Seller, usual price, month change, report or block: the seller's row on every buying page, then 4h.
- Gone: 7q.
- Your own home. Nobody yet and the three ways to sell: 4j. No friends: 7n. One offer with Accept, Ask for more, Refuse: 4i. The price you ask: 7h, then waiting 7p.
- Bidding round running: 4n. Running with no bids: 4o. Take the bid or refuse: 7d. Buyer is paying: 7g. Sold: 7e.
- Estate agent, price and rooms: rows on 4i, 4j, 4n, 4o. Take it off the market: last line of the same pages. It also belongs at the bottom of 7n and 7p, below the part shown.

### 5. A home to rent from a player (5, 5b, 7f)
- Rent, average rent, district, 12 months, drive spaces, garage, kind of home, due now with no deposit, landlord and report: 5.
- Lease confirm: 5b, now a full page with a signature, like the contract of sale. Gone: 7f.

### 6. A player's plot or building for sale (6, 6b, 6c, 6d)
- Price, Buy, Offer another price, seller, report: 6. Bids: 6b, the same page as 4k.
- Offer, waiting, counter-offer, winning, contract, paying: the home pages with the plot's picture.
- Your own: 6c nobody yet, 6d bidding round. No estate agent: the rules allow one only for homes.
- Take it off the market: 6c. It is gone on 6d, because the server refuses it once a bid reaches the asking price.

## Rules the pictures follow
- A second offer starts a 24 hour round at once. So the seller never sees two offers, and is not told who the bidders are.
- Time up, bid at or over the asking price: sold. Under it: the seller has 24 hours to take or refuse.
- A round with no bids goes back to Offers. An auction with no bids leaves the market.
- A round holds the whole limit, an auction a tenth. In an auction the first bid is the asking price.
- Example sums follow the server's bid steps. Solbakken 15: 1 700 000 leads, you set 1 950 000, you win at 1 800 000.

## What changed since round 1
- The "..." button is gone from every page.
- 4i has one offer. New: 4n, 4o, 6d, 4k, 4l, 7m, 7n, 7p, 7q.
- 4d says "You are winning at" and "We stop at". The seller is back on every bidding page.
- 4c has no Buy it now. 7c has no green button.
- 4j uses a select mark and "Offer it to Mai".
- Buildings are photos. State land is forest, hill and rock. Country names have no pictures of their own.
- "See it on the Map" on plots is dropped.

## Work in the game that these pictures ask for
- Lease: today a small confirm. The signed page is new.
- One friend: today a tap on the name lists the home at once. The select mark and button are new.
- Photos for players' buildings: today these cards have none. The pictures used are premises.none-small.1 and premises.none-medium.1.
- 7m, 7p, 7n and the outcome lines on 4n and 6d: new words, from data the page already has.
- 7a: showing two ready built homes under the empty line is new.

## Needs a data change, so not drawn
- City or district on players' plots and buildings (PlaceSaleRow has none): needed for city chips, "in Bergen", and the place on the Map.

## Not drawn
- The bid page for state land, Build a home and Buy land: other sheets.
- A home already offered to one friend: as 4j, with "Only Mai can buy it".

## Pictures wished for
- Plots seen from the air in the same photo style as the homes.
- Norwegian shops and offices from outside, in photo style, larger than 512 px.
- One home picture per country, for the top of Country.

## Questions
1. Where should homes to rent from players be found? a) only in AirStay, as drawn; b) also as a third group in From players.
2. Should players' plots and buildings show their city? a) no, as drawn; b) yes: the server sends the city, and Plots gets city chips.
3. Should your own homes for sale show in From players? a) only in My listings, as drawn; b) also in the list, marked Yours.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
