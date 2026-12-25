# Brief: staff-facts

PACKAGE "staff-facts": Person pages and the staff facts behind them
Notes from the planner: The person page and its five steps live in WorkerProfileSheet.swift, hosted from CompanyTeam.swift. No other package edits Engine/Sources/Businesses, so the other staff files there are free for you too.
Not yours: every file under Design (MBScreen, MBRow, MBButtons, MBPortrait, MBIcon, MBTabHost belong to design-kit). Use existing icons and row options. The speech-bubble icon (7) and text running under the bottom bar (44) are repaired there.
Nothing is removed: every step, row, action and worker-* identifier stays.

Engine first, each rule with a test that fails before the fix:
- Faces (0): give the face at the end of Hiring.hire, ManagerPeople.hire and Appointments, and sweep once when a save is loaded (FaceBook.sweep runs only in the periodic checks today). Test: every employed person has a faceKey right after setup.
- Pay (1, 2, 37, 38, 49): keep the rule. One shared gap function for mood(), Profile.underpaid and the screens (StaffRoutine.payGap exists). One sentence everywhere: 'Someone this good usually gets more'. Comparison: 'N % more than the city average pay' or 'less than'. Show the skill-adjusted figure. Do not change the setup hire that pays 1.02 times the asking wage and is Unhappy at once: report it.
- Raise (39, 40): a new key for the week of a real raise, written by every raise path; 'lr' stays the mood clock; a new hire reads 'never'; HireWords.weeksText for the rest.
- Price setter (21): failing test first (manager plus advisor duty, a week passes, prices still follow the manager). Then the manager keeps setting prices when there is one, and the duty row says what the duty does to prices. Who should set prices is an owner choice: report it.
- Course (8, 13, 14, 19, 20): odds text built from the same thresholds held as constants; the result carries the gain and the poached fact so the toast and the log use the right tone; extend CourseResult without breaking its other callers; claims about top skill only after checking the course rule.
- Duty words (23, 24, 25, 26): the sentences given in the faults. No change to effects or costs: the owner decides those.
- Verdict (48) and work report (52): one three-way verdict from the engine for chip, row and sentence; 'No work report yet. It comes after N weeks of work.' with WorkLog.minimumWeeks.
Screens:
- One back control (10, 17, 29, 43, 54, 55) and titles (11, 28, 53): pick one way and use it for all five steps: push each step as a page with its own .mbScreen title and the person's name as subtitle, or the ManagerPage.swift pattern .mbBack(step == .profile ? nil : ...). The 'Profile' text link is then not drawn; its spoken label goes with it, because MBScreen.swift has no label option and is not yours (say so in the hand-over). back() after paying stays.
- Hours (3, 41) through HireWords.hours everywhere; tenure words (4) also in CompanyStaffRoster.swift.
- Contract page (35, 36, 42, 45, 46, 47): the pay in place of the header sentence; history after the facts under 'History'; MBConfirmButton with identifier worker-warn; values as large as the row titles; every row and action stays.
- Course and duty pages (12, 15, 16, 18, 22, 27, 30, 31, 32, 33, 34), mood (5, 50), doing page (51), rows (9).
Waiting for an owner picture, not built now: the course opening in place (12), a grouped contract page (47), nesting 'Full report' (9). The tighter header and the one merged person page are faults 6 and 56, parked for approval.
Your files: native/App/Ledger/Features/Staff/WorkerProfileSheet.swift, native/App/Ledger/Features/Staff/CompanyTeam.swift, native/App/Ledger/Features/Staff/CompanyStaffRoster.swift, native/App/Ledger/Features/Staff/HireFlowKit.swift, native/App/Ledger/Features/Company/ItemPriceSheet.swift, native/App/LedgerTests/TeamPagesTests.swift, native/Engine/Sources/Businesses/Hiring.swift, native/Engine/Sources/Businesses/CompanySetup.swift, native/Engine/Sources/Businesses/FaceBook.swift, native/Engine/Sources/Businesses/ManagerPeople.swift, native/Engine/Sources/Businesses/Appointments.swift, native/Engine/Sources/Businesses/StaffProfile.swift, native/Engine/Sources/Businesses/StaffTalks.swift, native/Engine/Sources/Businesses/StaffRoutine.swift, native/Engine/Sources/Businesses/HiringRebuild.swift, native/Engine/Sources/Businesses/SalesItems.swift, native/Engine/Sources/Businesses/ManagerStore.swift, native/Engine/Sources/Businesses/WorkLog.swift, native/Engine/Sources/Businesses/ContractTalk.swift, native/Engine/Sources/Simulation/GameEngine.swift

