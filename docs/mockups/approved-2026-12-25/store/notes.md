# Store area, simplified: notes, round two (25 Dec 2026)

Mockups only. Nothing is built and nothing in the game repository was changed.

## Files
- Sheet: `store/store.jpg` (2400 px wide)
- 24 phones (PNG, 816 x 1724) in `store/s/`:
  - Store: `store`, `more`, `looks`, `cards`, `offers`, `boxes`, `gala`, `won`, `gold`, `free`, `swap`, `short`, `plans`, `plus`
  - One look: `backdrop` (yours), `backdrop-buy` (for sale), `backdrop-prize` (only won), `card` (yours)
  - Company look: `logo`, `banner`, `logos`, `name`, `name-ask`, `name-locked`
- Generator in the same folder: `store.py`, `shot.js`, `sheet.py`, `sheet.js`. Round one is kept as `store_round1.py`, `sheet_round1.py`, `notes_round1.md`, `tmp2/store_round1.jpg`.

## What changed since round one
| Fault | Now |
|---|---|
| Four of five doors not drawn | All doors drawn, plus the pages behind them. What is still not drawn is written at the foot of the sheet and below |
| A stranger on the Looks door | The door shows a backdrop. The player himself stands on the front |
| "One tap away" was not true | A table on the sheet gives the number of taps for every shelf |
| Free gold and the event hard to find | The gold pill has a plus and opens Gold, where free gold is first. "Winter Gala, 4 real days left" is a button on the front |
| Looks opened with an advert | It opens with "You wear Midnight". The sale is a small line on the door and the Offers tab, nowhere else |
| Clothes and Offers tabs unknown | Offers is drawn. The Clothes tab is gone: clothes and hair are bought in My look today, and a line leads there |
| Backdrop page too full, wrong state | Painting, one sentence, one button, two quiet lines. Drawn as yours, for sale and only won. Skyline windows and Brick loft are "Yours", as in the owner's screenshot |
| Try-on content without a home | Panel "One button, and everything it can say" and the list "See it on" |
| Colour row, flat tints, "First look", trade pictures, two rings | All gone (D114). Colours come from the banner. One ring, one row of choices |
| Logos of mixed quality | Only painted logos are shown |
| Rename paid in one tap, no locked state | Type the name, a page asks once more and shows the company's money, then the locked state with "Change it sooner" |
| "Magnate gold" read as gold | The free gold card is called "First card" |
| Developer text and a list inside a phone frame on the sheet | Gone. The list of shelves stands on the sheet, not in a phone |
| Player gone from the prize picture | Back in front of the prize with light rays (D047), in his own suit |

---

## 1. Store: where did it go
Number = taps from the Store front until you see it.

