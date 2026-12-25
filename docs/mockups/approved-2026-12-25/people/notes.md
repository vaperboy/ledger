# People: simpler screens, second round

Sheet: `people/people.jpg` (1942 px wide, eight before and after rows, then two pages that are one tap away).

Phones (PNG, same folder): `phone-1-person.png`, `phone-2-how-he-is-doing.png`, `phone-3-extra-duty.png`, `phone-4-course.png`, `phone-5-contract-and-warnings.png`, `phone-6-manager-first-open.png`, `phone-7-pay-choice.png`, `phone-8-manager-behind-target.png`, `phone-9-candidates.png`, `phone-10-talk-to-manager.png`.

To redraw: `python3 -I pages.py && node shot.js && python3 -I verify.py && python3 -I sheet.py` in this folder. The first round is in `old/`.

## The look

- Company: Fjordlund Partners, tutoring, Oslo, as in the owner's pictures. It wears the Library backdrop, the same as on the Company sheet. The first round used the Plum curtain, which exists only as a small wide picture and turned blurry.
- The room stays the same on every page. It is empty before a manager is hired, and the candidate and later the manager stand in it.
- The bottom bar is drawn like the one in build 75: same purple, same glow behind Home, same red number on Phone (4, 6 and 7, as in each before picture).
- Faces are the new characters. Håkon is the young man, Piotr the grey-haired man. Nobody wears a hat.
- "He" and "his" come from the face. The game stores whether a face is a man or a woman.
- Money is written out: 46 900 kr, not 46,9k kr. The amount and "kr" never split over two lines.
- The bubble at the top right is the feedback button every page has in build 75.

## 1. A person on the team (IMG_3918)

Where did it go:
- Back, name and company in the header, feedback button: same places.
- Circle with "HH": his portrait.
- Big name "Håkon": inside the headline "Håkon wants more pay".
- "Tutor, 0 weeks here. New this month": "Tutor, new this week."
- "46,9k kr a month, average 44k kr": "46 900 kr a month, average 44 000 kr".
- "5 of 5 skill": "5 of 5 skill, outstanding".
- "38 h a week": same, with "full time".
- Mood, "Paid less than the job usually pays": the headline and "Top tutors earn more". The mood bar itself is on "How he is doing", and the row for that page says "Unhappy".
- Talk, Give a raise: same buttons.
- Send on a course, Give an extra duty: one row, "Course or extra duty". It opens a page with a switch between the two.
- Contract and warnings: same row, "No warnings".
- How they are doing: row "How he is doing".
- Bottom bar with the red 4: same.

When nothing is wrong the headline is calm ("Håkon is doing fine") and "Talk" and "Give a raise" stay where they are.

## 2. How they are doing (IMG_3922)

Where did it go:
- "Profile": it did the same as the back button. One way back is left.
- Expected, Good: "His pay asks for: Good".
- Delivers, Excellent: "His skill gives: Excellent".
- Skill 5 of 5, outstanding: "his skill is 5 of 5" in the reason, and "outstanding" on his own page.
- "Meets it" and "Doing better than the pay leads you to expect": "More skill than you pay for."
- Why they feel this way: "Why". Every reason the game has is listed the same way, minus in yellow, plus in green.
- "Paid less than the job usually pays": "Paid less than top tutors usually get", with the average beside it.
- How the work goes, too early to say: same, with when to look again. The game judges the work after 4 worked weeks.
- Added: the mood bar (moved here from his own page) and "Give a raise".

## 3. Extra duty (IMG_3920)

Where did it go:
- "Profile": the back button.
- No extra duty with its tick: first row, same tick.
- Marketer, 15% more people, 30% while you work somewhere else: same, "+15%" on the right.
- Receptionist, 8% more awareness: "+8%", "More people get to know you".
- Accountant, 10 points lower chance: "-10 points", "lower the chance that inspections find faults".
- Cleaner, 8 points lower chance: "-8 points". The line adds that it counts on top of an accountant, which is the game's rule and the reason to have both.
- Market advisor, profit and market share for a new product or service: same words.
- A tap gives the duty and moves the tick. Nothing is marked as best.
- Guard, which the game offers in some trades, gets a row like the others.

## 4. A course (IMG_3919)

Where did it go:
- "Profile": the back button.
- Pedagogy certificate: "Teaching certificate", plainer words for the same course.
- "A solid boost to what they can do, if it takes": same, "if it works".
- 12 000 kr: under the picture and on the button.
- The question that comes after the tap today (it may change nothing, a competitor may poach them): on the page, before you pay.
- "Little left to learn" is new. His skill is already 5 of 5, so the player should know that before paying.
- A trade with two courses shows both, one under the other.

## 5. Contract and warnings (IMG_3921)

Where did it go:
- "Profile": the back button.
- "Paid by the hour": under "Details". Beside a monthly amount it confused.
- "38 h a week", "Full time, 100 %", Type, Working 37.5 hours: "Hours: Full time, 37.5 a week". "100 %" is under "Details".
- "7 % above the city": under the pay, "7% above the city average".
- Started: same row.
- Notice, 4 weeks from them, 2 weeks from you without cause: two rows, "without cause" stays.
- "Hired: full time, 100 % of a full week, 26 Oct 2026": the history, under "Details".
- Last raise, Hours worked: under "Details".
- Written warnings 0, and the button: one row, "Written warning. None yet."
- The rows cut off under the bar (notice pay, whether it is easy to defend, what he could win, letting him go): "Let Håkon go", with 25 239 kr and the range 93 800 to 187 600 kr. "Easy to defend" stands on the warning row.

