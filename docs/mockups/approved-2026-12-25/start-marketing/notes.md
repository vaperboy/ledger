# Start: founding a company and marketing, made simpler (second round)

Static mockups for the owner's approval. Nothing is built from them yet.

## Files
- Sheet (before left, after right): `start/start.jpg` (2400 x 15921, checked at full size and at 1300 wide)
- Phones (PNG, 816 x 1724), folder `start/phones/`: `01-marketing-ad-just-started`, `02-marketing-a-week-later`, `03-marketing-say-what-you-want`, `04-marketing-three-agencies-answer`, `05-place-calm-map`, `06-place-tap-a-price`, `07-place-list`, `08-place-city`, `09-make-it-yours-home-firm`, `10-make-it-yours-shop`, `11-ready-to-open`, `12-ready-change-parts`, `13-ready-to-open-signed`
- Made with: `start.py` and `mappages.py` (phones), `sheet.py` (sheet), `gen/scene_s.py` and `dim.py` (the calm map), `sign/` (signs on the shop front), `prep3.py` to `prep5.py` (cut-out pictures), `kit.py` (unchanged copy of the kit).

## Rows of the sheet
| Row | Before | After |
|---|---|---|
| 1 Marketing while a campaign runs | IMG_3907 | 01, 02 |
| 2 Marketing: asking an agency | IMG_3911 | 03, 04 |
| 3 A place on the map | Our own test picture of the place step, 23 December, London. The owner had no screenshot of this step, and the sheet says so. | 05, 06 |
| 4 The list and the city | IMG_3895 | 07, 08 |
| 5 Make it yours | IMG_3896 | 09, 10 |
| 6 Ready to open | IMG_3897 | 11, 12 |
| 7 Money and signature | IMG_3898, IMG_3899 | 13 |

Examples: Fjordlund Partners (tutoring, owl, plum, Old library backdrop) and Nilsen Kaffe (cafe, anchor, navy, harbour backdrop). City: Bergen, as chosen on the owner's phone.

## What changed since the first round
- 01: one sentence, one bar, one price. Days left, "Day 3 of 14" and "Numbers in 4 days" are gone.
- 02: the price is on the button, the bars have numbers, the three figures became the headline.
- 03: the headline is the question to the player. One short line, no card. "Best for shops" is back on the old ad.
- 04: two posters with two different pictures and layouts, real cut-out photos, no paper squares. "Bold" is said once.
- 05: everything that is not a free cafe place is dimmed. Each price points at its house. No striped plots, no home pin, no search bar, no text on the map. The sentence stands on a solid card with one button.
- 06: the picture is the house itself, because the shop is empty. The labels are whole phrases.
- 07 and 08 are new: the list and the ten cities, so it is visible that they survived.
- 09: one preview, sentence on top, one row of four backdrops that fits. No colour row (D114).
- 10: the same yellow house as in 05, 06 and 07, with the sign on its real front. The three kinds of sign are shown on that house.
- 11 and 13: two rows instead of a paragraph, only "Sign here", both warnings in plain view, "for private customers" kept.
- 12: tutor words ("Who teaches?", "Books and paper").
- The sheet marks three open choices with gold labels and lists them at the bottom.

## Where did it go

### IMG_3907, Marketing with a campaign running (01, 02)
- Back arrow, title, company name, feedback bubble: same, in the header.
- Street view of the shop (black boxes): the company's own backdrop behind the poster. A company with a shop shows its real house here.
- Poster (headline, picture, company name): same, as a real poster.
- "Week 1 of 2": on the bar. In 02 on the last row.
- "Lie Studio. Loyalty club and newsletter": last row. In 02 "Loyalty club and newsletter" is one tap away, behind that row.
- "The first numbers come when the week is over.": the sentence under the headline.
- "Run one more week": the main button, now with its price.
- "Stop it": the quiet button beside it. It still asks before stopping.
- Bottom bar: same (the red count on Phone stays, it is only not drawn).
- Known to the game but not in the screenshot: price in all (01 on the bar, 02 behind the last row), bars, new customers, money after the price, interest in the ad ("People still like the ad", later "People are getting tired of it").

### IMG_3911, Marketing with an old ad (03, 04)
- Back arrow, title, company name, feedback bubble: same.
- "Running now", "1 500 kr a week": same, heading of the last part.
- The ad row: same. Its name is "Social media ads" (no real brands). "Broad reach, best for consumer brands" became "Reaches many people, best for shops".
- "Stop": same, on the row.
- Bottom bar: same.
- Added because the screenshot had no way to an agency: the game's own request (what, from whom, how much) as one sentence and one button.
- 04 is the game's own next page: three posters, agency, person, stars, price, weeks, where it runs, how bold, "Go with this one". "Change what you asked for" is "Change my wish". The agency's level and its earlier jobs open from the agency row.

