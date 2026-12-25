# Buying from other players and finding things, second round

Sheet: `(designer files) refs/phone-trade-player-deals/phone-trade-player-deals.jpg` (2400 px wide, 30 phones, the last three cropped to their top).
Phones: `(designer files) refs/phone-trade-player-deals/s/<name>.png` (390 x 844 pt at 2x).
Source read: MarketListingPage, MarketplacePlayers, DealChatHost, DealScreen, MarketFilterSheet, MBScreen (the three dots), and migrations 0027 and 0079 (server).
Same look, header, tabs, buttons and bottom bar as the sheet "phone-trade-selling". The estate car (139 000 kr, worn, 6 years, 84 000 km) is the one listed there. First round is kept in `round1/`.

## What changed in the second round
- Your opened request has "Talk to Jun" (`3b-your-requests-opened`), and the chat it opens is drawn from the buyer's side (`4f-chat-as-buyer`).
- Waiting, Accepted and Declined rows are drawn open (`3c-other-requests`), each with a sentence, a chat button and one place to go.
- After Buy now has its own page: "Jun has your request", You pay 240 000 kr (`1b-your-request`). After an offer: `1c-your-offer`.
- The three dots: see the list below. One is drawn open (`4g-three-dots`).
- Not enough money: Make an offer is the green button, Buy now is pale, the reason is said once. The choices with the too expensive ones pale are drawn (`2e-offer-you-can-pay`).
- Name a price runs from 126 000 to 138 000 kr, so both ends can be sent.
- The buttons of a listing stand at the bottom in every state. Picture, facts and seller stand in the same place too.
- Plain sentences: "If Jun says no, you get it back", "It is with your things now", "You are looking at Norway", "18 days left", and the empty Deals page.
- Bargains: a shelf on Browse with its own page (`0-browse`), the same as on the selling sheet.
- Your own listing: the row "This is you" is gone, so no two faces look alike. The green button is Answer Amara.
- Dates add up: listed 3 real days ago, Amara's offer yesterday, so 2 real days are left of 3.
- "Buy it, pay 18 000 kr more" on the listing, in Deals and in the chat. The page also says that No thanks gives the 192 000 kr back.
- A price for you has the facts and the days left again.
- Deal chat: the two large figures and the bar are gone. The messages are the large figures.

## What the three dots hold
- Marketplace (every tab), your own listing and a listing that is gone: Help, Send feedback (as today).
- A player's listing, Talk to Jun and the deal chat: Report or block with the player's name, Help, Send feedback. Report and block are on the player's profile today and stay there too.
- Name a price, Sale contract, Receipt, Filter and Browse a country: no dots. They are one step each, and Back leads to a page that has them.

## Where is it

### 1. A player's listing
- Price: the big sentence. Condition, Age, Distance: the three facts. Posted: the line with the clock.
- Seller card: the row with the face, level and online state. A tap opens the profile. Offline it says "Seen 5 h ago".
- Talk to seller: the green button.
- Request note, "money is held", Withdraw request: `1b-your-request` and `1c-your-offer`.
- "X made you a price", accept and pay, No thanks: `1d-a-price-for-you`.
- Withdraw listing: `1f-your-own-listing`. It asks first, with today's words. Without an offer, the row and Answer are not there and Withdraw is the only button.
- Your own name and level: on your Profile, no longer on your listing.
- Receipt with date, reference and link to your things: `1e-receipt`. After Buy now it has one line, Paid to Jun Watanabe 240 000 kr.
- Sold or gone: `1g-gone`.
- An item without age or distance (a watch, a machine) shows only the facts it has.

### 2. Talk to the seller
- Asking price: the message from the seller.
- Buy now: the green button, with the price. It is still press and hold, as today.
- "Held until X answers": the lines above the button.
- Make an offer: the pale button. The five choices, 50 to 90 percent with amounts, and Send offer: `2b-make-an-offer`.
- One offer only: the line under the title on `2b`, and `2c-your-offer-is-used`.
- Not enough cash: `2d-not-enough-money`, `2e-offer-you-can-pay`. With less than 50 percent, all five are pale and Send offer is pale.