Repository: the iPhone game "Magnate: Business Tycoon": a SwiftUI app (native/App/Ledger) over a pure-Swift rules engine (native/Engine), and a Supabase server. Read CLAUDE.md first; look your area up in native/plans/FILE_MAP.md and GAME_MAP.md.
THE OWNER tested the game on an iPhone and sent screenshots with these words: "There's a bit much happening everywhere. Something's are cheaply made like logos and colors when backdrops exist and properly made logos"; "There's too much happening especially considering there are no real players playing and the city is fully built already."; "The plots are wrong for buildings that are prebuilt, cheap residents screens. Game decides for you what needs to be built." Earlier: "Let some fresh air in", "proffesional and rich not like a cheap knock off". Readers traced every fault to the code (the screenshots themselves are private and not in this public repository; the words below describe them).
A FIRST FIXER STARTED and was stopped by a usage limit. Its work so far is on your branch. START by reading it: git fetch origin claude/w-p-staff-facts && git checkout -B claude/w-p-staff-facts FETCH_HEAD, then git log and git diff against origin/claude/next-build. Keep what is good, finish the rest. Merge the newest origin/claude/next-build into it before you go on.
OTHER TEAMS work at the same time on branches claude/w-o-<name> and claude/w-p-<name> (git ls-remote --heads origin 'refs/heads/claude/w-[op]-*'). Before your last push see what each changes compared with origin/claude/next-build (git diff --stat origin/claude/next-build...<branch>); if one changes a file you also changed, merge it into yours and settle conflicts keeping both changes. Say which you merged.
THE COORDINATOR'S RULINGS (some are for other packages; follow those that touch yours):
THE COORDINATOR'S RULINGS (they come from the owner's words and decisions; follow them):
MAP, PLOTS (map-plots):
- The plot comes from the building, never the other way round. A prebuilt place's lot is the building picture's ground shape plus a yard; the picture never reaches outside its lot; lots never overlap each other, a road, water or a neighbour's picture; field stripes and ground patterns stop at lot edges and roads.
- One drawing scale for buildings across the map, so sizes differ by kind as in life (a house small, flats bigger, a factory or farm much bigger). A farm's lot holds the whole farm (house, barns, fields). No building picture is shrunk to squeeze into a square that is too small: give it the room it needs in the city plan instead. Lots are not perfect squares (owner: plots and buildings are never perfect squares), but they must contain their building.
- The selection outline follows the lot on the ground and is drawn BEHIND the building picture; the status badge is not drawn on the selected place; nothing unexplained (a stray dot) is drawn on a plot.
- Put the geometry rule in pure code that tests can check for EVERY place of every bundled city: picture ground inside lot; no two lots overlap; no lot crosses a road; one scale. Prefer engine code (tests run on Linux); app unit tests under native/App/LedgerTests otherwise.
MAP, CALM (map-calm): the owner finds the map far too busy and has now DECIDED (25 Dec): the city keeps its full size, and the map is "calm until you ask". Build it so, with every threshold in one settings struct:
- Far away: districts and the player's own places only: district names (each name once, at most about twelve on screen) and the layer's soft tint; no mark per plot, no price tags, no white plot outlines.
- Middle distance: streets and the player's own places; free places are small quiet marks (a dot or a faint outline), with no tags and no tick or cross.
- Close: single places, with their price tag.
- Price tags and tick or cross marks otherwise appear ONLY when the player taps a place (that place) or searches or filters for something (then the matches get tags, the best first, never overlapping). The game does not suggest places by itself: the owner did not choose suggestions.
- A layer colours the ground softly (green good, red bad) with its own small legend; it puts no mark on every plot. One layer at a time (decided): choosing a layer switches the other off; nothing from another layer's legend shows. A layer with nothing to show says so in one calm line and is not offered as if it worked.
- "Bad" is never a first-aid kit: use a plain mark in the loss colour (a cross in a circle or a minus); good stays a tick. Everywhere, cards and rows included.
- The header (city name, the line under it, round buttons, chips, legend) has its own soft backing; no name, tag or mark is drawn under it; chips never run off the right edge (they scroll inside a clipped row with the chosen chip in view).
- Names are unique within a city; a name is never cut by another name (drop the less important).
PLACES AND PEOPLE:
- A free place has no residents; the card and the residents page always agree. Residents fit the home (one household in a house; flats by size). No cut-off face; two people in the same home never share a face picture.
- The PLAYER decides what to build: who is looking for a home is advice. Every row can be chosen, the most wanted is marked as such, and "Something else" leads to everything the zone allows. A page that lists kinds of building offers only what the zone allows (or shows the rest greyed with the reason), with a picture, the cost and what it would earn.
- No dead ends: a tile whose page would be empty shows the state on the tile and leads to the next useful step (a business that rents shows its rented place).
- A plot page: one main action first ("Build here"), figures that mean something for bare land only, the picture whole.
PEOPLE AT WORK: every fact has ONE source. Pay compared with the city's going wage decides both the "above or below" line and the mood reason; hours are written the same way everywhere; "No raise yet" when there has been none; a course is not offered to someone at the top skill; a chip and the sentence beside it never disagree.
LOOKS: a look sold or offered must show its own real picture in its preview (the game has painted backdrops, real logo pictures and real card pictures: use them). Do NOT remove any look, colour or logo in this job; where a look has no real picture, list it in docs/qa/ART_NEEDED.md with its id and the picture needed, and leave its redesign to the approved mockup.
CITIES: a country starts with its capital open; the next town opens by the rule in docs/CITY_ZONES.md; a player who already owns or rents in another city keeps access to it.
EVERYWHERE: nothing wider than the phone; the last row never hidden under the bottom bar; a page and the bottom bar share one colour mood (pages follow the player's backdrop palette); no decimals for money of 10 or more; plain words.
HOW TO WORK: push ONLY to claude/w-p-staff-facts (no force, no other branch, no pull request). Read code before changing it; reuse existing components. NOTHING IS REMOVED: no feature, rule, choice, look, test or accessibility identifier (python3 native/tools/ci/keep-guard.py must pass; native/plans/REMOVALS.md is not yours to edit). Every new control gets an accessibility identifier. The owner's rule: every reported bug gets a test that FAILS before the fix and passes after, wherever a test can express it: engine tests run on Linux (cd native/Engine && PATH=/opt/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH swift test --filter <Suite>; install with native/tools/install-swift.sh if missing; only the suites you touch), app unit tests under native/App/LedgerTests and UI tests under native/App/LedgerUITests run later on a Mac. You cannot compile the app here: check every call against its real declaration and list what you are unsure of. If you change engine numbers or stored state, old saves must still load (add a test).
Before each push: native/tools/parse-check.sh, python3 native/tools/ci/design-guard.py, python3 native/tools/ci/keep-guard.py, python3 native/tools/ops/file_map.py (commit its result). One line per fault in native/plans/OWNER_REQUESTS.md under "25 Dec: the owner's newest screenshots, package staff-facts". Commit in small steps, adding files by name (never "git add -A"), ending each commit message with the two lines "Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>" and "Claude-Session: https://claude.ai/code/session_01NCfzHWMfwnYRYTVRfQcaa4". Push after each solid step, so nothing is lost if you are stopped.
Nobody will answer questions: decide, and write the decision and the reason in docs/qa/RULE_CHOICES.md.
YOUR FINAL MESSAGE: per fault number: fixed (how, which test) or not and why; branches merged; files outside your list; compile doubts; pictures a Mac should take to confirm.

THE FAULTS (53):
1. [IMG_3918, art] The person has no face, only the letters HH in a large grey circle.
   where: Hiring.swift:252-283 (hire never gives a face); CompanySetup.swift:362 (search with faces: false); FaceBook.swift:66-93 (sweep); GameEngine.swift:389; WorkerProfileSheet.swift:440-447; MBPortrait.swift face(nil)
   cause: Staff the game hires for you (company setup, manager and season hiring) are created with faces: false, and Hiring.hire never assigns one. The only catch-up is FaceBook.sweep inside the weekly tick, so anyone hired this week ('0 weeks here') has faceKey nil and MBPortrait draws initials.
   proposed fix (check it): Give the face at the moment of employment: run FaceBook.sweep (or FaceBook.assign) at the end of Hiring.hire and the other hire paths (ManagerPeople.hire, Appointments), and once when a save is loaded so existing saves are repaired. No layout change. Add an engine test that every employed person has a faceKey right after setup, failing first.
2. [IMG_3918, rule] Pay shows 46,9k kr against an 'average 44k kr' (above average, figure in white), while Mood says 'Paid less than the job usually pays'.
   where: StaffProfile.swift:66-73 (cityPay = plain market pay) and :89-96 (mood gap); WorkerProfileSheet.swift:457-458; :566-569 (payGap on the contract page); CompanyTeam.swift:345-346
   cause: Two different yardsticks. The screen compares pay with the flat market wage. Mood compares it with market x (0.7 + skill/160), which for a 5 of 5 person is far above the market wage. The sentence says 'the job' although it means 'someone this skilled'.
   proposed fix (check it): Keep the rule. Expose the skill-adjusted figure from StaffProfile and use it on this screen, the contract page and the pay rows ('a month, people this good get X', orange when below). Reword the reason to 'Wants more for this skill'. Note that the game's own setup hire pays 1.02 x the asking wage and the person is instantly Unhappy; report that to the owner.
3. [IMG_3918, data] The record page's 'Last raise' underpaid note can disagree with the Mood reason for the same person.
   where: StaffProfile.swift:119-125 (underpaid) against :89-96 (mood); WorkerProfileSheet.swift:222
   cause: profile.underpaid divides the gap by the wage and uses the base wage only. Mood divides by the market wage and counts commission, bonus and perks.
   proposed fix (check it): Use one shared gap function for both. Test with a person whose perks close the gap.
4. [IMG_3918, data] Hours show as '38 h a week' although the contract is 37.5 hours.
   where: WorkerProfileSheet.swift:144 (payLine), :179 and :461 (figure); CompanyTeam.swift:351
   cause: Int(rounded()) on 37.5, while the contract rows use HireWords.hours (HireFlowKit.swift:93), which keeps one decimal. The contract page shows both '38 h a week' and '37.5 hours a week'.
   proposed fix (check it): Format all of them with the HireWords.hours number formatting ('37.5' plus 'hours a week'). No layout change.
5. [IMG_3918, words] 'Tutor, 0 weeks here. New this month' reads as broken.
   where: WorkerProfileSheet.swift:134, :139, :418; CompanyStaffRoster.swift:382 (same wording in the roster)
   cause: tenureText has no case for zero weeks, and 'New this month' is added on top for anyone under 4 weeks.
   proposed fix (check it): When weeks is 0 say 'Tutor, started this week'. Under 4 weeks say 'N weeks here' without repeating 'New this month'. Apply the same zero case in the roster.
6. [IMG_3918, words] The mood bar never says how the person feels; it gives only a reason, so the short yellow bar has no meaning.
   where: WorkerProfileSheet.swift:105-108 (moodNote) and :473-487
   cause: moodNote replaces the word (Unhappy, Mixed, Leaving) with the reason. The bar at 0.25 is 'Unhappy', but the word is never shown.
   proposed fix (check it): Show the word at the right of 'Mood' and the reason as a caption under the bar. Keep the same accessibility label content.
7. [IMG_3918, words] 'Send on a course: They may get better at the job' is offered to someone already at 5 of 5 skill, with no hint that there is little to gain.
   where: WorkerProfileSheet.swift:521 (course row)
   cause: The subtitle is fixed text and ignores the skill stars.
   proposed fix (check it): Keep the row. When the stars are at the top, use the subtitle 'Already top skill, little to gain', after checking the course rule allows that claim.
8. [IMG_3918, layout] The newest code has a sixth row, 'Full report', with the same document icon as 'Contract and warnings' and a subject close to 'How they are doing'. The screenshot shows only four rows plus these two buttons, without it.
   where: WorkerProfileSheet.swift:524-526
   cause: The report row was added reusing the .document icon.
   proposed fix (check it): Keep both rows and identifiers; give 'Full report' its own icon. Whether to nest it under 'How they are doing' is a design choice for the owner.
9. [IMG_3919, navigation] Two back controls: the round back button and a 'Profile' text link under the header. They go to different places. The round one leaves the person and returns to the team page; 'Profile' returns to the person.
   where: WorkerProfileSheet.swift:298-305 (stepPage); CompanyTeam.swift:82-89 (header from .mbScreen)
   cause: The course page is not a real page. It is a @State step swapped inside WorkerProfileSheet, so the header's back button does not know about it and a second text button was added. This affects all five steps (course, duty, record, doing, report).
   proposed fix (check it): Push each step with .navigationDestination and its own .mbScreen, so the one round back returns to the profile, and drop the 'Profile' link. Keep the steps, worker-course ids and the back() call after paying.
10. [IMG_3919, words] The page never says it is about a course. The header still shows only the person and company, and 'Send on a course' appears nowhere.
   where: CompanyTeam.swift:87 (.mbScreen(title: w.name, subtitle: company.name)); WorkerProfileSheet.swift:283-284
   cause: The title is fixed for all steps of the profile.
   proposed fix (check it): Title the pushed step 'Send on a course' with the person's name as subtitle.
11. [IMG_3919, needs-design] A whole page for one row; about nine tenths is empty. There is no picture, no skill now and no hint of what happens next.
   where: WorkerProfileSheet.swift:283-284 and 317-341
   cause: The tutor trade has a single course (['c1','Pedagogy certificate',12000,6,5] in trades.json), and the step draws only the row list until one is selected.
   proposed fix (check it): Show the owner a layout where the course opens in place under the 'Send on a course' row on the profile, or as a compact card. Without changing the layout now: add the page title, the person's current skill, the chances and the warning, all visible before any tap.
12. [IMG_3919, rule] The course is offered to someone at 5 of 5 skill with no word about it. The screen cannot show any benefit for them.
   where: WorkerProfileSheet.swift:322 and 514; StaffProfile.swift:10-11, 76-79 and 137-150
   cause: courses() depends only on the trade, not the person. Five stars starts at 80 on a 0-100 skill scale, so a 5-star person may still gain hidden points (the course is not strictly useless below 100). At 100 the gain is wholly wasted, because skill is clamped.
   proposed fix (check it): Keep the choice. On the step and the profile row, say 'Skill 5 of 5. No more stars to gain; their work can still improve a little.' If the skill number is 100 (s.delivers), say 'Already as good as they can get' and disable Pay.
13. [IMG_3919, words] 'A solid boost to what they can do, if it takes.' is vague: no chance, no size, and 'if it takes' is hard for a child.
   where: StaffProfile.swift:79 (text); odds at lines 141-147
   cause: The text is picked from three phrases by maxGain and never states the odds that the engine rolls.
   proposed fix (check it): Build the line from the same thresholds, held as constants: 'Better at the job: 8 times in 10. Nothing: 2 in 10.' (82% and 18%). Keep it within the row's two lines.
14. [IMG_3919, layout] The risk (it may change nothing, or a rival may take them) is hidden until the row is tapped, and nothing shows the row can be tapped: no button and no arrow.
   where: WorkerProfileSheet.swift:323-340
   cause: Select-then-pay is used even with one course. MBRow is built without chevron, and the warning and Pay button sit inside 'if let c = selected'.
   proposed fix (check it): When there is only one course, select it by default so the warning and 'Pay' button show at once. Keep tap-to-select for trades with several.
15. [IMG_3919, layout] When the course is selected, the brass marker bar is drawn on top of the first letters of the name and description.
   where: WorkerProfileSheet.swift:327-329; MBRow.swift:58-74
   cause: A 2 pt capsule is overlaid on the row's leading edge, and this row has no leading slot or inner padding, so the text starts at the same x.
   proposed fix (check it): Give the row leading padding (MB.Space.m) for the marker, or use an existing selected-row treatment.
16. [IMG_3919, layout] Left edges do not line up: the back button, 'Profile' and the course name each start at a different x.
   where: MBButtons.swift (QuietLabel .padding(.horizontal, 12)); WorkerProfileSheet.swift:300
   cause: The text-only quiet button keeps 12 pt side padding, so 'Profile' is indented against the row below.
   proposed fix (check it): Removing the 'Profile' link (one back control) cures it.
17. [IMG_3919, words] The price reads '12 000 kr' in the row, but the Pay button formats it in short form (likely '12k kr').
   where: WorkerProfileSheet.swift:325 and 336
   cause: The row uses MBMoney and the button uses cur.compact.
   proposed fix (check it): Use the same full amount in both places, and add that the company pays.
18. [IMG_3919, words] A failed course is announced as good news, with a doubled full stop: 'Pedagogy certificate: Nothing sticks. Wasted money..' in the good tone. The event log also marks it good.
   where: WorkerProfileSheet.swift:349; StaffProfile.swift:145 and 153
   cause: The toast appends '.' to a message that already ends with one and always passes tone 'good'. MarketEvents.log hardcodes tone: "good".
   proposed fix (check it): Drop the extra period. Use a neutral or warning tone when nothing was gained, both in the toast (from the result) and in the log (gain > 0 ? good : n).
19. [IMG_3919, rule] If a rival takes the person after the course, the pop-up still only reports a good result ('Great result'), and the page returns to someone who has left.
   where: StaffProfile.swift:148 and 157-162; WorkerProfileSheet.swift:346-353
   cause: takeCourse returns .done(msg) even when it dismisses the worker. The poaching is only written to the notes.
   proposed fix (check it): Carry the poached fact in the result message and show it in the warning tone. The existing WorkerGone view can then make sense.
20. [IMG_3920, rule] Giving someone the Market advisor duty quietly takes price setting away. The price sheet then says 'Market advisor sets this price' and a manager stops changing prices. Nothing sets prices in the advisor's place. The duty text only says it shows what a new product would do. This is the game deciding for the player without saying so.
   where: SalesItems.swift:58-61 (helper); ManagerStore.swift:26 (pricing only runs for .manager); ItemPriceSheet.swift:81 and 368; HiringRebuild.swift advisor text (~line 247)
   cause: priceSetter returns .advisor as soon as anyone holds the advisor role or duty, but the only weekly price code requires .manager.
   proposed fix (check it): First write a failing engine test: manager plus advisor duty, a week passes, prices still follow the manager. Then make helper() return the manager when there is one, or make pricing() also run for .advisor. Say on the row what the duty does to prices. Which of the two should set prices is an owner choice.
21. [IMG_3920, data] A duty that someone else already covers is offered as if new. Effects do not stack, so giving it a second time does nothing.
   where: WorkerProfileSheet.swift:49-53 (Duty has no 'filled') and 182; HiringRebuild.swift RoleEffects.filled (~267)
   cause: The list drops RoleOption.filled. filled() is true if any one person has the role or duty.
   proposed fix (check it): Carry filled into Duty, and for rows this person does not hold, show 'Someone does this already', reusing the hire screen's wording. Also leave out the person's own job.
22. [IMG_3920, rule] Accountant and Cleaner say the same sentence with 10 and 8. There is no reason to pick Cleaner, because both are free and Accountant is stronger. The screen does not say they add up when two different people hold them.
   where: HiringRebuild.swift accountantInspection/cleanerInspection (~239-240), table (~248-249), inspectionRelief (~292)
   cause: Both only lower the same inspection chance. setDuty has no cost or skill requirement.
   proposed fix (check it): Now, words only: 'Fewer fines at safety checks. Adds to the cleaner's help.' and the matching line for Cleaner. Giving the two duties different effects or costs is a rule change the owner must decide.
23. [IMG_3920, words] 'Inspections find fewer faults (10 points lower chance)' is hard to read and does not say what is at stake. An accountant helping with a workplace safety check also makes little sense.
   where: HiringRebuild.swift table (~248-249); SpecialEvents.swift:52
   cause: The text shows the raw probability subtraction. The relief applies only to the 'g_inspect' event (a fine), not to tax audits.
   proposed fix (check it): 'Safety checks fine you less often (10 fewer in 100).' Whether the accountant should help with tax audits instead is an owner decision.
24. [IMG_3920, words] 'The front door brings 8% more awareness' uses a hard word and is wrong about what happens. No people arrive at a door. The 8% only enlarges the name-building from ads and word of mouth, so with neither it adds nothing.
   where: HiringRebuild.swift table 'recept' (~250); Marketing.swift:230
   cause: awarenessFactor multiplies the weekly marketing gain.
   proposed fix (check it): 'Ads and word of mouth make 8% more people hear of you.'
25. [IMG_3920, words] '30% while you work somewhere else' is unclear and misleading. The higher number applies when you work under 20 hours a week at this business.
   where: HiringRebuild.swift table 'marketer' (~246); awarenessFactor (~286-291)
   cause: The text hides the 20-hour rule (ownerAwayHours).
   proposed fix (check it): 'Ads reach 15% more people. 30% more if you work here under 20 hours a week.' Or show only the number that applies now.
26. [IMG_3920, words] No cost or pay effect is shown. The player cannot tell that an extra duty is free, so 'No extra duty' looks like it might save money.
   where: WorkerProfileSheet.swift:357-375 (WorkerDutyStep)
   cause: setDuty changes no wage, hours or skill, and the screen says nothing about it.
   proposed fix (check it): Add one line above the list: 'No extra pay. One extra job per person.'
27. [IMG_3920, navigation] The screen has no title or question. The header shows the person and company, then a lone 'Profile' word, then the list. Nothing says these are extra jobs to choose from.
   where: WorkerProfileSheet.swift:298-307 (stepPage); CompanyTeam.swift:80-87
   cause: The duty step is swapped inside the person page and has no heading of its own. The record step does have one.
   proposed fix (check it): Add the heading 'Give an extra duty' with the .pageTitle style, as WorkerRecordStep does.
28. [IMG_3920, navigation] Two ways back that go to different places: the round arrow leaves the person, while 'Profile' returns to their page.
   where: WorkerProfileSheet.swift:300 (stepPage); CompanyTeam.swift:85 (mbScreen back button)
   cause: Steps are local state inside a pushed page, so the header back button does not know about them.
   proposed fix (check it): Make the header arrow go back one step while a step is open, and keep the 'Back to the profile' accessibility label on it. Alternatively, push the steps as real pages. Check the UI tests that tap 'Profile' before changing it.
29. [IMG_3920, layout] The divider lines start far to the right of the text, so they look broken and misaligned. 'Profile' is also indented differently from the list.
   where: WorkerProfileSheet.swift:365 (MBRowStack with default inset); MBRow.swift:152-168
   cause: The default inset (30 + spacing) leaves room for a leading icon that these rows do not have.
   proposed fix (check it): Add a leading icon to each row, which makes the inset correct, or pass inset: 0.
30. [IMG_3920, art] A plain text list with no pictures or icons. It looks cheap next to the person page, which uses icon rows.
   where: WorkerProfileSheet.swift:366-372
   cause: MBRow is used without its leading slot.
   proposed fix (check it): Give each duty an MBIconView in the leading slot, in MB.brass, as rows() does at line ~515. Use existing icons only.
31. [IMG_3920, layout] About the lower 40% of the screen is empty, under a large gap above the first row.
   where: WorkerProfileSheet.swift:298-307 and 357-375
   cause: Six short rows, with nothing about the person or what they do now.
   proposed fix (check it): The title, the one-line explanation and the row icons above fill the top properly. Some air at the bottom is fine, so add no filler.
32. [IMG_3920, words] The messages after choosing are confusing or false: 'They work it from your office where needed' and 'there may be no free place'. There is no office or place limit for duties.
   where: WorkerProfileSheet.swift:381-382
   cause: The text does not match setDuty, which fails only for a missing person or a duty this trade does not offer.
   proposed fix (check it): 'Done. They now also work as <duty>.' and 'That duty cannot be given now.'
33. [IMG_3920, rule] A person who is working their notice can be given a duty that has no effect, and the screen still says it was set.
   where: WorkerProfileSheet.swift:515; HiringRebuild.swift filled() (~267)
   cause: filled() ignores anyone with noticeWeeks above 0, but neither the row nor setDuty checks it.
   proposed fix (check it): On the duty screen, say 'They are leaving, so a new duty will not help.' Keep the choices.
34. [IMG_3921, words] The same contract facts appear several times. 'Paid by the hour', 'Full time' and '100 %' are in the grey header line, again in the Type row (Full time / Hourly), in the Working row (100 %), and again in the 'Hired: full time, 100 % of a full week.' row.
   where: WorkerProfileSheet.swift:144 (payLine), 201-203 (contractRows type/working), 210-212 (history rows), 612 and 616-622 (view); Hiring.swift:272
   cause: WorkerRecordStep prints a summary line made from the same contract fields and then lists those fields as rows. The last 4 history entries are added as more rows, and the hire entry's text restates the contract.
   proposed fix (check it): On this page, stop drawing the payLine sentence and put the pay itself there (see the missing-wage fault). Type and Working rows already carry every fact in it. For the history entry with kind 'hired', show the title 'Hired' with its date and keep the stored text as it is, so no data or feature is lost.
35. [IMG_3921, words] The page never says what the person is paid. '7 % above the city' is a percentage of a figure that is not shown.
   where: WorkerProfileSheet.swift:612-615
   cause: WorkerRecordStep shows payLine (basis, hours, contract) and the gap, but never s.monthlyWage.
   proposed fix (check it): Replace the header line with the existing figure the profile uses: cur.compact(s.monthlyWage) + ' a month', with the city comparison beside it.
36. [IMG_3921, words] '7 % above the city' is not understandable. Above the city's what?
   where: WorkerProfileSheet.swift:188-194 (payGap), also used at CompanyTeam.swift:345
   cause: The words 'average pay' are left out of the sentence.
   proposed fix (check it): Say '7 % more than the city average pay' / '7 % less than the city average pay'.
37. [IMG_3921, data] The pay statements contradict each other. This page says pay is 7 % above the city, while the same page and the profile say 'Paid less than the job usually pays'.
   where: StaffProfile.swift:92 and 101 (mood gap), 113 and 125 (underpaid); StaffProfile.swift:66-74 (cityPay); WorkerProfileSheet.swift:222
   cause: There are two yardsticks. cityPay is the plain market wage for the role. 'underpaid' and the mood compare against market x (0.7 + skill/160), so a skilled person above the city average still counts as underpaid. The wording calls that second figure what 'the job' pays. Also, mood counts bonus, commission and perks as pay, but the 'underpaid' flag counts only the wage.
   proposed fix (check it): Keep the rule and name it correctly: 'Paid less than someone this skilled usually gets', in both the row and the mood reason (TeamPagesTests.swift:29 quotes the old string, so update it). Make profile.underpaid use the same effective pay as mood(). Show the line next to the city comparison, not under Last raise.
38. [IMG_3921, data] 'Last raise: 0 weeks ago' for a person who was just hired and never had a raise.
   where: Hiring.swift:257; StaffProfile.swift:123; WorkerProfileSheet.swift:220
   cause: Hiring sets m.lastRaiseWeek = s.week as the start of the 'no raise for a year' clock. The profile reads the same field as a real raise date.
   proposed fix (check it): Store the week of a real raise under its own key, written by StaffTalks.raise (and the promotion and story raises), and show that; 'never' is already the fallback text. Leave 'lr' as the mood clock. Add a test that a new hire reads 'never', failing before the fix.
39. [IMG_3921, data] Same row, other direction: after a smaller raise it says the last raise was 26 or 39 weeks ago, although it was given today. It can also read '1 weeks ago'.
   where: StaffTalks.swift:58-68; WorkerProfileSheet.swift:220
   cause: A raise below the needed percent back-dates lr to week - 26 or week - 39 to soften the mood effect, and the screen shows that back-dated value. The text is built without a singular form.
   proposed fix (check it): Show the separate real raise week from the fix above, and format it with the existing HireWords.weeksText (0 reads 'this week').
40. [IMG_3921, data] '38 h a week' and '37.5 hours a week' on the same page.
   where: WorkerProfileSheet.swift:144; HireFlowKit.swift:93; also WorkerProfileSheet.swift:174 and CompanyTeam.swift:351
   cause: One place rounds 37.5 (StaffModel.fullWeekHours) to a whole number with Int(rounded()); the other keeps one decimal.
   proposed fix (check it): Use HireWords.hours(p.hoursPerWeek) in every place that shows contracted hours, including the profile figure and the team pay list.
41. [IMG_3921, words] The history line 'Hired: full time, 100 % of a full week.' is a whole sentence in bold row-title size. It reads like a debug log among the labels and has no heading saying it is history.
   where: WorkerProfileSheet.swift:210-212
   cause: contractRows turns each history entry's text into an MBRow title and mixes it into the contract rows, between Notice and Last raise.
   proposed fix (check it): Draw history entries after the fact rows under a small 'History' title, with the date as the row title and the text as the subtitle. Same MBRow, no new component.
42. [IMG_3921, navigation] Two ways back are stacked: the round back arrow in the header and a floating 'Profile' text link under it, with a large empty band around it. The arrow leaves the person altogether instead of going back one step.
   where: WorkerProfileSheet.swift:298-306 (stepPage); CompanyTeam.swift:82-89
   cause: The record page is an internal step of WorkerProfileSheet. The header's .mbScreen is applied by the caller and does not know about the step, so stepPage adds its own back button.
   proposed fix (check it): Use the pattern ManagerPage already has (.mbBack(page == .main ? nil : { page = .main })): move step into a binding, or apply mbScreen where the step is known, so the header arrow returns to the profile. Then the extra link is not needed; keep its accessibility label on the header arrow.
43. [IMG_3921, rule] 'Written warning' is a single tap with no confirmation, although it puts a lasting warning on file. It also looks greyed out, as if disabled, and sits right under a row called 'Written warnings'.
   where: WorkerProfileSheet.swift:623-625 and 642-647; StaffProfile.warn
   cause: The button calls warnStaff directly with the muted secondary style, while 'Let go' on the same page uses MBConfirmButton.
   proposed fix (check it): Use the existing MBConfirmButton (title 'Give a written warning', keeping identifier worker-warn) with one line saying two warnings make a dismissal easy to defend.
44. [IMG_3921, words] 'Notice: 4 weeks from them' and 'From you: 2 weeks without cause' are legal shorthand a child would not understand.
   where: WorkerProfileSheet.swift:208
   cause: The wording is compressed, and %g with 'weeks' can also print '1 weeks'.
   proposed fix (check it): Row title 'Notice', subtitle 'If they quit: 4 weeks. If you let them go without a good reason: 2 weeks.', with no separate value, using a correct singular.
45. [IMG_3921, needs-design] The page is a flat list of nine equal rows, several of them empty ('Hours worked 0', 'Written warnings 0', 'Last raise'), so the few facts that matter do not stand out. The bold labels are larger than the small values.
   where: WorkerProfileSheet.swift:606-640
   cause: contractRows + recordRows are concatenated into one MBRowStack with .caption values.
   proposed fix (check it): A grouped layout (Pay, Contract, Record) needs a picture for the owner first. Without changing the layout now: remove the duplicate header sentence, fix the values and wording above, and use a value text style as large as the row title. Keep every row and action.
46. [IMG_3922, words] The chip says 'Meets it' while the line under it says 'Doing better than the pay leads you to expect'. 'Meets it' also does not say what is met.
   where: Chip and caption under Skill
   cause: The chip is two-way (meets = perf >= expected - 5) but the sentence is three-way (perf >= expected + 10 is 'better'). WorkerProfileSheet.swift:699 and HiringRebuild.swift:345-346. The same two-way wording is on the profile row at line 517 ('Meets what the pay asks').
   proposed fix (check it): Have WorkerProfile give one three-way verdict from the engine (better, as expected, below). Use it for the chip ('Better than expected' / 'As expected' / 'Below expected'), for the profile row subtitle at line 517 and for the sentence. Keep the worker-doing identifier.
47. [IMG_3922, words] 'Why they feel this way: Paid less than the job usually pays' although the person is paid 7 % above the city average.
   where: Why they feel this way (and 'Last raise' on the Contract and warnings page)
   cause: Mood compares pay with the city wage multiplied by (0.7 + person skill/160), up to about 1.33x for a top person, but the sentence talks about what the job usually pays. StaffProfile.swift:95-96. profile() at line 112 uses a second formula (divides by wage and ignores perks and bonus) for 'underpaid', shown at WorkerProfileSheet.swift:222.
   proposed fix (check it): Change the words, not the rule: 'Someone this good usually gets more' in both places. Make Profile.underpaid use the same effective-pay gap as mood (StaffRoutine.payGap already computes it). Add an engine test with pay above the city and high skill. TeamPagesTests.swift:29 passes its own string, so it is unaffected.
48. [IMG_3922, words] The heading asks 'Why they feel this way' but the page never says how they feel.
   where: Why they feel this way
   cause: reasons() lists moodBad and moodGood but never shows s.moodWord (WorkerProfileSheet.swift:707-719). The mood word is only on the previous page.
   proposed fix (check it): Put the mood in the heading using s.moodWord, for example 'Why they are unhappy' / 'Why they are content', with 'How they feel: Mixed' for Mixed and Leaving handled in plain words.
49. [IMG_3922, words] 'Delivers Excellent' and 'Skill 5 of 5, outstanding' are the same number told twice with two different top words.
   where: Delivers and Skill rows
   cause: Both come from p.performance. Delivers uses Words.level (Poor to Excellent); Skill uses StaffProfile.band (Entry level to Outstanding). WorkerProfileSheet.swift:146, 176-178, 697-698; StaffProfile.swift:8-12.
   proposed fix (check it): Use one word scale here: Skill shows only '5 of 5' and leaves the word to Delivers (nothing is lost). Rename 'Expected' to 'Expected for this pay' and 'Delivers' to 'How good they are'.
50. [IMG_3922, words] The page says they deliver 'Excellent' and are 'doing better', then says it is too early to judge their work.
   where: How the work goes
   cause: Delivers is the person's skill figure, shown from day one. Work feedback needs 4 worked weeks (WorkLog.swift:38, 132-133). The wording makes the two read as a contradiction, and does not say how long to wait.
   proposed fix (check it): Say what is missing and keep it apart from skill: 'No work report yet. It comes after 4 weeks of work.' Use minimumWeeks for the number.
51. [IMG_3922, layout] The page has no title. After the header comes only a floating purple word 'Profile', which looks like a stray heading, so the page never says it is 'How they are doing'.
   where: Top of the page under the person's name
   cause: stepPage adds only a text button 'Profile' (WorkerProfileSheet.swift:298-304) and WorkerDoingStep has no pageTitle, unlike WorkerRecordStep, which has 'Contract and warnings'.
   proposed fix (check it): Give WorkerDoingStep the same pageTitle header as WorkerRecordStep: 'How they are doing', with the header accessibility trait.
52. [IMG_3922, navigation] Two different 'back' controls: the round arrow leaves the person altogether, while the 'Profile' word goes back one step.
   where: Header arrow and 'Profile' link
   cause: The sub-pages are local @State steps inside one pushed destination (CompanyTeam.swift:82-89, WorkerProfileSheet.swift:241-304), so the navigation arrow pops past the profile.
   proposed fix (check it): Make the header arrow return to the profile step when a step is open (hide the system back button for that state and route it to go(.profile)), and keep one control. Keep the 'Back to the profile' accessibility label on whichever remains, and check UI tests that tap it.
53. [IMG_3922, layout] 'Profile' is indented further than every other line on the page.
   where: 'Profile' link, about 36 px (12 pt) right of the left margin
   cause: MBQuietButtonStyle(textOnly:) adds 12 pt of horizontal padding (MBButtons.swift QuietLabel) and stepPage does not offset it.
   proposed fix (check it): Offset the button by -12 pt at the leading edge in stepPage (not in the shared style). This is moot if the link is replaced by the header arrow.

END OF BRIEF
