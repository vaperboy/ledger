# Company pages, simpler: notes (second round)

Sheet: `company/company.jpg` (2400 px wide, five parts, before on the left).
Phones (PNG, 2x, clear corners) in `company/s/`:

| Page | File | Data |
|---|---|---|
| Company, Today | `today.png` | Fjordlund Partners, the owner's numbers |
| Company, Manage | `manage.png` | Fjordlund |
| Lessons and prices | `lessons.png` | Fjordlund |
| Supplies | `supplies.png` | Fjordlund |
| More of the company, open | `more-company.png` | Fjordlund |
| Price as it opens, 510 kr | `price.png` | the owner's service |
| Price dragged to 430 kr | `price-changed.png` | the same page |
| What is in 510 kr | `price-parts.png` | the owner's service |
| More of the price, open | `more-price.png` | the owner's service |
| Accounting hours, as it opens | `sup-hours.png` | the owner's sellers and prices |
| Furniture, after tapping Oslo | `sup-furniture.png` | the owner's sellers and prices |
| More of a supply, open | `more-supplier.png` | the owner's deal for furniture |
| Harbour warehouse, none yet | `warehouse.png` | the owner's numbers |
| Harbour warehouse, owned | `warehouse-yours.png` | the same savings, the rest is an example |
| Extra, cafe: Today | `today-kaffe.png` | example |
| Extra, cafe: What is in 46 kr | `cup.png` | example |
| Extra, cafe: Milk | `milk.png` | example |

Made with `pages.py`, `k2.py`, `k3.py` on an unchanged copy of the kit (`kit.py`), then `shot.js`, `sheet.py`, `sheet.js`, `cut.py`. The first round is in `old/`. Nothing was written in the game repository. No new art was generated: `prep2.py` and `milk.py` cut pictures out of the game's own art.

## One frame on every page
1. Header: back, title, at most one button (the brush on the company page).
2. One sentence that says how things stand, with its picture.
3. One main action, or none while nothing needs doing (the price page).
4. Facts, with good (green) or bad (red) where it helps.
5. Rows to go deeper.
6. One line "More", always at the same height above the bar. Its page is one flat list and ends with Send feedback.

## Where did it go

### 1. Company page (before: IMG_3906)
| Before | After |
|---|---|
| Back | Back, same place |
| Company name in the top bar | Name with the real logo under the company's backdrop |
| Pencil (looks) | Brush, top right |
| Layers (switch company) | More, first line |
| Gear (settings) | More, Settings: papers and licences, name and owners, let Piotr decide, close for a while, sell, close for good |
| Speech bubble | More, Send feedback |
| Sales, last 7 days 550 kr | Today, "Came in 550 kr" |
| Empty chart | Today, two bars with their numbers. "Day by day" opens Results |
| Brand emerging | More, Brand and research: "Just starting" |
| Best seller | Today, under Lessons and prices ("Best: standard lesson"), and on that list |
| "Accounting hours runs out today" | Today (row Supplies, all three named) and Manage (sentence and Order) |
| Three services with picture, price, arrow | Lessons and prices, one tap from Today and from Manage |
| "Service" on each row | Dropped as a word: the page is called Lessons and prices. The type is unchanged |
| "0,1 a day" | "about 1 a week" on the same row |
| On and off switches | Lessons and prices, on each row |
| Add a service | Lessons and prices, the button "Add a lesson" |
| Five supplies with days left | Supplies, one tap from Today and from Manage |
| Fifth row hidden behind the bar | Furniture, fully visible |
| Bottom bar with the 7 on Phone | Same. Group is lit, because companies live there |

### 2. Price (before: IMG_3905)
| Before | After |
|---|---|
| Fjordlund standard service, Fjordlund Partners | Title "Standard lesson", company under it |
| Speech bubble | More, Send feedback |
| Set by Piotr Henriksen | "Piotr set it." at the top |
| Change | Drag, or tap minus or plus. Giving it back: More, Let Piotr set the price |
| Price 510,42 kr | 510 kr, the big number. Typing an exact price: tap the number |
| Market price 510,42 kr | "Others ask 510 kr" on the line |
| Cost each 15,31 kr | "15 kr costs you" |
| What is in 510,42 kr | The same row on the page, and in More |
| All prices | More, and on Lessons and prices |
| More (a sale for some weeks) | More, A sale |
| Stop selling this | More, or the switch on Lessons and prices |
| Use this price | "Use 430 kr", only after a change |

### 3. Suppliers of one good (before: IMG_3908 and IMG_3909)
| Before | After |
|---|---|
| Suppliers, Fjordlund Partners | Small line under the title |
| Speech bubble | More, Send feedback |
| Accounting hours / Furniture | Title and picture |
| Average per 10 h / per 10 pcs | Third or second fact: "average for 10 hours", "average for 10" |
| No change this week | "same as last week" |
| Local or imported | More |
| Supplies 2 a week | "2 you use a week, all covered"; More, Your deal: "2 a week delivered" |
| Paid when ordered | More, Your deal: "paid each time" |
| Covers the whole weekly need | "all covered" in green |
| Group discount 1 % | Fact on Accounting hours, and on every More |
| Cancel contract | More, End the deal ("It still delivers for one more week") |
| Reliability, Price, Delivery | Most reliable, Cheapest, Fastest. Fastest sorts by days, as Delivery means. Paying for faster delivery: More, Delivery speed |
| Government imports, three times | Named by place (Oslo, Tromsø, Bergen harbour). "Government" stays on each row, so the rule that government imports are always there is unchanged |
| Harbour and industry (hours), Bergen harbour (furniture) | Bergen harbour in both: one name for one place. To confirm that both mean the same place |
| Distance | Same line. Bergen shows "in your city" or its delivery days |
| No deliveries yet, 100 % on time | "No deliveries yet" or "New to you", "Always on time" |
| 436 kr per 10 pcs, 16 % below average | "436 kr for 10", "84 kr below average" |
| Yours | Same tag, beside the name |
| Arrow to the seller's own page | "See the seller", under the button |
| Building symbol | The harbour picture of that place |

