# Owner's review, part "home" (branch claude/w-80-home)

Nothing here has been looked at on a phone or in a picture. Checked: design guard, parse check, and the app compile (run 51925702546, commit 4f842efd2, success). The test targets were not compiled or run.

| Page | State | Differences and notes |
|---|---|---|
| 1, 2 | untouched | Already matched. |
| 3 Sign in | changed | Rankings and Friends open the full sign-in page instead of the small card. "Not now" goes back. The Marketplace still lets guests look, as before. |
| 4 Terms | changed | "and trophies" removed. |
| 5 Character | not changed | Skin colours checked by composing every face: the two women under Deep brown (Dani, Billie) are one picture, clearly lighter than the swatch. No darker woman picture exists. Needs new or recoloured character art, which is not this part's. Several other faces share one picture too. |
| 11 Reminders | changed | Three light cards over the loading city picture: your first company's logo, an item its trade uses, and a face for the first rival in your market. The face is a game avatar picked from the name; rivals have no portrait of their own. |
| 12 Next day | changed | Film: weekdays, the old date faded above, the seven-part ring with "Day N of 7". The ring is a picture, not a button, so the film moves as before. Whole day: 7-day bars, money rows, Day result, contract payments, In the bank now, the coming lines, then the reasons (D132). Rivals, news, the win line, "what is yours" and "Cash changed today" are gone; the cash breakdown now opens from "In the bank now". All companies stay listed when there are more than four. |
| 13 Results | untouched | Already matched. |
| 19 Goals | changed | Battle Pass card back under the level card, from build 76's code, saying "Tier" as drawn. |
| Home with nothing yet, Home top | changed | Tall bank card with net worth inside; the page below slides up over it. |
| First Home day 1, after day 1 | changed | Regular order once there is a company, First steps folded at the bottom, profit line from day 1. |
| Choose a business | changed | The tutorial bubble sits at the bottom. |
| Luxury, showroom | changed | Build 75's header, Vault link, category tabs, "45 pieces" and sort line. Kept from today: the cover that fills the width, two tiles a row without wide plates, the not-yet note. The filter page is gone (REMOVALS). |
| Luxury, what you own | changed | Showroom link in the header and the small empty vault. |
| AirStay | changed | "fit you" line removed; cards show the building the place is in, falling back to the old photo. The red outline round the place is not drawn: the game has no picture that marks one unit. |

Tests changed because the pick changed the design: the whole-day total is now "Day result"; the bank card test now asks for the tall card (testNetWorthSitsInsideOneTallBankCard). No app tests were run.

## Open questions for the owner
1. Should the small tutorial bubbles still appear on the regular Home?
2. Deep brown women: should a new picture be made?
3. AirStay: should pictures with the place outlined be made?
