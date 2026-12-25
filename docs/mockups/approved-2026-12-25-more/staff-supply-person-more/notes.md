# staff-supply-person-more: one person on your team, the steps behind their page (second round)

People: Nadia Berg, barista at Nilsen Kaffe. Omar Haddad, new cook there. Håkon Halvorsen and his manager Piotr Henriksen from the approved pages of Fjordlund Partners. Sara Lund works in a restaurant and is only there to show three courses.
Bottom bar: the one from the approved People pages (glow, red number, same place and size), with Group lit as settled. The approved People pictures still light Home and need the same change.
The first round is in `old/`. Single phones are in `phones/`.

To redraw: `python3 pages.py && node shot.js && python3 -I sheet.py && node shotsheet.js`.

## Where is it

### 1. Send on a course (WorkerCourseStep)
- Course name, benefit, cost: on every course. Layout of the approved page: picture beside the words, courses under each other. "Modest boost" is "A small boost, if it works".
- One course (65 trades): the approved page, large picture, price and skill as two figures, Pay on the page at once. Two (24 trades) and three (restaurant): a headline and "Tap a course to choose it". Nothing is chosen on opening.
- No course (parking, football club): the Course side and the switch are left out, and the row on the person's page is "Extra duty". Not drawn.
- Chosen mark: frame and tick. Risk line: "What can go wrong", the approved words.
- Pay <cost>: after a tap, one button.
- Not enough cash: message above the button, the button sleeps. "This course is not available now" uses the same place.
- Results the game gives: great (headline "Nadia got better"), solid (the same), small ("Nadia got a little better"), nothing ("Nadia learned nothing new"), hired away ("A competitor hired Nadia", with Hire a barista).
- Back to Profile: the round back button.

### 2. Give an extra duty (WorkerDutyStep)
- Name and effect: one sentence per row, no figures on the right, no pictures (approved page).
- Guard 65%, Marketer 15% and 30%, Receptionist 8%: in the sentence. Accountant 10 points and Cleaner 8 points: "10 fewer times in 100", "8 fewer times in 100". The marketer figure is 30% when you give the company under 20 hours a week.
- Tick on the current one: the lit row. No duty: the first row, same shape as the others.
- A colleague has the job: blue line in that row. The game counts a job once, so "two do not help more" is true. The game knows it but does not show it today.
- Refusal: the game never checks for a free place. It says no only when the person has left or the trade does not have the job. The message now gives that reason. If a limit on places is wanted, it has to be made in the game first.

### 3. How they are doing (WorkerDoingStep)
- Expected / Delivers: "For this pay, the work should be" / "Her work is". Same two bars, one scale.
- Meets it / Falls short and the performance note: the line with the mark, "Better than you pay for", "What you pay for", "Below what you pay for". When it falls short the word on the bar is "Not there yet", so the two bars never show the same word.
- Skill: in the same line, "Her skill is 4 of 5".
- Mood, every mood reason, problem line, lost interest: "Why". All reasons are listed, the page scrolls when there are many.
- Notice line: the headline, "Nadia leaves in 3 weeks". The mood word is then always "Leaving", so the bar is left out.
- Learned: "Learning" on How the work goes. Work lines, all eight: behind that row. Too early to say: a line in its place.
- The one button: leaving = Give a raise. A problem = Talk about being late (or the problem it is). Falls short = Send on a course. Waits for or lacks pay = Give a raise. Nothing wrong = Talk.
- Keeping her: a raise of 6% or more stops the notice in the game. 6% of 36 800 kr is 2 208 kr, shown as 2 300 kr. The talk about lateness works half the time, otherwise it counts as a warning.

### 4. Full report (PersonReportPage)
- Worker: costs you, performance now, better since they started = three facts. Warnings and late this quarter = two rows.
- Manager: sales and profit before and now = two lines with an arrow. Customer rating, staff mood, staff = under "What it gives you now" on How well he leads, or on the report itself when there is no analyst.
- Leadership estimate: one tap away. One bar a skill, a word, and the low and high number. "Risk sense" is "Seeing risks", "Could reach" is "The best she can become", in its own part.
- Verdict: the headline. Four verdicts: "ready for a bigger job", "could grow into a bigger job", "does best in the job he has", "is not ready for a bigger job". The last two change the button to Send on a course (worker) or Talk (manager).
- No analyst: one line and Find a data analyst. No report: one line and Back to the team.
- Loss: "Lost 65 200 kr" in red. New manager: "no full month yet" where the game shows "-".
- Report on Piotr: the game's Manager page has this row. The approved picture left it out. It is back as the fourth row, and the page still fits.

## The critics' points
All are done. Two are done differently from what they asked:
- Home lit on the bar: Group is lit, because that is settled for every company and staff page. The rest of the bar is the approved one.
- "Tap a course to choose it" stays only when there is more than one course. The one-course page is as approved.

## Changes the game would need
- The refusal text for a duty, and a line that says who already has it.
- The course page stays open when the cash is too low. Today it goes back.
- With a new manager the analyst's advice waits until there is one full month. Today it is given at once.
- The report says "Very good" where other pages call the same number "Strong". One word list is needed.
- "No noticeable change" is in the code but can never come up. The real words for no gain are "Nothing sticks. Wasted money."

## Invented for the pictures
Everyone's figures and guesses, Piotr's later months, Sara and her restaurant's cellar backdrop and brown colours, the café's 6 200 kr. Course prices and duty effects are the game's own. The loss of 65 200 kr a month is the 15 042 kr a week from the approved manager page.

## Pictures wished for
1. One picture per course (barista championship, customer service, guest chef, wine). Drawn with equipment pictures.
2. Moods (calm, proud, worried) for the men. Piotr smiles a little in a month with a loss.
3. More faces without hats: Magnus, Ingrid and Lin exist only with one. Omar only with sunglasses.
4. A barista in an apron.
5. A sharper harbour at dusk (now 768 x 384).

## Open questions
1. Where does the Full report open? a) its own row on the person's page (drawn), b) last row of How she is doing, c) both.
2. A colleague already has the job: a) a line that says who (drawn), b) hide that job, c) say nothing, as today.
3. Should the page tell you how big a raise keeps her? a) the amount (drawn), b) only "a good raise may keep her", c) nothing, as today.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
