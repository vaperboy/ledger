# Inbox: what opens from a message (phone-money-inbox-pages), second round

Sheet: `phone-money-inbox-pages.jpg` (2400 px wide, 33 phones, 3 per row). Single phones: `s/*.png`. The first round is in `old/`.
Look: the newest Inbox (`simple/phone`): white page, orange-brown accent, back left, three dots right, same bottom bar.
Sources read: `Features/Inbox/InboxView.swift`, `InboxMailRow.swift`, `InboxDocumentView.swift`, `Features/Friends/PrivateOffersView.swift`, `PrivateOffersModel.swift`, `Businesses/MarketResearch.swift`, `ManagerWeek.swift`, `SaleListings.swift`, `BusinessMarketOnline.swift`, and migrations 0002, 0099, 0132, 0192, 0240, 0255.

## Where is it

### The Inbox (0): only the lines are redrawn
| Approved line | Line here | Why |
|---|---|---|
| Kari: "Lower rent for Nilsen Kaffe if you stay" | "Cheaper rent for half a year" | The same words as the page |
| Amara: "Offers 96 000 kr for your coffee roaster" | "Private offers, 2. Amara offers 410 000 kr for Nilsen Kaffe" | Private offers are only for companies |
| not there | "Pay requests, 2. 2 people ask for more pay" | The grouped row |
| 3 need your answer | 6 need your answer | Ingrid 1, Kari 1, pay 2, offers 2 |

The red number on the Phone tab follows this count: 5 after one answer, 7 when Amara names a price, 4 when no offer is left.

### 1. Message (1, 1b to 1f)
| Today | In the picture |
|---|---|
| Pin, Unpin | Three dots (1b). A pinned message says so under the date (1d) |
| Help, feedback | Three dots, on every page |
| Sender with face | Large face and name. An office or a firm without a face has a drawn logo (1d, 2); the city has a house from its own map (1f) |
| Date and age | Under the name (1e) |
| Title, body | Big title, then the text |
| Outcome | "Repaired for 2 400 kr. The café stayed open." (1e) |
| Handled by <name> | On the answer bubble (1e) |
| Link button | Main button: "Pay in Bank" (1d), "See the contest" (1f). Same place for "Open your profile" and "Open <app>" |
| Mark read | Under the link (1d, 1f), or the main button when there is no link (1e) |
| Answers on an open message | The buttons at the bottom (1, 3b, 3d) |
| Cost confirmation | Popup with the price on the button (1c) |

### 2. Report (2, 2b to 2e)
| Today | In the picture |
|---|---|
| Issuer, reference, date | Beside the logo |
| Title | Big title |
| Section headings and every line | Summary (first line, larger), the topic (one row per line), Recommendation |
| Bars with label and number | 2e. No report in the game sends bars today, so 2 to 2d are what the builder gets |
| Read on open | No button; said under 2 |
| Back to the Inbox | Arrow, top left |

The engine's lines, and the plain words drawn for them (every line is kept):
- "Your prices are -4.0% against the market average": "Your prices are 4% lower than the market average."
- "Competing players charge from -3.0% to +6.0% against the market": "from 3% less to 6% more than the market"
- "<item>: -10.0% against its market price", only when 5% or more off: "10% under its market price". Otherwise the line "Your items are all at their market prices"
- "Season: x. Economy: y", "Competitor pressure takes x of demand now; in 8 weeks it will be y": 2c
- "N competing players in your market; the biggest is A, run by B", up to three players with size, health and price, "Their moves take x of your demand": 2b
- "Best next product", "Next best": 2d

New here: one button to the page the report is about (question 1).

### 3. Grouped messages (3, 3b to 3d)
| Today | In the picture |
|---|---|
| Group name | Header title "Pay requests" |
| Every message answerable in place | One card open with its answers. A tap on a closed row opens that one |
| Company on every card | After the name on the open card, first word of the text on a closed row |
| Open one message, Back to the group | "Open the message" (3b, 3d), arrow back |
| Closes when none are left | Last sentence of 3c |

Answers, the same in the group and on the opened page:
- A worker's raise, asked by the manager: Give the raise (today "Approve"), Say no (today "Not now", "May leave").
- A manager's own raise: Give the raise ("Grant the raise"), Wait 4 weeks ("Delay 4 weeks"), Say no ("Decline"). The game gives only managers the third answer.