### The place step, our test picture (05, 06, 07)
- Trade picture, "Bakery and pastry", city: the header (step and city) and "4 free places fit a cafe".
- Three places with picture, size, rent, money up front: every free place that fits, on the map (05) and in the list (07) with the same four facts.
- Names like "Standard commercial unit": the real address. How good the place is stands on the card as three reasons.
- The middle place marked and rented if nothing is picked: gone on purpose. Nothing is picked. The player rents one. The sheet says it.
- Rent or Buy: "Rent this place" and "Buy, 3.1M kr" on the card (06).
- Deposit, making it ready, moving later is possible: under "Details" on the card.
- "Already taken. Choose another place." and other refusals: in the list on the dimmed row (07), on the card in place of the reasons.
- "How you sell" (trades that can sell two ways): stays in step 2 as one page after the place. Not drawn.
- "Back": the arrow in the header. "Review": the player goes on by renting or buying.
- Feedback bubble: on the City page (08) and on every other step. On the map its place holds the city.

### IMG_3895, the city list (08)
- Back arrow, title "City": same.
- Ten cities: the same ten, biggest first. "Chosen": a gold name and a check mark.
- Added: people and rent beside each city. Both numbers are in the engine today (`countries.json`, `city_market.json`).

### IMG_3896, Make it yours (09, 10)
- "Found a company", "Step 3 of 5", feedback bubble: "Make it yours", "Step 3 of 4", bubble.
- Shop preview: 09 the company card, 10 the rented house with the sign.
- "Name on the sign" and the field: same. In 09 it is called "Name".
- "Leave it empty and one is chosen for you.": the grey text inside the field when it is empty.
- "That name is not allowed.": same, under the field.
- Six colours: removed by the owner's decision D114. The backdrop gives the colours. 09 shows four backdrops, "See all" opens the rest. A shop changes its backdrop with the brush on the company page.
- Board, Painted, Neon: same in 10. In 09 it comes when the firm moves into a shop. Open question 3.
- "Back": the arrow. "Next, get ready to open": same.

### IMG_3897, Ready to open (11, 12)
- Small, Standard, All in: same, first on the page. Standard is today's starting value.
- Team (Core team, Full team): 12, "Who teaches?" with "Only you" and "You and a tutor". Other trades use their own words.
- Extra equipment (Later, Buy it now): 12.
- Opening goods (Full stock, Half, None) and its note: 12, "Books and paper" with All, Half, None.
- "Opens with 48 725 kr": "You pay now" on the paper.
- Orange text about share capital and tax: on the paper, "30 000 kr of it stays locked. Profit is taxed twice."
- "Next, money and signature": not needed, both are on this page. Open question 2.

### IMG_3898, money and signature (11, 13)
- Company name: letterhead with the logo.
- Total price, left in your account, each month after opening: the three amounts.
- "See details": the row "30 000 kr of it stays locked. Tap for all price details." Behind it, unchanged: the price in parts, monthly costs in parts, cheaper ways to start, "Use all my money" or "Keep my reserve", all three risks.
- "Premises: Starts at home", "How you sell: Private customers": the line under the name.
- Signature box: on the paper, always in view, with "Sign here".
- "Slow connection": must never lie over the paper. It belongs under the header.
- "Sign above first": "Sign the paper first". After signing "Open Fjordlund Partners".
- First company only: the bar with savings, bank loan and grant stands on the paper above the amounts.

### IMG_3899, police certificate (11, 13)
- One row on the paper, "Free police paper for tutors". Tapping it opens the paper with the same facts (to the police, staff who work with children, free, answered at once).
- "Sign and send": the founding signature sends it. This changes how the game works, so it is open question 1.
- A paper that costs money or takes days keeps its own page.

## Choices I made (correct them if wrong)
1. The old ad stays as a quiet last row with Stop while agencies are offered.
2. Only the player's own search has colour on the map. This is the "calm until you ask" rule: founding a cafe asks for cafe places.
3. The list starts with the lowest rent and can be sorted another way.
4. Amounts are written as the game writes them, without decimals.

Invented example data: addresses, sizes, rents, money to move in, 1 900 people a day, 3.1M kr, agency names except Lie Studio, 2 400 and 5 400 kr, 30 customers, 3 100 kr, 38 000 kr for a tutor, 18 400 kr for equipment, poster headlines, Ada Nilsen, which cities count as high or low rent (the numbers behind are real). From the screenshots: 48 725, 1 981, 1 295 980, 900, 30 000 and 1 500 kr, week 1 of 2, Lie Studio, loyalty club and newsletter.

## Pictures I wished existed
1. A street-level front of each shop size, empty, with a blank sign board. I enlarged the yellow map house and laid the signs on it.
2. An empty shop inside, one per size. All premises pictures are fully fitted, so 06 shows the house instead.
3. Trade pictures cut out cleanly. The tutor picture has a ragged white floor, which is the white blotch in IMG_3907.
4. Three poster layouts for agency ads (bold, safe, classic).
5. A register stamp per city. Drawn with code here.

## Open questions (also on the sheet)
1. The free police paper: A. Sent with the founding signature (drawn). B. All papers on one page with one signature. C. A page of its own, as today.
2. How many steps: A. Four, the choice, the price and the signature are one page (drawn). B. Five, the price and the signature keep their own page, as today.
3. The sign of a firm at home: A. Asked when the firm moves into a shop (drawn). B. Asked at the start, as today.