### 4. Harbour warehouse (before: IMG_3910)
| Before | After |
|---|---|
| Back, title | Same |
| Speech bubble | More, Send feedback |
| Would save every month 2 469 kr | The sentence |
| Nilsen Group, goods cut off, 2 404 kr | Same row, same goods in short words. A tap shows every good |
| Fjordlund Partners, 64,57 kr | Same row, 65 kr, with its real logo |
| Not available yet. Sign in and try again soon. | Row "Rent a corner from a player: Nobody offers one yet". It opens the list |
| Green page, purple bar | One colour mood, the group's own |

New on this page: the button "See warehouses on the map". The player asked, so the map shows them with prices; the player picks.

## Under each More
- Company: switch company; brand and research, places here and abroad, jobs and offers; papers and licences, name and owners, let Piotr decide, close for a while, sell, close for good; send feedback. (drawn)
- Lessons and prices: who sets prices, a sale, send feedback.
- Supplies: harbour warehouse, deals with players, vans, send feedback.
- Price: all prices, a sale, let Piotr set the price, what is in it, stop selling, send feedback. (drawn)
- One supply: your deal, end the deal, local or imported, delivery speed, harbour warehouse, send feedback. (drawn)
- Harbour warehouse: how it saves; when you own one also tenants and sell; send feedback.

## New, or changed from an approved picture: please confirm
1. Order buttons (Manage, Supplies, Accounting hours) are NEW. In the build goods arrive by themselves and there is no way to order early.
2. Suppliers: you choose on the list and use one button. Approved on 24 Dec: open the seller's page and buy there. That page is still there under "See the seller".
3. Price: one row of ten people. The approved page has twenty; the cup is one tap down, as approved.
4. Manage: supplies and stock are one tile. Licences and brand moved to More.
5. Today: the big money figure is inside the sentence, with two bars under it.

## Numbers
- 550 kr at 510 kr is 1,08 lessons: the build sells parts of a lesson. The phones say "about 1 lesson" and the sheet explains it.
- 32 lessons a week = 15 592 kr that went out, divided by the 495 kr each lesson leaves.
- 430 kr: 7 of 10 say yes in place of 5, so 1,08 becomes about 1,5 lessons; 415 kept each; about 90 kr more a week.
- Accounting hours: average 6 965, so 1 157 below, 529 above, 627 above. 2 hours at 5 808 for 10 is 1 162 kr.
- Furniture: average 520, so 84 below, 72 below, 155 above. 675 less 436 is 239.
- Warehouse, owned: 2 469 saved + 2 700 rent (90 m² at 30 kr) - 1 500 upkeep = 3 669 kr. 60 + 90 + 50 = 200 m².
- Cafe: 96 600 in, 84 200 out, 12 400 left. Cappuccino 46 = 4 + 3 + 6 + 3 + 4 + 26. Milk: 149 less 126 is 23 for 10 litres, 140 litres a week, 322 kr.

## Invented, so the owner can correct it
"Tutoring in Bergen", the names Standard, Extended and Premium lesson, how many say yes, 3 480 kr for the three orders, 9 days of furniture (the row is hidden in the screenshot), delivery days per seller, 3 people, no reviews yet, Piotr's plan, rent, upkeep and size of the owned warehouse with its tenant Fjord Catch, and everything about Nilsen Kaffe. "car..." in the screenshot is read as "care products".

## Pictures wished for
1. One clean picture for each bought good: milk, coffee beans, paper cups, paper and office goods, accounting, legal and marketing hours. (Used: parts of existing product pictures.)
2. Buildings for dairy, wholesaler and government import. (Used: a brick factory and the three harbour pictures.)
3. A harbour quay as ground for the warehouse pages. The building stands on a soft glow now.
4. Company backdrops about three times larger: they are 768 px wide.
5. Piotr with a worried face, for days when the company loses money.

## Seen, not solved here
- "Runs out today" stands beside "covers the whole weekly need" in the owner's own screenshots. Question 1.
- A firm that buys accounting hours from "Government imports" at a harbour is odd wording. That is a rule, not a layout.
- The harbour page told a signed-in player to sign in.

## How the pages move into each other
- Today or Manage to a list: the row or tile grows into the page; the bar stays.
- List to price: the small picture stays where it is, the price grows out of the row.
- Price: people turn and the numbers roll while the finger moves. Nothing else moves.
- Suppliers: the marked frame slides to the seller you tap and the button changes its words.
- Back plays each move in reverse.

## Open questions
1. Supplies "run out today" although a deal covers the week. What should the page do?
   - A (drawn): keep the warning and add Order now. New in the game.
   - B: no warning while a delivery is on its way, only "next delivery tomorrow".
   - C: hours come from the firm's own people and cannot run out.
2. Where do you choose a supplier?
   - A (drawn): tap one on the list, one button below. Its own page is "See the seller".
   - B: as approved on 24 Dec: open the seller's page and buy there.
3. Where does the feedback button live?
   - A (drawn): last line of every More.
   - B: as A, and testers also keep the speech bubble at the top right.
