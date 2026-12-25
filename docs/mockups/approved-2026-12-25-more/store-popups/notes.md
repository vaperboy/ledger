# store-popups: the Store's everyday popups and moments (round two)

Pictures only. Nothing in the game repository was changed.
Sheet: `(designer files) refs/store-popups/store-popups.jpg`. Phones: `s/*.png` (21). Generator: `prep.py`, `prep2.py`, `gen.py`, `sheet.py`; `bash v.sh` renders the phones.

## What changed since round one
| Fault | Now |
|---|---|
| 3: examples that never ask | Redrawn with three that do ask in the code: 3 Elite boxes (540), a building look (always asks), a swap of 530. The panel lists what asks and what does not |
| 3: the Crown was asked about | At 260 gold it is bought with one tap. Phone 4 now opens straight from its row |
| 3c: teal pop-up, cut card, number on the art | Navy and yellow like the page; whole bank card, no number on it, the gold pile from the tapped row beside it |
| 5: Season box missing | Own page 5d with all 12 chances (shown as 6 prizes by 4 rarities), own worth page 5g, a line in More |
| 5: two chances pages | More is the list of all ten boxes; a line opens that box. The More on this sheet replaces `approved-2026-12-25/store/more.jpg` |
| 5: row of boxes ran off the edge | Three whole pictures, one per size. The other boxes are under All ten boxes. Four whole prizes, then See all 18 |
| 5: no gold pill | The pill with plus is on every page of part 5 |
| 5c: card pack worth | Phone 5f, with 5%, 28% and 56% |
| 5c: guarantee against "Always rare" | Drawn on the Premium box. It says which boxes share the count. On the Elite page one line explains it |
| 5c: ten tiny chests | Ten bars: six filled, the tenth marked as the one with something rare |
| 5: cash as a crystal | The bag of cash that the sheet Opening boxes also uses |
| 5d: "the odds above" | The chances of the box you came from stay at the top of the rules. No rule text was changed |
| 1b: numbers did not follow | 1 000 becomes 1 001, 7 left becomes 6, 38 becomes 39, wait of 5 minutes. The Supporter is another player, 1c |
| 1: own wording | Back to the approved bar: Watch a short ad, 1 gold each, 7 left today, Watch |
| 1: limit on mission gold | On the Goals row: at most 12 gold a day and 40 a week |
| 2: one pack, two amounts | Same player on both, no pack bought yet. Each row also names the size of the pack: Crate, 1 500 doubled |
| 6b: no chances, unclear prize link | Each chest carries its own chances. See every prize comes when one chest is lit |
| 6: Free gold button | Checked: the approved front of 25 Dec has none. The plus opens Gold, where the ad is the first bar, one tap |

## 1. Free gold: where is it
| Today | Now |
|---|---|
| Watch an ad, gold amount, up to 10 a day | Yellow bar: "1 gold each, 7 left today" |
| 5 minutes apart, 3 for a Supporter | The line above the bar |
| Button: Watch ad +N, countdown, wait to midnight, +N paid, Ad did not finish, Still checking, Not paid, Not now, loading | The same button; panel "The ad button". "+N" now stands in the bar, not on the button |
| Season Pass rewards, Level up, Friends' weekly race | A row each |
| Daily reward, Missions with their limit | Row Goals, with the limit |
| Ads watched N of 50 | "38 of 50 ads" with a bar |
| Supporter rules, badge, No edge in the game | The box at the bottom; 1c for a Supporter |

## 2. Not enough gold: where is it
| Today | Now |
|---|---|
| Gold missing | Headline "You need 140 more gold" |
| Ring, have N of M | Bar, "You have 120 of 260" |
| Up to three packs, total with first-time double | Three rows, same rule as the code: two cheapest that cover it, then the best value pack |
| covers it, Best value, price | On each row; the price is the button |
| See all packs, Not now | Two buttons at the bottom |
| Gold from the Season Pass counts too | Row "Get free gold, the Season Pass counts too" |

