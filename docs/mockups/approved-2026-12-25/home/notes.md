# Home: simplified mockups, before and after (second round)

## Files

- Sheet: `home/home.jpg` (2100 x 11551, six rows, three columns).
- The same rows one by one: `row-1.jpg` to `row-6.jpg` in the same folder.
- Phones (PNG, 828 x 1736, clear background), in `s/`:
  - `home-top.png` Home, top of the page
  - `more.png` one tap: More
  - `results.png` one tap: See results
  - `company.png` one tap: Nilsen Kaffe
  - `home-today.png` Home, scrolled to Today
  - `day-report.png` the day report
  - `whole-day.png` one tap: The whole day
  - `choice.png` a choice after the day report
  - `offer.png` the yes-or-no rent offer (in round one this name was the choice page)
- Made with `kit.py` (unchanged copy), `home.py`, `sheet.py`, `shot.js`, `shot_sheet.js`. Round one is kept in `round1/`. Nothing in the game repository was changed.

## What changed since round one

- Gold is 1 000 000 and the bank is 1 348 351 kr everywhere, as in the owner's screenshots.
- Home top: no offer row, no outer panel, one number badge (the bell), one filled button. The bank card is 106 points high, about 129 before.
- Today: today's own figures (result, money in, money out, better than Saturday, both deliveries with their counts). Three rows, two goals.
- Day report: headline, figure, two companies, one next step, one row to the rest, Continue. The chart and all money lines are on "The whole day", which is drawn.
- Choice and offer: small picture, each thing said once, visible back and "?" buttons, "Decide later" as a plain link.
- The moved things are drawn: More, Results, the company page, the whole day.
- A second BEFORE of Home without the popup: a Mac picture of the newest build, so another player's data.
- One story everywhere: the cafe's old coffee machine broke on Saturday 24 Oct.

## Decisions shown

- D003, D016: no decision card on Home. Choices come after the report, one at a time; unanswered ones wait in the Inbox.
- D054: slimmer card with net worth inside. D068: last 7 days. D101: fixed order. D114: drawn logos, no colour dots.
- D107: the headline says why, and the next step leads to the cause. The "paid off" stamp is cut to one green line on its company, because the page was too full. The payback countdown is not drawn (no second store in the example); it takes the second line of that company's banner on Home.
- D109: the report ends with one marked line; both stand on "The whole day". Calendar mark for game days, clock mark for real time.
- D110: the time left before goals change stands on the Goals page. It left Home because Today was too full.
- D044, D100: big choices are full pages.

## Where did it go

### 1. Home, top of the page (before: IMG_3894)

| In the before | In the after |
|---|---|
| Face with level ring | Kept. Opens the Profile. |
| Small "22" on the face | Written once, "Level 22" under the name. |
| Name, "Level 22" | Kept. |
| Flag and "24 Oct 2026" | Kept in full, above the headline. |
| Speech bubble (feedback) | More: "Feedback". |
| Gold "1 000k" | "1 000 000", in full. Opens the gold shop. |
| Pencil (change background and card) | More: "Change look". |
| Bell "9+" | Kept, inside the screen. It counts only what waits for an answer (1, the rent offer). See question 3. |
| Net worth 1 871 274 kr | Kept on the card. |
| In the bank 1 348 351 kr | Kept on the card. |
| "1 771 274 kr more than 19 days ago" | Results, last line. |
| Chip, card number, Glass picture | Kept. |
| Tap on the card opens Records | Unchanged. Also under More: "Records". |
| Bank, Invest, Goals, More | Kept. More opens a second row in place. See question 2. |
| Profit card (hidden by the popup; seen in the Mac picture): figure for 7 days | Kept, under the headline. |
| Profit card: line chart, 7 days / Month / Year, best day | Results. |
| Company card: banner, logo | Its own backdrop and its real logo. |
| Company card: manager's face | The company's page, with "Talk". |
| Company card: "-3,2k kr today" | The company's page, and the day report. |
| Company card: small chart | The company's page, with days and figures. |
| Company card: "-28,4k kr in the last 7 days" | Kept, "-28 400 kr". |
| Company card: "Booked 21 % of the week's capacity" | Kept, "21% booked this week". Also on the company's page. |
| Company card: why fewer were served | The company's page, its headline. |
| "+ Start a business" | Kept, beside "Your companies". |
| Bar: Map, Group, Next day with ring, Phone, Store | Kept. |
| Phone badge with a number | A dot. The numbers stand on the app icons inside the Phone. |
| Popup "Cheaper lease", Take, Skip, Later | Its own page after the report (screen 5). |
| "1 thing needs you" (seen in IMG_3901) | The bell's number. It opens the Inbox. |

More, opened: Change look, Records, Feedback, All apps (the Phone, which is what More opens today).

In the build but not in the screenshots, all kept: store deal card (as a row under the companies), first steps for a new player (under the sentence), the debt warning (takes the place of the sentence and cannot be hidden, D047), "See all companies" (after the last banner), the group's name (on the Group page).

### 2. Home, scrolled to Today (before: IMG_3900)

