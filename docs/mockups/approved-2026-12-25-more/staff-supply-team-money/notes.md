# staff-supply-team-money: Team when empty, pay, the plan, the rules (second round)

Example: Nilsen Kaffe, Oslo. Manager Magnus. Nadia, Ingrid and Omar wait in picture 1 and are the team from 1b on. Fjordlund Partners is the office example. First round: folder `old/`.
Redraw: `python3 -I faces2.py && python3 -I pages.py && node shot.js && python3 -I sheet.py && node shotsheet.js`, then save `tmp/sheet.png` as the JPEG.

## What changed since round one
- Least pay is the game's own 37 000 kr. Every pay and city average on the sheet is above it, so "You follow the pay rules" is true. The game also lifts any lower pay to the least pay every week (StaffRoutine.swift), so the headline is always true.
- No "More" row on the empty page. Manager is a row with Hire, Perks and Pay and hours are the same two buttons as on Team with people.
- Plain blue page and header as on the approved Team page: no blurred photo, no chat button, no hard photo edge.
- Faces: the game's new characters without hats, scarf and sunglasses, café staff in shirt and apron. Made by joining parts of the existing character pictures, good for small round faces only.
- The hiring fee has its amount: 0.4 of a month at the city average (barista 15 400 kr, cook 16 800 kr).
- "No free desk" moved to Team with people. It cannot happen on the empty page: the smallest office has 2 desks and a home 3 places, and only you could sit in one.
- New states: you run it yourself, Magnus has a question, more than 12 people, nobody to pay, nobody missing, two jobs missing, United States, Japan, no least pay.

## Where is it

### 1. No staff yet (TeamEmpty)
- Lost customers count: the headline. When nobody was lost: "No staff yet. Hire people to cover the work."
- Each needed role, count, city average a month: "Who you need", one dashed circle for each open place. A tap opens Hire for that role.
- Hire: the one bright button. Each waiting person, role and ask: up to three rows.
- Manager: its own row with Hire. When you work there: "You do this job now", "Find one".
- Perks, Pay and hours: two buttons at the bottom.
- Block reason: cannot occur here (see above). If it ever did, the wording and button of "The office is full" apply.

### 1b. Team with people
- Hire: the plus at the top, and Hire on the empty place.
- Block reason: headline, "Move to a bigger office", sleeping plus. A job that needs no desk can still be hired from its row.
- Manager row: first in the list. Runs it day to day; "Has 1 question for you" in yellow; "Is leaving. Find a new one." in yellow; no manager: "You do this job now" (you work there) or "No one runs it day to day" in yellow.
- Search and job groups: above 12 people, as today. A group opens in place. Nobody found: "No one matches" with the typed words, as today.
- Perks, Pay and hours, Cut the wage bill: below the list. Thank-yous: no change, above the list when there are any.

### 2. Pay and hours (TeamPayPage)
- Monthly total: headline. Wages, tax and insurance, hours: three facts.
- Free places: one row above the people, only for offices and homes. The people who use a desk are named.
- Per person name, role, hours, wage, gap to city pay: each row. Below city is yellow, and the lowest one has Raise in the blue strip. No strip when nobody is below.
- Staffing plan and pay rules: two rows, each opens a full page.
- Nobody to pay: one sentence, Hire people, and the same two rows.

### 3. Staffing plan (StaffingPlanView)
- Headline: "Nobody is missing", "One barista is missing", "Two baristas are missing", "A barista and a cook are missing", from three jobs on "3 people are missing".
- Who hires and the fee: the line under the headline. No manager: "you hire people yourself" and a Hire button.
- Manager post: first row. "Magnus has this job. Tap to see his page.", or "Nobody has this job" with Hire. No plus or minus.
- Each role, filled, target, vacancies, weeks open: name, status line, number between minus and plus, faces and dashed circles. Someone leaving: "1 leaving". More than eight: "+4" after the faces, as today.
- From the trade: "The usual for a café", once. Set by you: "You chose 4" with "Back to the usual 3".
- Seasonal crew: "Extra baristas in summer".
- No posts, company gone: state pictures, each with a way back.
- Refusal "That post cannot be set here": same short message, the number does not move.

### 4. Pay rules (CompanyLabourCard and its info sheet)
- Minimum pay: big figure. "(agreements)" is "Workers and companies in Norway agreed on it", the statutory kind is "It is the law". Offers below it are raised: same text.
- Standard week, paid leave, probation: three facts. Overtime and tiredness, notice, severance, sick pay: rows.
- Notice 4.3 weeks is written "1 month". Half a week for each year, 13 weeks at most, 2 weeks in trial time.
- Sick pay: the 12 days the employer pays are named. "State insurance only": "The state pays, not you". "None": "Nobody has to pay".
- "At will": trial time None, "You or the worker can stop on any day".
- Lowest pay in the team: one row, works for 5 or 31 people. New, not in the game today. Hidden with no staff, and the headline is then "These are the pay rules".
- The card on Pay and hours and its info popup are now one full page.

## Found in the game while drawing
- The city average is not lifted to the least pay (MarketWage.swift has no floor). A barista or helper starts from 34 000 kr, below the 37 000 kr of the law page. The pictures need the average to be at least 37 000. See question 1.
- Every country has a least pay today. The "None" page is only a safety net; its numbers are examples.
- The office-full check also stops the plus for people who need no desk (tutors, cleaners, designers). The picture lets that row work.
- Pay and hours lists the staff without the manager, but the total should be checked against that. The pictures list him and count him.
- Hours are rounded to whole numbers (38 h) while the rule says 37.5.
- A person on Pay and hours cannot be tapped today. Raise needs that.
- A tap on a waiting person opens Hire for the role, not for that person.
- Hide the row Staffing plan for a business without posts; the state is then only a safety net.

## Must be changed on neighbour sheets
- Nadia's pay is 40 400 kr here (city average 38 500). The sheet staff-supply-person-more shows 36 800 kr, which is below the least pay.
- Magnus and the others wear hats on other sheets.

## Invented for the pictures
Names Ingrid Moe, Omar Haddad, Lin Tran, Eva Lund; all pay figures and averages except Piotr's and Håkon's pay; 23 lost customers; the size of each team. Tax and insurance is 16.6% as in round one.

## Pictures wished for
1. Café staff in aprons without hats, drawn as whole characters, at least eight different people.
2. Four moods for each of them, as Nadia has.
3. Office staff for Fjordlund Partners (a receptionist, two tutors).
4. Flags drawn in one style for every country.

## Open questions
1. City averages below the least pay: a) never show or use an average below the least pay (drawn), b) lower Norway's least pay to 33 500 kr, c) a least pay for each job.
2. The Raise strip on Pay and hours: a) shows the one person furthest below the city (drawn), b) says "2 people get too little" and opens a list, c) no strip, only yellow words.
3. Where the staffing plan opens: a) a row on Pay and hours and on the Manager page (drawn), b) also a row on Team itself.

## Approved
The owner approved this sheet on 25 Dec 2026 (D118). Every open choice in it is settled as drawn.
