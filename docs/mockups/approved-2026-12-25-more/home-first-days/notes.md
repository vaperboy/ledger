# home-first-days: Home on the first days, and in trouble

Sheet: `(designer files) refs/home-first-days/home-first-days.jpg` (2400 px wide, six phones, three cut-outs).
Phones: `s/1-no-business-yet.png`, `s/2-first-goal.png`, `s/2b-first-steps-open.png`, `s/3-overdrawn.png`, `s/3b-bank-is-selling.png`, `s/4-reminders.png`. Cut-outs: `s/m1-last-one-closed.png`, `s/m2-folded.png`, `s/m3-iphone-asks.png`.
Made with `base.py` (top part of the approved Home's source), `gen.py`, `sheet.py`, `shot.js`, `shot_sheet.js`, `shop_night.py` (the empty shop). The first round is in `round1/`.

## The idea
- One frame on Home says what to do now: an empty shop, then the player's own company, then nothing. In trouble the way out takes the place under the card.
- Same top row, date, headline, card and bottom bar as the approved Home.
- A new player has the Midnight backdrop and the gold card (the defaults in the code). In March the same player uses the backdrop and card of the approved Home.

## Where is it

### 1. Home with no business yet (HomeCards.swift, StartCompanyCard; HomeFirstSteps.swift on day one)
| Today | In the reference |
|---|---|
| "Pick a trade, see the full start-up cost, then decide." | In the frame: "Pick a trade and see the full start-up cost." |
| Start a business | The one filled button |
| Drawing of an empty shop | The game's own painting of a shut shop at night with a blank sign (`moment.gameover.webp`), made lighter and with its two wall lamps lit |
| "Open your first business", n of 5, +30 XP, +1 gold | In the same frame. "First steps, 0 of 5" opens the list |
| Bank, Invest, Goals, More | Under the frame |
| Top row (profile, gold, bell), card | As on the approved Home. Change look and card is under More, as there |
| Group and Store closed at level 1 | Lock in the bar. A tap says which level opens them |
| No business later in the game | Cut-out 1: same frame, other words, no first steps |

### 2. First goal and first steps (HomeFirstSteps.swift)
| Today | In the reference |
|---|---|
| "Your first goal" | The frame under the card: the only filled button on the page. The words "Your first goal" are gone, "First steps, 1 of 5" says it |
| Title and why of the step | Title and one line in the frame. "Set your prices" is now "Choose what things cost", so the button does not repeat it |
| Progress bar and "n of 5 steps" | "First steps, 1 of 5", the ring on the reward row, the five-part bar in the list |
| Reward of a step not done yet | Quiet, after "You get". Only a reward you can take now is bright and has Claim |
| Action button (Start a business, Set prices, Next day, Hire a worker) | The one filled button |
| "Done: ..." with rewards and Claim | The row under the frame |
| The five rows with +XP and +gold | Phone 2b, one tap on "First steps". Tap a row for its page |
| Claim on each finished row | On the row (phone 2b) |
| Folds after the opening, "Reward ready: ..." | Cut-out 2. The folded line now has its own Claim |
| Bank, Invest, Goals, More | Under the reward row (phone 2). With the list open they are under the frame, one scroll down |
| The rest of Home | Below, by scrolling, as today |

### 3. Overdrawn, and the bank is selling (HomeDebtCard.swift)
| Today | In the reference |
|---|---|
| Title per state | The headline of Home |
| Amount | Once: in red on the card, "In the bank" |
| Reason | "You spent more than you had." |
| "3 weeks left" and the date | "3 weeks left to pay, until 29 March", with a bar of four weeks: one used, three left |
| "Selling down" | The headline, a full bar and "The 4 weeks are over" |
| Date the bank starts selling, no new loans, no big purchases | The two short lines above the button |
| Sells to cover what you owe | "It sells until you owe nothing." |
| "Unused things first, running businesses last" | The two short lines on the second phone |
| See ways out | The one filled button |
| The rest of Home | Under it. Fjordlund Partners comes next when you scroll |

### 4. Reminders ask (ReminderPromptSheet.swift)
| Today | In the reference |
|---|---|
| Decision waiting, something sells, rival passes you | Three example messages, one of each |
| At most 3 a day, none at night, choose in Settings | One small line above the button |
| Allow reminders | The filled button. The iPhone asks next (cut-out 3) |
| Not now | Plain link under it. It is the only way out, so there is no back button |
| A card from below | A full page without the bottom bar, like the pages after the day report |

## Checked in the code
Start loan 150 000 kr; +30 XP and +1 gold a step, +50 XP and no gold for the first sale; Store opens at level 2, Group at 7; four weeks before the bank sells; the ask comes after three days with an open business; the first month is four weeks.

## Made up
Nilsen Kaffe cost 96 000 kr to open and earned 2 140 kr by Thursday; net worth stays 0 kr on the first day; the March figures; the three example messages.

## Fixed in round 2
- New shop picture: whole front, sharp, night, blank sign. Used on phone 1 and cut-out 1.
- Phone 2: the instruction is said once, the company name once, and Bank, Invest, Goals and More are back.
- Phone 2b is plainly Home: same top, headline and card. The list opens inside the same frame and has Close. The step still to do is shown once.
- Phones 3 and 3b: one amount, one time, one bar that agrees with the number. No pill. The date is now Monday 8 March, exactly three weeks before 29 March. The company row uses the game's own lines.
- Phone 4: no title bar, no lit bell, no repeating sentence. The sold thing is a delivery bike.

## Still to do outside this folder
- `refs/home-every-day` still draws day one and money trouble in the older style. Those two phones must be taken off that sheet before the owner sees both. This folder may not change that sheet.

## Worth knowing
- The warning starts only below the overdraft limit (10 000 before the country's price level), not at zero.
- The bottom bar has Next day in the middle, as on the approved Home.
- The shop painting is also the picture of the game-over page. Here it is lighter, with the lamps lit.

## Pictures I wished existed
1. An empty shop at night of its own, with a blank sign, so the game-over painting is not used twice.
2. A single gold coin and a single XP star that stay clear at 18 points.
3. A real picture of the player's shop with its own sign, to replace the harbour in the frame.

## Open questions
1. After founding, what fills the frame?
   - A. The company's logo and backdrop (as drawn, same as the company row on Home).
   - B. The player's own house with its new sign.
2. The list of first steps in the first month.
   - A. One line, opens on a tap (as drawn).
   - B. Always open, as today.
3. The reminders question.
   - A. A full page (as drawn).
   - B. A small card over Home, as today.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