### 3. Deals
- Wants to buy from you, with Accept, Decline, Discuss: the open card on `3-deals`.
- A tap on a row opens it in place, a second tap closes it. A tap on the picture or name of an open card opens the chat, the same as its button.
- Price offered: buy, Talk to Jun, No thanks. Waiting: Talk to Selma, Withdraw. Accepted: Talk to Stein, See the watch (Things you own). Declined: Talk to Samir, See the listing (you can still buy at the full price there).
- Statuses: on the right of each row. "Waiting for the seller" and "Waiting for them" both read Waiting, because the name stands beside it.
- Online or offline: after the name on an open card.
- Asking price: on an open card for things you sell. For your request it is in the chat ("Jun asked 240 000 kr") and on the listing.
- Count on the tab: Deals 2. Unread messages: the red count sits on the Talk button, as today.
- Empty: `3d-no-deals-yet`.
- Pull down to refresh and the pulse on a new deal: unchanged, not drawn.

### 4. Deal chat
- Offer and ask figures: the messages. How far apart: the big sentence.
- Accept, Name a price, Decline: at the bottom.
- Message history: the messages scroll. "Read" is under your last one.
- Counter price: `4b-name-a-price`. A typed number outside the two ends makes Send price pale, with "Name a price from 126 000 to 138 000 kr" above it. For other prices the ends are always one step inside.
- After sending: `4c-waiting-for-them`.
- Signing page with fee and "final once you sign": `4d-sign-the-sale`, `4e-signed`.
- When you are the buyer: `4f-chat-as-buyer`. While you wait, the button is Withdraw. When a deal is over, the messages stay and there is no button.
- Report or block: the three dots, `4g-three-dots`.

### 5. Filter
- Eight categories and All: Kind. Three orders: First in the list. Two switches and the Country row below.
- The choices after you tapped them: `5b-filter-chosen`. The result: `5c-browse-filtered`.
- Nothing matches, Show everything: `5d-nothing-matches`.

### 6. Browse a country
- All 23 countries on one page, no scrolling. The current one is on top with a tick.
- One tap chooses and goes back.
- From Materials: `6b-another-country`, the label with the flag opens the countries. For sale, wanted a week, price and the change in 4 weeks are kept.

### Bargains
- Today a tab. Here the shelf "Bargains this week" on Browse, and See all 4 opens the whole page, drawn on the selling sheet as `0b-bargains`. While a filter is on, the shelf steps aside.

## To know before building
- Item deals between players write no chat messages today. Only company offers and supply requests do (migration 0079). The history on page 4 needs the server to write one line for each offer and answer.
- A deal ends by itself 3 real days after the offer, also when a price was named in between, and a listing after 21. The game never shows this. The clock lines are new and need the end time from the server.
- After Send offer and Buy now the player lands on the listing, as today.
- "Show 4 things" counts while you choose. The count is new.
- Small labels with a cross on Browse: today only some choices show there.
- The receipt is a full page here, a slip over the page today. "Held from your offer" and "Paid now" are new lines.
- The offer choices start with none chosen. Today 90 percent is chosen for you.
- The row with Amara's offer on your own listing, and Answer Amara, are new. They lead to the chat.
- 1 240 things, the material prices, names and amounts are examples.

## Pictures I wished existed
- Larger originals of the vehicles. They are 400 px wide, so the big picture is enlarged.
- An estate car in one colour. The game's picture has a red bonnet and roof on a silver body.
- The countries' flags in the game's own style. The flags here are the ones of a drawing font, and an iPhone draws its own.

## Open questions
1. The deal page and its chat: (A) one page, as drawn. (B) two pages, as today.
2. Deals: (A) the first one open and the rest as rows, as drawn. (B) all as rows. (C) all open, as today.
3. When Jun says no to your one offer: (A) you can only buy at the full price, as today and as drawn. (B) one more offer after some days.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
