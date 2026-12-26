# Build 79 pages beside the picked drawings

App: `claude/w-80-join` `22f596f00`. Pictures: `docs/qa/shots79/`. Drawings: `docs/mockups/owner-review/` on `claude/ecstatic-brahmagupta-454xy4`. Only what can be seen in the pictures is listed; no button was pressed to check behaviour. A page not listed here has not been compared yet.

## Build

- `native/App/Ledger/Features/Staff/CompanyPeopleActions.swift:108` does not compile: `MBPalette` has no member `appLook`. The pictures were taken with `palette.ground` there, in the build copy only.

## All company pages

- The tab bar lights Home. Every company drawing lights Group.
- The test phone's region was English (France), so `3,1 of 5` with a comma is probably the phone and not the game.

## Page 22, company page, Today

- Self-run: under the hours chart there is a staff number under every hour and two lines, "Line: 7 day average. Bottom row: staff on shift." and "Busiest at 12:00. 4 customers found it sold out." The drawing has the chart only.
- Gym: the card says "From Your landlord", with a capital Y in the middle of the line.
- Manager-run: the third figure is "customers served"; the drawing has "full, last 7 days".
- Manager-run: an extra decision card sits between the figures and the chart.
- Manager-run: the bars have no values under them.
- Manager-run: the row says "George runs the company"; the drawing names the place ("runs the café").
- Manager-run: the headline says "You need 1072 a week" where the self-run picture of the same café says "You need 85 a week". The two come from different saves. Worth a check.
- Not reached: sold, shut down, closed, closed for good, no longer exists.

## Page 23, company page, Manage

- There is no Customers tile. The drawing has six: Team, Menu and prices, Stock, Equipment, Marketing, Customers. Today the sixth is Licences.
- An extra "Jobs and offers" row sits under the tiles.
- Manager-run café and the gym: the Stock tile says "Who sells you goods", with no days left.

## Page 24, company page, Results

- No state pill under the company name. The picked picture (build 75) shows "No staff yet".
- Otherwise the top of the page follows the picked picture.

## Page 26, what you sell and prices

- The headline is "1 on sale." The drawing names what runs out ("Cake runs out tomorrow").
- Rows have no stock bar and no days left.
- There is no "Order …" button at the bottom.
- "Extras you can add" and "More" are on the page; the drawing has neither.
- Not reached: the new item page (drawing 2).

## Page 27, price of one item

- No other shops and their prices on the slider. Only "Cost" and "Average here".
- "Average here today £6.81" repeats what the slider shows.
- "Cheap", "Fair" and "Premium" buttons are not in the drawing.
- No "Use this price" button. The drawing has it at the bottom.
- "More" folds open in place. The drawing is its own page with picture, "All prices", "A sale" and the manager switch.
- With a manager: the picture and slider are gone, replaced by three plain rows, and there is no "Let … set the price" switch.

## Page 44, team

- The pound sign under "1 barista" is cut off and reads like a euro sign (`p44-team.jpg`).