| In the before | In the after |
|---|---|
| Header with cards showing through | Same header, solid. |
| Date in the header | Beside "Today": "Sunday 25 Oct". The year is on the first view of Home. |
| Money in 1 800 kr, Money out 6 663 kr | One line under the figure. Opens the Bank. |
| "Last day of trading -601 kr" | The one big figure. |
| "2 006 kr more than the day before" | In the sentence: "2 552 kr better than Saturday" (see The numbers). |
| "On the way: 15 fabric, 4 care and cleaning products" | "2 deliveries on the way: 15 coffee beans, 4 cleaning products". Opens the list of deliveries. |
| "Rainy, 9 C in Oslo. Usual trade" | Second row. |
| "Magnus Pedersen started ads" | Third row. |
| Around town: "1 person's pay was raised to the new minimum wage" | Tap the third row ("1 more story in the news"). |
| Next goal, bar, "Reward ready, +1 gold and 12 XP" | Full ring, the reward, and "Collect" right here. |
| Season 1, step 21 of 50, bar, "Step 22: Silver leaf. 94 days left" | Kept, with a ring instead of the bar. |
| Bell 9+, Phone 5 | As on screen 1. |
| (new) | "Day report" opens the latest report again. |

### 3. The day report (before: IMG_3893)

| In the before | In the after |
|---|---|
| "SATURDAY 24 OCT" | Kept. |
| "A loss today." | The headline, which now says why. |
| "-3 153 kr", "profit today" | Kept, the one big figure. |
| "Cash after 1 348 351 kr" | "1 348 351 kr in the bank", under the figure. |
| "LAST 2 DAYS", two blocks | The whole day: seven days with names, figures and a zero line. |
| Revenue, Wages, Rent, Supplies, Marketing, Equipment, Insurance, Running costs | The whole day, same order and figures. "Revenue" is called "Sales". Each line still opens. |
| Day result | The whole day, and the big figure. |
| Contract payments -6 429 kr | The whole day, marked "not in the result". |
| Continue | Kept, the only filled button. |
| (new) | One row per company with its reason, and one next step that opens the page where you can act. |

In the build but not in the screenshot, all kept: "Also today" (new level, trophy) and "Rivals near you" are rows on The whole day; the doubling link stays above Continue when one is ready.

### 4. A choice after the day report (before: IMG_3901)

| In the before | In the after |
|---|---|
| "?" | Top right, on a visible button. |
| Fjordlund Partners | Logo and name on its own backdrop. |
| "A good trading day due" | Headline "A busy day is coming". |
| "About 1 customer expected, more than on a usual day" | The sentence, said once. |
| Flyers: customers, profit, cost, what lasts | "Hand out flyers" with the same four things and "Choose". |
| Price rise: profit, what lasts | "Raise the price 10%" with the same things and "Choose". |
| Later | "Decide later", a plain link. It waits in the Inbox until Next day. |
| Home and the bar, dimmed behind the popup | Not shown. Home comes after the last choice. See question 1. |

### 5. A yes-or-no offer (before: the popup in IMG_3894)

| In the before | In the after |
|---|---|
| "Cheaper lease at Nilsen Group" | Headline, and the cafe's name on its backdrop. |
| Rent 25 % lower for 26 weeks | First line. |
| Fee 3 646 kr now | Second line. |
| Saves 23 700 kr | Third line, in green. |
| Take, Skip | "Take the offer", "No thanks". |
| Later | "Decide later", a plain link. It waits in the Inbox for 6 days, and the bell shows 1. |

## The numbers

- From the owner's screenshots: net worth, bank, gold, all nine money lines, contract payments, the offer, Nilsen's 7 days (-28,4k), booked 21%, Sunday's -601, 1 800 and 6 663, season step and days left. "Nilsen Group" is drawn as the cafe Nilsen Kaffe.
- Made up: the broken coffee machine (repair 2 400 kr inside the real 2 733 kr of running costs), the split of Saturday between the companies (-3 365 and +212 = -3 153), the day by day charts (they add up to -28 400 and -27 220), the landlord Kari Holm, the 6 days, exam week, and the two moves in screen 4 (+390 kr for 120 kr; +153 kr for free). In the screenshot flyers cost 16 kr and bring 517 kr, so there was nothing to decide.
- Changed on purpose: "2 006 kr more than the day before" became 2 552 kr, because Saturday's report says -3 153 kr and Sunday says -601 kr.

## Found on the way (worth a look in the game)

1. Build 75 disagrees with itself: Home says -601 kr is 2 006 kr more than the day before, the report of the day before gives a difference of 2 552 kr.
2. The offer's figures (fee 3 646 kr, saves 23 700 kr at 25% for 26 weeks) mean a rent of about 521 kr a day before the fee, or about 601 kr if the saving is after it. The report shows Rent -233 kr.
3. The season shows 94 days left, while D111 makes a season 90 days. Drawn as 94.
4. Across the mockup areas: the company sheet uses Bergen and the manager Amara for Nilsen Kaffe. Home uses Oslo and Magnus Pedersen, as in the owner's screenshots. One of them should give way.
5. The bell and the Phone badge partly count the same things (both include the Inbox).

## Pictures I wished existed

1. Steel warehouse backdrop with a brighter top third. It is almost black behind the header.
2. One single gold coin for the header. Only stacks and piles exist.
3. Company backdrops wider than 768 px. On a full page they turn soft.
4. Small pictures for daily moves: a stack of flyers, a price tag.
5. A plain delivery box.
6. The four moods (calm, smile, proud, worried) for every face.

## Open questions

1. The bottom bar on the report, the choice and the offer.
   - A. No bar until you are back on Home. (as drawn)
   - B. The usual bar stays on all of them.
2. What More does on Home.
   - A. It opens a second row in place: Change look, Records, Feedback, All apps. (as drawn)
   - B. It opens the Phone as today, and the brush stays in the header.
3. The number on the bell.
   - A. Only what waits for your answer. (as drawn)
   - B. Everything unread, as today.
