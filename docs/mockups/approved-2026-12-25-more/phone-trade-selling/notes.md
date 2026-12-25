# Selling something in Marketplace, second round

Sheet: `(designer files) refs/phone-trade-selling/phone-trade-selling.jpg` (2400 px wide, 33 phones, the last nine cropped to their top).
Phones: `(designer files) refs/phone-trade-selling/s/<name>.png` (390 x 844 pt at 2x).
Source read: MarketplacePlayers, TradeSellPicker, TradeListingEditor, MarketMyListings, TradeMachinesSection, ClosingSalePages, MarketStrip (Features/Marketplace), PlayerInventory, SaleFee, GoodsMarketActions, BusinessMarketOnline (engine), migration 0027 (server).

One skeleton on every page: header (back, title, three dots with help and feedback), the picture of the thing, one sentence, the price or three facts, one green button, details.
A calendar means game days, a clock means real days.
Buying out, giving back, the vault, repair, the dealership, keep and withdraw all ask first, in the same small question.

## What changed in the second round
- Bargains has its home on the sheet: a shelf "Bargains this week" on Browse, "See all 4" opens the whole Bargains page (`0-browse`, `0b-bargains`). The approved picture calls the shelf "Deals this week". "Bargains" is used here because Deals is another tab.
- One number per thing. The car is worth 132 000 kr on the list, on its page and on its price page.
- List for sale has no average for a car, van or machine, because the game has none. The price starts 5% above what it is worth, as today. The average is drawn only where it exists, on the painting (`5b-list-your-painting`), and says whose number it is.
- List for sale now has The buyer pays, Sales fee 3%, You get, and the 21 real days, like Put it up for sale.
- Whole business is drawn (`3a-a-whole-business`), with the loan line on the page itself.
- A building (`3f-a-building`) and a plot (`7g-a-plot`) are drawn, with the market price, how far above it you ask, and this month's change on the page.
- The machines page and "What do you want to sell?" are one page. The word is "Machines" everywhere and the count is 5 everywhere. The row on Sell says "And 2 more on a lease".
- The bike that has not arrived is grey with its reason, and there is only one list to show it in.
- A part of a business has one slider, for the share. The price has its own title, minus, plus and typing.
- Plain words: "Tax on what you earned", "Pay back what you borrowed on it first", "Or sell it to Nilsen Bil". Age is called Age, and the count is called For sale.
- Looks shows a whole face with a hat. Garages have a real garage picture. The car and the van have the same page, and the garages moved one tap in (`4d-repair-it-first`).
- Both ways of listing end on top of My listings (`6c-my-listings`).

## Where is it

### 1. Sell
- Count of sellable things: the headline. The five rows add up to it (5 + 2 + 2 + 4 + 3 = 16).
- Machine age and state: page 2. All five there stand unused, the arriving one says so in amber, and working ones are the row "10 more are at work".
- Sell a machine: "Sell it" on the card, or a card on page 2.
- Use in a company: "Use it in Nilsen Kaffe" on the card, and "Or use it in Nilsen Kaffe" under the button on `3-put-it-up-for-sale`. With several companies it says "Or use it in a company" and asks which.
- Leased machines, money a month, weeks left, Buy it out, Give it back with prices: `1c-on-a-lease`, from the row "2 more on a lease" on page 2.
- Confirms: give back is drawn. Buy out: "Buy out the oven? You pay 17 000 kr and it is yours. No more monthly fee." Buttons: Buy it out, Not now. Without the cash the reason stands under the buttons.
- Looks: the row "Looks", opens Sell a look (another sheet).
- Buildings and businesses picker: the rows "Buildings and plots" and "Whole businesses", open page 2 at that tab.
- Items you own with value and state: the row "Things you own", `1d-things-you-own`. The state is condition and age, "At the garage" or "For sale".
- Vault row asks: `1d-things-you-own`. Today's words are "Move to inventory?".
- Empty: `7d-nothing-to-sell-yet`.

### 2. What do you want to sell?
- Three sections: the tabs Machines, Places, Businesses, each with its count. Vehicles a company owns stand under Machines. Your own car stands under Things you own.
- Block reasons: in amber, in place of the detail line, on a pale card that cannot be tapped. The others use the same place: in use, a business uses this building, the plot is let, being built, already for sale, late payment, other owners, a share is for sale, cannot be priced.
- Values: on each card. Detail lines (age, use, machines and staff): under the name.
- Empty: `7i-nothing-free`.
- Many machines: the page scrolls, and the two rows stay at the end.