## 3. Buy this? where is it
| Today | Now |
|---|---|
| When it asks (GoldConfirmRule) | Unchanged: over 500 gold, or where the code does not count the price as shown. Today that is only the building look |
| Picture and name | Top of the pop-up and its question |
| Effect line | One or two sentences. For things that do not ask it stands on the row, or on the page of the item |
| Gold price | On the button |
| Buy, Cancel | "Buy for N gold", "Not now" |
| New | Gold you have, gold left after |

## 4. It is yours: where is it
| Today | Now |
|---|---|
| Up to four pictures, stars | Big picture or four pictures, stars, rays |
| It is yours, title, box contents | Headline and the line under it |
| Use now | "Use it now", or "Use one now" for a set |
| Done, tap outside | Done, the cross, or a tap on the picture |
| New | Starter pack: "Open 4 boxes" (today only Done) |

## 5. Odds and rules: where is it
| Today | Now |
|---|---|
| Odds of this box | 5b, 5c, 5d: the total per rarity on top, every prize below |
| Odds of the other boxes | The other sizes at the top; all ten under All ten boxes, which is More |
| Only in this box | Four prizes, See all 18; a tap tries one on |
| Worth of a paid box, of a card pack, of the free box | 5e, 5f, 5g: all three texts of the game |
| Guarantee line | Card with ten bars on 5e and 5f. When it is the next one: "Your next paid box is guaranteed to hold a rare or better item." The free box has none |
| All rules | 5h: all eleven texts unchanged, with a short new title each |
| Restore, plans, feedback, Terms, Privacy | More, as approved |

Two lines with the same prize and rarity are added together (Elite box: "Rare cosmetic 7%" and "20%" become 27%). The code still has them apart; the sum is the true chance.
The chances page of a card pack is not drawn: same page as 5b, three packs at the top, two lines (profile card, company card).

### The ten tables

Basic box

| Prize | Common 70% | Rare 23% | Epic 5.5% | Legendary 1.5% |
|---|---|---|---|---|
| 5 gold | 14% | - | - | - |
| A piece | 28% | 9% | 2% | 0.2% |
| A look | 28% | 8% | 3.5% | 1.3% |
| 1000 kr | - | 2% | - | - |
| 8 gold | - | 4% | - | - |

Premium box

| Prize | Common 45% | Rare 38% | Epic 13% | Legendary 4% |
|---|---|---|---|---|
| 6 gold | 5% | - | - | - |
| A piece | 25% | 19% | 7% | 1% |
| A look | 15% | 13% | 6% | 3% |
| 2000 kr | - | 2% | - | - |
| 12 gold | - | 4% | - | - |

Elite box

| Prize | Common 0% | Rare 50% | Epic 35% | Legendary 15% |
|---|---|---|---|---|
| 10 gold | - | 3% | - | - |
| A look | - | 27% | 23% | 12% |
| 5000 kr | - | 2% | - | - |
| 20 gold | - | 4% | - | - |
| A piece | - | 14% | 12% | 3% |

Card pack

| Prize | Common 73% | Rare 22% | Epic 4% | Legendary 1% |
|---|---|---|---|---|
| Profile card | 36.5% | 11% | 2% | 0.5% |
| Company card | 36.5% | 11% | 2% | 0.5% |

Premium card pack

| Prize | Common 36% | Rare 36% | Epic 20% | Legendary 8% |
|---|---|---|---|---|
| Profile card | 18% | 18% | 10% | 4% |
| Company card | 18% | 18% | 10% | 4% |

Elite card pack

| Prize | Common 0% | Rare 44% | Epic 32% | Legendary 24% |
|---|---|---|---|---|
| Profile card | - | 22% | 16% | 12% |
| Company card | - | 22% | 16% | 12% |

Basic event box

| Prize | Common 70% | Rare 23% | Epic 7% | Legendary 0% |
|---|---|---|---|---|
| 5 gold | 14% | - | - | - |
| A look | 56% | 17% | 7% | - |
| 1000 kr | - | 2% | - | - |
| 8 gold | - | 4% | - | - |