The figures follow the game's rules: two weeks of pay with the employer's costs, and two to four months of pay if he wins. A warning costs no money, and the sheet does not claim it does.

"Change the contract" is the main button. It opens the same talk as "Give a raise", for any term.

## 6. Manager, before you hire one (IMG_3902)

Where did it go:
- Dashed circle: the empty room.
- "Hire a general manager, Fjordlund Partners": the header and the headline "You run it yourself today".
- "Runs Fjordlund Partners day to day: hires, prices and stock. You set direction and budget. Check in on them or they slip.": the same words, larger.
- Search, 15k kr: the main button, 15 000 kr.
- Candidates, the empty tray, "Run a search to see candidates": one row, "None until you search".

## 7. The pay choice (IMG_3903)

Where did it go:
- Below the rate 35k: "Below usual, 35 000 kr".
- The going rate 39k: "The usual, 39 000 kr".
- Above the rate 43k: "Above usual, 43 000 kr".
- Walk away: under the three.
- The picture shows only the lower part of the screen. The talk above it is his bubble.

The page is drawn untouched, all three alike. A tap makes the offer, as today. The line under the headline is the game's rule: an offer at or above what he asks is accepted. Below that he may accept, bargain, refuse or leave.

## 8. Your manager, when sales are behind (IMG_3904)

Where did it go:
- Photo with the black strip: his portrait.
- Name, "General manager at Fjordlund Partners": the header.
- "Skill strong": second fact.
- "Behind target. Nothing to ask you.": "Sales are behind target" and "No question for you to answer today." When he has a question, that line and the button name it.
- "Turnover is below where it should be. I need support or time.": the headline says the first half, his bubble the second.
- "-15 042 kr profit a week": "15 042 kr lost this week".
- Content, likes the job: same.
- What Piotr did, Nothing yet: same row.
- How free Piotr is, Within budget: row "What he may decide". It keeps authority, weekly budget and targets.
- Pay and bonus, 39k kr a month: same row, 39 000 kr.
- Dismiss Piotr: last row, in red. It still asks before it happens.
- Added: "Talk to Piotr". See question 3.

## 9. Candidates, after "Search"

- The search finds four people. One large, the next one looks in from the side, a swipe or "1 of 4" shows the next.
- Questions, trial week and references: under "Check him", as today.
- "Strong on paper, not checked" and "Good fit for tutoring" are the game's own judgements in plain words. "Ran a competitor for years" is one of the game's CV lines.
- "Aged 52" is an example.

## 10. Talk to Piotr

- The five directions of the game: Steady, Grow, Lean, Quality, Cash. The tick is today's.
- What the game does with them, checked in its code: Steady keeps market prices, ads up to 5% of sales. Grow goes one price step down, ads up to 12%. Lean keeps market prices, ads up to 4%, and he suggests savings before hiring. Quality goes one step up, ads up to 6%, and he suggests equipment. Cash goes one step up, ads up to 3%. The exact figures show after a tap, before it is set.
- "Sales may slip" is the game's own warning for Cash.

## Faults in the game's rules found on the way

These are not drawing choices. They need a fix in the game.
- A manager's usual pay is 40 000 kr plus 2 200 kr for each person on the team, before city and inflation. In a small firm that is less than one good tutor. See question 1.
- "Paid less than the job usually pays" stands beside "7 % above the city". The mood compares with what a worker of that skill gets, the contract with the average. The new words say which is which.
- Letting someone go warns about unfair dismissal from the first day. By the game's own country rules he can only claim it after 26 weeks. The new line says so.

## How the pages hand over to each other

- His own page to "How he is doing": the portrait shrinks into the round face beside the headline.
- Extra duty and Course: the switch slides, the room behind stays still.
- Search: the empty room stays, the first candidate walks into the light, the next one waits at the side.
- Candidates to the pay page: the portrait stays, the bubble pops, the three pays rise where the button was.
- After a yes: the same portrait stays and the page under it becomes the manager page.
- "Talk to Piotr": the portrait shrinks into the round face, the bubble follows it.
- Back plays each move in reverse.

## Pictures I wished existed

- A worried face and a proud face for the men. Only the woman has moods, so Piotr smiles a little in a week with a loss.
- More new faces without a hat, and older ones. A search finds four people, a team has more.
- A picture for each course. The class on a tablet stands in for the teaching certificate.
- Six small pictures for the extra duties, made as one set: marketer, receptionist, accountant, cleaner, market advisor, guard. The list is drawn without pictures until they exist.
- The Library room seen from the front, with the desk and the empty chair in the middle.

## Open questions

1. A manager in a small firm is paid less than a good worker (39 000 kr against 46 900 kr). What should be usual?
   - A. Always more than the best paid person on the team.
   - B. As today, by the size of the team only.
   - C. A fixed pay for each kind of company, plus the size of the team.
2. When someone wants more pay, how much does the page say?
   - A. Words only, "Top tutors earn more" (drawn).
   - B. The amount as well, "Top tutors get about 57 000 kr".
3. Where do you tell the manager what to go for?
   - A. "Talk to Piotr", the main button on his page (drawn).
   - B. Its own row on his page, "What Piotr goes for".
   - C. As today, inside "What he may decide".