### 3. Put it up for sale
- Market price: the sentence. Allowed range: the two ends of the slider.
- Slider and the Market price chip: in the middle. Minus, plus and typing the number are the same price.
- Sells fast, waits long: under the ends.
- Quantity "Selling n of m" and Price each: `3d-goods`.
- Share slider, keep 1%: `3b-a-part-of-a-business`. Whole business: `3a-a-whole-business`, the left half of the switch. It opens first, as today.
- Lease term 6, 12, 24, 36, Rent a month, no fee, the chance of a tenant, the top price: `3e-rent-it-out`, in AirStay's look because it opens from AirStay. A company that owns the place gives "Paid to NAME each week for the fixed term" and "The company gets each month".
- Loan note: the amber line on `3a-a-whole-business`, and again as a row on Details.
- Profit, last 12 months ("Too new" when there is none), what moves, fee, tax: `3c-details`. "7" opens the names of the machines in place.
- Market strip: for a building or plot the sentence, the line "5% above the market price" and the row "Market price, this month", which opens in place with the lowest and highest price and "Average of ... in Oslo, last 28 days". For a business the last row on Details.
- Buyer pays, fee, you get: on the page. For a business what you get is on the page and the rest is on Details.
- Listing days: the line with the calendar or the clock. For a business it is on Details.
- List for: the green button. While it works it says "Listing..."
- Block reasons: `7h-not-now`. A refusal after the tap stands in the same amber above the button.
- No longer yours: `7f-no-longer-yours`.

### 4. Your item
- Value: the sentence. Paid: the line under it, or a fact. Condition, age, distance: the facts.
- Repair offers with shop, weeks, gain and price: "Or repair it first" opens `4d-repair-it-first`. The gain and the lowest price are already on the row. A garage asks first.
- Stock it, one row for each dealership: "Or sell it to Nilsen Bil" on `4b-your-van`. It asks "Sell the van to Nilsen Bil? It pays you 230 000 kr and sells it to customers." Nilsen Bil and Nilsen Verksted are made up, only to show these rows.
- List for sale: the green button. Keep it: `4c-your-painting`.
- At the garage: `7a-at-the-garage`. For sale: `7b-it-is-for-sale`, with a button to the listing.
- "That item is gone": the same page as `7e`.

### 5. List for sale
- What it is worth: the sentence. Average price: the line under it, only for things others sell too (`5b-list-your-painting`).
- Price input: minus, plus, or tap the number to type it.
- List it: the green button, with the price in it. A price of zero gives the reason above it.
- "You can take the listing down any time": the line with the clock.

### 6. Your listing
- Days listed and days left: the sentence and the line under it.
- Price stepper: minus and plus, 1% of the market price for each tap.
- Fair, above, below: the line under the price. Green for fair and below, amber for above, with the allowed range.
- Save price: the green button, pale until the price is changed (drawn after a change from 38 000 to 36 100).
- Withdraw to change: `7c-price-is-fixed`.
- Renew and Withdraw: the two pale buttons at the bottom.
- Market price, you get after the fee, age, how many are for sale: the four rows.
- Company bids: `6b-bids-on-your-business`. Tap a bid to choose it, the button and the sum follow. "Worth about" opens From profit, Equipment and stock, Debts. No bids yet: "No bids yet. Asking 380 000 kr."
- This listing is gone: `7e-this-listing-is-gone`.

### Around them
- Bargains: days left, percent below usual, price and usual price, age, the part of a stock you want to buy (asked after the tap), places that go to auction: `0b-bargains`. "Sell what your closed business left" stands on top of that page when you have closed one, as today.
- My listings: the listings, deliveries, List something: `6c-my-listings`. Goods put aside for other players, homes and looks for sale follow below as rows when you have them, as today.

## To know before building
- The count today leaves looks out and counts blocked things. Here looks are in and blocked things are out, so the rows add up.
- The engine hides machines at work from Sell today. The row "10 more are at work" is new and opens the company's Equipment page.
- The espresso machine on top of Sell is new: the unused machine that is worth most. With none unused, the card is not there.
- The fee on things between players is taken when the sale is signed. The price page never said so. The rows are new, the rule is not.
- The 21 real days come from the server (migration 0027) and are shown nowhere today.
- Sending the player to My listings after List for sale is new. Today the page closes with a short message.
- Percentages, prices and names on Browse and Bargains are examples.

## Pictures I wished existed
- Larger originals of the machine photos (320 px) and vehicles (400 px). The big pictures are enlarged for this sheet.
- An estate car in one colour. The game's picture has a red bonnet and roof on a silver body.
- A photo of a plot of land, and of the outside of a small warehouse in Oslo.
- A photo of a car dealership. Two parked cars stand in for it.

## Open questions
1. Machines at work: (A) one row that leads to the company, as drawn. (B) list them all here. (C) hide them, as today.
2. Bargains: (A) a shelf on Browse with its own page, as drawn. (B) its own tab again, and the row of tabs scrolls.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