### 4. Inbox options (4, 4b, 4c)
| Today | In the picture |
|---|---|
| Every company or one | Row "Company": Both, or one ("All" from three companies on) |
| Everything, Money, Team, Property, Rivals, Customers, Reports, Updates | Row "About", all eight |
| Mark all read (all messages, open decisions stay) | Three dots, as in the approved Inbox: "Mark all 24 as read. Not only these 5. Questions stay open." |
| Search, Read all (header buttons) | Three dots (4c) |
| Filtered list | 4b: the choices with a cross, and "Show all" |

### 5. Private offers (5, 5b to 5n)
| State today | Page | Choices |
|---|---|---|
| Selling, open | 5b whole company, 5h a part | Accept, Name your price (once), Decline |
| Confirm a sale | 5c, 5i | Sell, Keep it |
| Refused | 5d | the reason, and the same choices |
| Counter with price field | 5e | tap the number to type it, minus, plus, slider |
| Selling, you named a price | 5f | none today; "Back to your offers" |
| Selling, price agreed | 5g | Accept, Decline |
| Buying, open | 5j | Take back |
| Buying, they named a price | 5k, confirm 5l | Accept the price, Decline |
| Buying, price agreed | 5m | Take back |
| Sold, Declined, Taken back, Ended | 5n | none |

Also kept: title and who offers what (every page), the counter ("You asked", "Amara asks", with the first offer beside it), days left with the clock.

## Money, as the server counts it
- Buyer: price plus 2% transfer tax. Price and tax are both held. 260 000 + 5 200 = 265 200. 295 000 + 5 900 = 300 900. 120 000 + 2 400 = 122 400.
- Seller: price minus 3% fee. 410 000 - 12 300 = 397 700. 450 000 - 13 500 = 436 500. 96 000 - 2 880 = 93 120.
- Read both rates from the server; they are rules that can change.
- Today neither the tax nor the fee is shown on an offer.

## Rules the builder needs
- Two kinds. `company`: a friend's whole company. `business`: something listed in Marketplace, whole or a part, from anyone.
- Never "he" or "she": the offer has only a name. Use the name.
- "the café", "the flower shop" and "the firm" come from the trade. If the trade is unknown, use the company's name.
- A part says "30% of <name>" everywhere, also in the confirm popup: "You keep 70%".
- Buying a part or any listed company finishes at once when you accept the price: the popup then says "This cannot be undone." Buying a friend's company waits for the seller (5l, 5m).
- When a price is agreed, the seller's game tries to finish the sale by itself when it opens. 5g is seen only when something is in the way.
- Limits for a named price: at most one and a half times the value. The server also allows less than the offer, down to half; the slider starts at the offer.
- Offers last 7 real days. Finished offers stay 7 real days.
- Calendar mark = game days. Clock mark = real days.

## What the offer data lacks today (needed for these pages)
- `read_private_offers` sends kind, target, title, amounts, status and name. It must also send: trade, share, logo, value, tax rate, fee rate, and whether the other player is a friend.
- The share is missing from the title of a `business` offer; it is in `company_listings.share`.
- Trade and logo exist on the server (`companies_public`, `company_listings.trade`, shared company looks). The city does not come along, so it is not written.
- The picture of another player's company is the picture of its trade (Lunde Blomster: flowers). Your own company has your banner. With no trade known, the page starts with the face (5m).

## Invented for the pictures
Players' companies and all amounts, guests in the contest (the game's message has only the text), the numbers in the reports, the customers a week in 2e, the building work in 5d (the game's own refusal text, in plain words), the three steps in 5m.

## Pictures wished for
- More calm faces for players. Only Amara and Jun are plain, so they are the only players here. Jun has the same face as Håkon on the People sheet.
- A sender picture for the tax office, the city and the research firm, made for them. A shield, a house from the map and a falcon stand in.
- A larger picture of the coffee machine (the file is 320 px).
- A banner that shows a café. Nilsen Kaffe has the agreed harbour at dusk everywhere; only its name and logo say café.

## Open questions
1. Should a report end with a button to the page it is about? A: yes (drawn). B: no, only the arrow back, as today.
2. A worker's raise has two answers, a manager's has three. A: as the game does now (drawn). B: "Wait 4 weeks" for workers too.
3. Naming your price: A: start at the offer (drawn). B: also allow less than the offer, as the server does.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
