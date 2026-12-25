# Opening boxes: from the lid to what you keep (round two)

Sheet: store-opening-boxes.jpg. Phones: s/*.png. Source: gen.py (phones), sheet.py (sheet), prep.py, prep3.py and cut.py (pictures).

## What changed since round one
| Fault | Now |
|---|---|
| The approved won.jpg was ignored for several boxes and for one prize | Every result page uses it: "You opened 10 boxes" centred, one large prize, row of small pictures, "The ... is yours", "Prize N of M", gold button, two grey buttons, "Skip to the end". No cross and no gold pill |
| Compass and wearable looked like two games | 2b draws the Frost crown cape on the same page. The rarity is the coloured word in the line and the colour of the light |
| Picked look had no action | 3c: Old library with "Use it now", Keep it, Sell it. The panel by 3g gives the button for every kind of prize |
| "Keep all 10" | "Done" (3d) |
| Open all with more than ten | 3f: 23 boxes, the ten best, "Full list, all 23", no Open more |
| Collection claim with several boxes not drawn | Row with Claim on 3d. Tapping it opens the page of 2c |
| Headline tied to the best card | It belongs to the large picture. Panel by 3g shows eight cases |
| No listed state among several | 3g, with "Next prize" |
| Worth missing for rope and token | 3e gives it for every piece |
| "5 pieces and a look", "2 x 5 gold" | "5 pieces and 1 backdrop", "10 gold, 2 prizes of 5 gold each" |
| Try again on hopeless reasons | 5c Close only, 5d the approved Not enough gold page, "Scan again" and "Scan it" in the panel |
| Claim still there while the compass is at auction | 4d says you now have 3 of the 4 pieces. No Claim |
| Star stand-in on card backs | Painted back made from the game's own brass card painting and compass logo (a/cardback.jpg) |
| Too much on 2a | Claim is gone from it. The set comes only after Keep it, and the line says beforehand that this piece fills it |
| Open another jumped between places, shortcuts, double way out | Always the quiet bottom row. Gold and cash have one button, Done |
| Brown bar as shelf | Gone. The prize backdrop is the large picture, the four pieces are the small ones |
| Copper card a bare block, 2e full of texture | Chip, name and number on the card. 2e has one card, a list of companies and one button |
| Cash as a teal card | One leather case with money everywhere (a/cash.webp) |

## Where is it

### 1. Box opening (BoxStage.swift): 1a, 1b
- Skip: the button. Tap to skip: anywhere, said under the headline.
- No close until the result is shown: no way out at the top, bottom bar dimmed and dead.
- Box name or count: header ("Elite box", "10 Basic boxes").
- Reduced motion: no shaking, still rays, the open chest fades in with the prize, no Skip.

### 2. One prize (BoxStage, BoxPrize, BoxHaul): 2a to 2g
- Rarity: coloured word in the line under the name, and the light.
- Artifact number: same line, "13 of 100".
- Wear it now 2b. Use it now 3c. Use it on a company 2d. Company chooser 2e. After the tap: button panel.
- Keep it: 2a, 2b, 2d. Kept in your wardrobe, start a company to use it: button panel.
- Sell for price, Auction: 2a. On a card, Auction is the row "Put it up for auction" (2d). On clothes and looks "Sell it" opens the page where you sell or auction (2b).
- Auction at level N, Auctions closed, cannot be sold, not sold, open a game to sell: button panel.
- Guaranteed rare: line on 2d. Doubled: button panel.
- Collection complete with Claim: 2c, after Keep it.
- Gold amount 2f. Cash amount and "Paid into your account" 2g. Both count up in the headline.
- Open another with price, or from stock: bottom row. Get gold: takes the place of that row.
- Done: gold button on 2f, 2g, 4d; grey on 2c. On 2a, 2b, 2d the way out is Keep it.
- Gold balance: "you have 800" in the bottom row; 820 in the line on 2f.

### 3. Several boxes (BoxStage, BoxFan): 3a to 3g
- Box count: header. Best rarity: first prize ("Your best"), and "The best is epic" on 3d and 3f.
- Tap a card to pick it: the small pictures on 3b, 3c, 3g, the tiles on 3d and 3f, the lines on 3e.
- Summary of pieces, looks, gold, cash: line on 3d and 3f, headline of 3e.
- Full list with counts, rarity and market price per piece: 3e.
- Sell all duplicates (count) for amount: "Sell 2 doubles for 3 520 kr" on 3d and 3e, 4 doubles on 3f.
- Collection Claim: row on 3d, above Done. Two full sets give two rows.
- Open N more: row on 3d. Not after Open all, as today.
- Done: 3d and 3f.
- Leaving by the bottom bar at any time keeps everything.

### 4. Put it up for auction (BoxHaul, ListingCard): 4a to 4d
- The piece and its number: picture, and the line under the title.
- Start price, 1 / 6 / 24 hours, lowest price (reserve), buy now price: 4a, 4b.
- Market value, highest allowed price, what you get after the 10% fee at each price: 4a, 4b.
- Rules: 4c, behind one row. Cancel: the back arrow. Every wrong price: panel by 4d.
- Listed state and "Follow it in Auctions": 4d, and 3g among several.

### 5. The box did not open (BoxStage): 5a to 5d
- Exact reason: headline and line. All reasons, each with its button: panel by 5d.
- 12 seconds without an answer: 5a. "Nothing was taken": 5b, 5c.
- Try again and Close: 5a, 5b. Close alone: 5c. Too little gold: 5d, copied from the approved short.jpg.

## New in the drawings, not in the game today
- Prizes one at a time with "Prize N of M", "Next prize" and "Skip to the end" (from the approved won.jpg). Today everything is on one page.
- The best prize comes first there; while the cards turn it still comes last, as today.
- Tapping a company shows the card on it before you confirm. Today a tap puts it on at once.
- The set page comes after Keep it. Today Claim is under the prize at once. The Claim in the trophies already exists.
- "Follow it in Auctions" as a button; today it is only text.
- "Scan again" and "Scan it" as buttons on the failed page.
- Balances, numbers and the 23 boxes are made up. Prices, sets, chances, fee, values and auction limits follow the engine.
- Pack prices and sizes on 5d are copied from the approved page.

## Pictures wished for
1. A cash prize without foreign banknotes. The case is the game's own picture with the notes made cooler; they still look like dollars up close.
2. A card back painted for the game. This one is put together from two game pictures.
3. The opening films with a transparent background and in a tall format.
4. An open Winter Gala chest without background, to stand under the cape as in the old Reveal picture.
5. Artifact cut-outs without the grey shadow painted in.

## Open questions
1. The old Reveal picture (robe) had a centred name, a big rarity word and no bottom bar. Which one for all prizes: (a) the Store picture of 25 December, as drawn; (b) the old full-screen Reveal; (c) as drawn, but with the big rarity word at the top.
2. Order of the prizes with several boxes: (a) best first, as drawn; (b) best last, as a climax.
3. After Keep it on a single prize: (a) back to the box page, or the full set page if a set is filled, as drawn; (b) stay and offer the next box.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