Premium event box

| Prize | Common 45% | Rare 38% | Epic 13% | Legendary 4% |
|---|---|---|---|---|
| 6 gold | 5% | - | - | - |
| A look | 40% | 32% | 13% | 4% |
| 2000 kr | - | 2% | - | - |
| 12 gold | - | 4% | - | - |

Elite event box

| Prize | Common 0% | Rare 50% | Epic 35% | Legendary 15% |
|---|---|---|---|---|
| 10 gold | - | 3% | - | - |
| A look | - | 41% | 35% | 15% |
| 5000 kr | - | 2% | - | - |
| 20 gold | - | 4% | - | - |

Season box (free)

| Prize | Common 80% | Rare 17% | Epic 2.5% | Legendary 0.5% |
|---|---|---|---|---|
| 1 gold | 30% | - | - | - |
| 1000 kr | 0.5% | - | - | - |
| A piece | 34.5% | 8% | 1.5% | 0.3% |
| A look | 15% | 3.7% | 1% | 0.2% |
| 2 gold | - | 5% | - | - |
| 5000 kr | - | 0.3% | - | - |

Game money is shown at Norwegian prices, as in the other Store pictures.

## 6. Store on a day with no event: where is it
| Today | Now |
|---|---|
| No event today, everyday boxes are always here | Headline and the line under it |
| One chest, three sizes with prices | The three chests side by side; tap one to choose it |
| Odds line | Coloured bar above the button; under each chest when none is chosen (6b) |
| Open for N, Open you have N, See inside first | The same yellow button |
| Boxes ready to open | 6b: "3 boxes are waiting for you", "Open 3 boxes"; each chest says how many are yours |
| See every prize | Beside the line under the headline, for the chest that is lit |
| Free gold | The plus, then the first bar of Gold |
| Everything further down the Store | The four doors and More, in the same place as on an event day |

## Differs from an approved picture, on purpose
- More: the Season box added, lines can be tapped, "Winter Gala" shortened to "Gala" in the list.
- Free gold: Goals added, so 5 ways instead of 4; "No edge in the game" added.
- Not enough gold: the third pack is the Crate (best value in the code), not the Hoard.
- The Gold page keeps "Free: watch a short ad"; the word Free is needed only there.

## Invented, please correct
- Example player: 1 000 gold, 38 of 50 ads, 3 boxes waiting; the Crown story uses 120 gold, then a Chest (360), then 100 left. The Supporter has 640 gold.
- 12 a day and 40 a week come from the server setting (`missionGoldPerDay`, `missionGoldPerWeek`). The app does not know these numbers yet and would need them.
- After a pack is paid, the player lands back on what he wanted. Today the popup only closes.
- Gold you have and gold left in the question, and "Open 4 boxes" on the starter pack.
- The page Building style is only the background here; company-look did not draw it. The copper roof is our yellow house with its roof coloured.
- 5%, 28% and 56% were counted from the card list of today; they change when cards are added.

## Pictures I wished existed
1. Clothes as pictures without a person, to show a bought jacket in "It is yours".
2. The starter pack's four chests in one picture, and clean cut-outs of the Basic chest and the Season crate (both ragged in the game; cut again here).
3. Game money that does not look like dollars: the bag of cash shows green notes.
4. A real picture of the house with the Copper crown roof.
5. Three different ice chests for the three Gala sizes. Today all three look the same.

## Open questions
1. A look costs up to 500 gold with one tap and no question, as in the game today. Is that right?
   - A: keep it (drawn). B: ask from 100 gold and up. C: ask every time.
2. The third pack when you lack a little gold is always the dearest one ($99.99).
   - A: keep it, marked Best value (as today, drawn). B: show the next size up instead. C: show only the two that cover it.
3. Which chest is lit when you open the Store on a day without an event?
   - A: Elite, as today (drawn). B: the cheapest. C: none, and the button says Choose a box.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