| Today on the Store page | After | Taps |
|---|---|---|
| Title "Store" | Stays | 0 |
| Gold balance | Stays, now with a plus; opens Gold | 0 |
| "Free gold" button | Gold, the first bar ("Free: watch a short ad") | 1 |
| Its pop-up (ads, pass, levels, friends' race, Supporter count) | Page "Free gold", from "More free gold" on Gold | 2 |
| Feedback bubble | More > Tell us what you think | 1 |
| Winter Gala hall, light rays, chest, your character | Stays as the picture of the front. He wears his own suit, not the robe (see pictures wished) | 0 |
| "Winter Gala", "4 days left" | Button on the front: "Winter Gala, 4 real days left" | 0 |
| "18 prizes you can only win here" | Winter Gala page, its headline | 1 |
| Four prize bubbles, tap to try on | Winter Gala page, row "Prizes"; a tap opens the prize's own page | 1 |
| "See every prize" | Winter Gala page > "All 18" | 2 |
| Sizes Basic 40, Premium 110, Elite 260 | Winter Gala page | 1 |
| Chances "Rare 50%, Epic 35%, Legendary 15%" | Winter Gala page, right above the price | 1 |
| "Open for 260" | Winter Gala page. "Open, you have N" and "See inside first" use the same button | 1 |
| "Odds and rules" | More (chances of all nine boxes), and "Chances and rules" on each box page | 1 |
| "Next: New Year Countdown" | Boxes, bottom line "Next event" | 1 |
| "N boxes ready to open", Open all | Main button of the front, and the first bar of Boxes | 0 |
| One small chest per kind you hold | Boxes, first bar: tap one to look | 1 |
| "Cards worth showing" | Looks > Bank cards, all nine | 2 |
| "Your Home could be here" (his screenshot) | Looks > Backdrops: each is its own painting on a foot in its own colours, which replaces the three dots; "Yours", price or how to win it; rarity | 1 |
| "Today only", countdown, old price | Looks > Offers, first row. The door says "3 on sale" | 2 |
| "Season picks" | Looks > Offers, "Only this season" | 2 |
| "Bundles": sets of looks | Looks > Offers, "Sets" | 2 |
| "Bundles": starter pack, box bundles (also sold out, back in N days) | Boxes > Bundles | 2 |
| Gold packs, first pack doubled | Gold | 1 |
| "Could not load, try again" | Gold: the sentence says it, the button becomes "Try again" | 1 |
| Season Pass: progress, rewards ready, price | Plans and pass. The door says "1 reward ready" | 1 |
| "See every reward", next rewards | Plans and pass > All 50 rewards | 2 |
| "Pass and 10 steps at once", its terms | The Season Pass page | 2 |
| Founder's Edition, Plus, Pro | Plans and pass; each has its own page | 1 |
| Yearly or monthly, renewal text, Terms, Privacy | On the plan's page (Plus is drawn) | 2 |
| Manage or cancel | More > Renew or cancel a plan | 1 |
| "Boxes": every box, price | Boxes | 1 |
| "Card packs" | Boxes > Card packs | 2 |
| "Money": game money for gold, the free one for an ad, "does not count in the race" | Gold > Swap for game money | 2 |
| Restore, Terms, Privacy | More | 1 |
| Pop-up "Not enough gold" | A page: what is missing, three packs, free gold, Not now | from any Buy |
| Opening a box: use, keep, sell, skip | "After you open boxes": Use it now, Keep it, Sell it, Skip to the end | 1 |

The sentence on the front is the first thing that is true (see question 1).

## 2. A backdrop (his screenshot of Skyline windows): where did it go
| Today | After |
|---|---|
| Back | Back |
| Square preview with hills, moon and grey bars | The real painting; the page and the bottom bar take its colours |
| Tab "Try on" | The page itself |
| Tabs "Home", "Profile" | "See it on: Home and Profile" |
| Name, "Epic" | Header: "Skyline windows", "Backdrop, epic" |
| "Behind every screen of the game" | "It goes behind all pages except phone apps." |
| "Equip" | "Use it" |
| Four small pictures | "More backdrops, all 20" |
| Buy, and the question before paying | "Buy for 35 gold", then "Yes, buy for 35 gold" with Cancel under it, on the same page |

## 3. A bank card (his screenshot of Burgundy): where did it go
| Today | After |
|---|---|
| Back; the real card with "In the bank", 1 209 565 kr, 9774 | The same, lying on the player's own backdrop |
| Tabs "Try on", "Home" | The page itself; "See it on: Home" |
| Name, "Common", "Your net-worth card on Home" | Header "Bank card, common"; "It shows your money at the top of Home. Now you use the Glass card." |
| "Equip" | "Use this card" |
| Three small cards | "More bank cards, all 9" |

## 3b. Every other kind of look, same page
| Today | After |
|---|---|
| Rankings preview (profile card backdrops, emblems, clothes, hair) | "See it on": Profile, Rankings; for profile card backdrops also Home |
| Company preview (company backdrops) | "See it on: a company page" |
| "..., from Winter Gala boxes" | The sentence: "Won in Winter Gala boxes", button "See the box" |
| The line on what the look does | The small line under the sentence |
| "Buying" | The button goes grey and says "Buying" |
| "The purchase did not go through. Try again" | The sentence says "It did not work. No gold was taken.", button "Try again" |
| "Equipped", Done | "You use it now"; a tap goes back |
| Not enough gold | "Get 140 more gold" opens the page "Not enough gold" |
| Opens at a level | "Opens at level 28", grey |

## 4. Company look (his two screenshots, and the whole page): where did it go
| Today | After |
|---|---|
| Wardrobe > Businesses, chips for each company | Opens from the company; other companies under More |
| Company card: logo, banner, name, trade, city, rating | Stays, larger, changes at once |
| Two small previews "Company page", "Block in Group" | More > Where it shows |
| Tab Colour, ten colours | Removed by the owner's decision D114. Colours come from the banner. Every colour was free, so nothing paid for is lost |
| Tab Logo: symbols of other trades | Removed by D114. A new company starts with a free drawn logo |
| Tab Logo: the drawn logos, padlocks, "See how" | "Your logos", "All 18", and "9 more to win" with how to get each |
| Tab Banner, "None" | "Your banners", "All 14"; "No banner" is the first one there |
| "Use it", "In use", "Yours", how to get it | The bar "You are trying the Stag. It is yours. Not saved yet." with "Use it" |
| Tab Name: price, a third of customers, 26 weeks, Rename | Three figures, then a page that asks once more, with the company's money before and after |
| "The name can change again in N weeks" | "You can change it again in 26 game weeks." and "Change it sooner, 15 gold" |
| Share | More > Share |
| Card "This is how other players see you", Got it | More > Where it shows; the part about money stands on the Name tab |
| "This logo is on another company. Move it here?" | Unchanged, asked after "Use it"; All logos names the company that wears it |

## Not drawn (also written on the sheet)
Season Pass, Magnate Pro and Founder's Edition pages (same as Magnate Plus); tabs Card packs and Bundles (same as Boxes); all 18 prizes; all 14 banners; the text of the rules; More in Company look.

## Where the BEFORE pictures come from
- The owner's screenshots: "Your Home could be here", Skyline windows, Burgundy, the Colour row and the Logo row.
- Two are not his: the top of the Store and the whole Name page. They are captures of the game made on 24 Dec, used because his pictures of those are parts only. That is why another character and another company are in them.

## Invented here (please correct)
- Example state: Amara, level 22, 1 000 gold, Midnight, Glass card, 6 of 20 backdrops, 6 of 9 bank cards, three boxes waiting, step 21 of 50, 67 and 4 real days left, 38 of 50 ads, 7 ads left today, the three deals of the day and their prices.
- Fjordlund Partners: Oslo, 4.6, Owl, Bookshelf, 84 300 kr, name price 7 500 kr, new name "Fjordlund Skole".
- Names: Looks, Offers, First card (the free gold card), Knot (Plain mark), Gold key and Seal (Founder's logos), "Your logos", "To win".
- Page colours for the banner Greenhouse and Bookshelf: company banners have no colour set yet.
- Real money is written with $ so it is never mixed up with game kr. The App Store shows the player's own currency.

## How it moves
- A door's picture grows into the picture of the page it opens; Back plays it in reverse.
- Looks > a backdrop: the painting fills the page and its coloured foot becomes the page and the bottom bar.
- Looks > a bank card: the card lifts out of the row and lands on your backdrop.
- Company look: the card stays, only the part under the tabs changes; the bar slides in when you try something and leaves when you save.

## Pictures I wished existed
1. The player in the new character look wearing the winter robe, and the other event clothes. Until then the front shows him in his suit.
2. The event halls as tall pictures. The ballroom is 768 x 384 and is stretched on three pages.
3. The company banners at double size, and a colour set for each.
4. The flat logos (Ring, Peak, Spark, Bridge, Tower, Crown) repainted as richly as Owl and Stag. They are left out of the pictures.
5. Clothes as product pictures. Offers uses crops of portraits.
6. Money packs without real banknotes, and a picture of its own for the 1 500 gold pack.

## Open questions
1. What leads the Store front when no box waits?
   - A (recommended): the first that is true: a reward waits, an event runs, there are deals, else "Nothing new today".
   - B: always the running event.
2. Where are clothes and hair sold?
   - A (drawn): only in My look, with a line from Looks.
   - B: also as a fourth tab in Looks.
3. The six flat logos:
   - A (recommended): repaint them in the rich style.
   - B: hide them until they are repainted; companies that wear one keep it.
   - C: keep them as they are.
