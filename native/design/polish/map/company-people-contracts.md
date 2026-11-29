# Map: company-people-contracts

Paths are relative to `native/App/Ledger`. I read all 24 files in full. Nothing in this slice uses `SoundCues`. Sound is off by default (`Design/SoundCues.swift:25`). The only sound these flows can reach is the generic `paymentOut` that `GameStore.runConfirmed` plays (`Core/GameStore.swift:738`), and only when a confirmed action reports nothing itself. The animation primitives are `Motion.quickAnimation` (easeInOut 0.22), `Motion.moveAnimation` (spring 0.32/0.86) and `Motion.revealAnimation` (easeOut 0.6). Haptics are `tap` (soft 0.6), `choose` (selection), `success`, `warning` and `option` (selection).

## Overview

This slice covers the people side of a company: the Team tab, the staff roster, worker profiles, the manager and executive posts, the hiring funnel (ad or agency, then applicants, then the terms talk), contract renegotiation, licence signing, volume contracts and tenders, and the project boards.

Today it is a stack of caps-label sections, hairline rows, `FlatRow` label/value pairs, chip rows and stock controls. Every consequence goes through a text `PendingAction` dialog and a `store.show` toast.

- **People:** a person is a 36–56 pt `ThumbnailView` circle and a name. There is no body language, no reaction, and nothing on screen changes when they say yes or no.
- **Motion:** the only motion is chevron rotation and expand/collapse at `quickAnimation`, plus one opacity crossfade between the two hire stages. `OrgMotion.swift` is the only bespoke motion file, and nothing in this slice uses it. Its only callers are `ChainView` and `CompanyManagement`.
- **Hiring:** the best moment in the whole funnel, "Hired", fires `Haptics.option()`. That is the weakest selection tick in the app.
- **Tenders:** three sibling screens implement tender bidding three different ways. One of them spends money without a confirmation.

## The three human moments, beat by beat

### 1. Hiring a worker

1. **Company Team tab** (`CompanyTeam`, `CompanyTeam.swift:7`). You see the static display figures "N people · cost a month" and a full-width "Hire workers" `PrimaryButtonStyle` (`:56`), which fires `Haptics.tap`. A system `navigationDestination` push (`:23`) opens `HireWorkersView`. No custom transition.
2. **Hire workers screen** (`HireWorkersView.swift:60`).
   - A `TeamHero` shows "0 applicants waiting" plus a paragraph of running-ad text (`:88`).
   - Below it: "Which role" wrap of `HireChip`s (`:121`, `Haptics.choose`, no animation), a free-text `LedgerField` for a custom role, and a "How to look" `SegmentedPill` for Job ad or Agency (`:140`) with a caption.
   - A bottom bar holds `PrimaryAction` "Post the ad · €fee" (`:153`).
3. **Confirm.** A `PendingAction` dialog reads "Post a job ad for a cook? Cost:… Benefit:… Risk:…" (`:168`). Paying fires `Haptics.success` and the toast "Ad running. About 4 people should answer…" (`:172`). The screen itself does not change except the hero text.
4. **Wait.** Applicants arrive over game days as inbox messages. The list then appears under "Applicants" as `ApplicantRow`s (`HiringApplicantCard.swift:17`), with an optional "Sort:" `Menu`.
5. **Inspect.** The side chevron toggles CV details with `Motion.quickAnimation` (`HireWorkersView.swift:225`). It has no explicit transition, so the details pop or fade in. "Pay for a trial week · €x" leads to a `PendingAction`, then `Haptics.success` and a toast with the first observation (`HiringApplicantCard.swift:124`). The observation lines then appear in the row.
6. **Open the talk.** Tapping the row (`Haptics.tap`) sets `talk`, and a system push goes to `HireOnePageHost` and then `HireOnePage` (`HireWorkersView.swift:80`).
7. **Stage 1, quick offer** (`HireOnePage.swift:170`).
   - Header: a 48 pt portrait, the name, and "Age 34 · CV impression" (`:147`).
   - `TeamHero` "Ana asks €2.4k a month" with gap context (`:189`), then a "What you know" fact list (`:223`).
   - In simple mode (terms locked) there are Below / Going rate / Above chips (`:203`). Otherwise a "costs you in all" `FlatRow` pair.
   - Footer: "Offer the going rate · €x", plus "Change the offer" and "Walk away" tertiary buttons (`:248`).
8. **Stage 2, pay (optional).** `go(2)` runs `withAnimation(Motion.move)`, but both stage views only carry `.transition(.opacity)` (`:137`), so the change is a crossfade.
   - Shown: `TeamHero` "Your offer €x", "Hear their ask" (which appends one bubble, `:382`), Ask / Market / Middle / Yours chips, a −/slider/+ row (`:402`), a cost line, an hours `SegmentedChoice`, and only the last `SpeechBubble` (`:337`).
   - A system `DisclosureGroup` "More terms" (`:472`) holds contract type, basis, seasons, commission, bonus, expenses, vehicle, expectations and promises.
9. **Confirm.** A `PendingAction` reads "Offer €x a month to Ana?" (`:570`).
10. **Outcome** (`:573`). Two bubbles are appended. Each outcome then plays out differently:
    - **Hired:** `Haptics.option()` (`:585`), a `store.outcome` toast, and `model.hired = true`. The `Group` swaps to `ended` with no transition (`:38`).
    - **Countered:** the offer jumps to the counter figure (no animation) and `Haptics.tap`.
    - **Refused:** `Haptics.warning`.
    - **Walked away:** the ended screen with "No deal".
11. **Ended** (`:593`). The display word "Hired" (in gain colour) or "No deal", a closing line, the full stack of bubbles, and a "Done" primary button. No portrait, no contract and no signature.

**Bug:** a counter or refusal from **stage 1** is never shown on that page. `quickStage` renders no `model.lines`, and `quickActions` still offers `tierWage` or `s.market` rather than the counter (`:250`). The player sees only the toast.

The manager, executive and team-post variants differ at the start. You run an "Executive search" `PendingAction` (`CompanyTeamRoster.swift:274`, `ManagerSheet.swift:264`, `OpenPostRow.swift:65`). `CandidateHireList` rows then offer "Talk terms" (`HireFlowKit.swift:180`), which opens `HireOnePage(embedded: true)` as a **centerSheet on top of a centerSheet** (`HireFlowKit.swift:238`). `ExecutivePosts` skips the confirmation and charges the fee on tap (`ExecutivePosts.swift:119`).

### 2. Negotiating a contract (existing employee)

1. In the roster, a `SlimWorkerRow` tap (`Haptics.tap`) sets `store.workerPopup` (`CompanyStaffRoster.swift:110`). RootView presents `WorkerProfileSheet` as a `.detail` centerSheet (`Root/RootView.swift:32`).
2. **Profile.**
   - A 56 pt portrait, the name in title style, "role · tenure", and the mood word in colour (`WorkerProfileSheet.swift:198`).
   - `TeamHero` with the wage.
   - If they asked for something, a raised card "Ana has asked about a pay rise" (`:214`).
   - A `WorkerActionBar` with "Discuss contract" primary and a "…" `Menu` (`:59`).
3. "Discuss contract" (`Haptics.tap`) flips `discussing`. The **whole sheet body swaps with no transition** (`:22`) to a "‹ Profile" text button above `ContractDiscussionView`.
4. **Discussion sheet**, top to bottom (`ContractDiscussionView.swift:32`):
   - Header: 44 pt portrait and a `TeamHero` "Pay now".
   - If there is an open request, "Their request": an `AskOfferCard` (`:89`), consequences, "Meet them part way" chips (always drawn unselected, `:133`), and Agree / Delay / Decline buttons.
   - "Current contract" `FlatRow`s.
   - "Discuss" topic chips. Unavailable ones are dimmed to 0.45.
   - The topic editor. It uses chips plus **stock `Stepper`** (`:185`, `:195`, `:399`), a **stock segmented `Picker`** for authority (`:189`) and an `AmountField`.
   - "What it means" (`:273`): the cost before/after `FlatRow`s, quit-risk words, and labelled notes with SF Symbols.
   - The reply bubble, if there is one.
5. The footer "Put it to Ana" is attached with a `Color.clear.frame(height: 0).popupFooter` hack (`:335`). It opens a `PendingAction` whose message is a run-on summary paragraph (`:356`).
6. **Reply** (`:376`). Again each reply type plays differently:
   - **Agreed:** `Haptics.success`, `store.outcome` toast, the bubble cleared. The contract card rows update in place with no animation.
   - **Counter:** `Haptics.tap`, a single `SpeechBubble` set (no entrance animation), and the stepper value overwritten.
   - **Resigned:** `Haptics.warning`, a toast, and then `dismiss()` if they are no longer employed.
7. The "Promise" section and "Contract history" rows sit below the footer area.

The manager's pay talk reuses the same view as a `ManagerSheet` subpage. It also swaps with no transition (`ManagerSheet.swift:33`).

### 3. Signing a document (licence application)

1. **Licences list.** `CompanyLicences` (`DocumentSignSheet.swift:63`) sits inside the Operations sheets. It shows a `TeamHero` "1 of 3 held" and hairline rows with name, fee, an "Unlocks …" caption and a status word. "Fill in and apply" (`Haptics.tap`) sets `signing` (`:116`).
2. A `.detail` centerSheet with tone `.investment` opens `DocumentSignSheet`, locked (`:86`, `:47`).
3. **`SignPopup`** (`PaperSignSheet.swift:6`):
   - Top: "To: issuer" subtitle, a note, and a `PopupSection` with Fee and Answer expected "at once".
   - An SF Symbol checkbox, "I confirm that the details are true…" (`:29`, `Haptics.choose`, no animation).
   - A **110 pt white rounded rect `SignaturePad`** with navy 2.2 pt ink drawn in a `Canvas` (`DocumentSignSheet.swift:7`), placeholder "Sign here with your finger", and a caption.
   - Footer: Clear / "Sign and send". The send button enables once the box is ticked and at least one stroke exists.
4. **Send** (`DocumentSignSheet.swift:52`). `applyForDocument`, then `Haptics.success` and the toast "Food licence: approved.", then `onClose()` and a plain sheet dismissal.

The signature is thrown away. No stamp, seal, envelope or status change is animated, and the licence row just reads "Held" when the sheet closes. The same popup is used by `FranchiseBrandsView`.

---

## Surfaces

### CompanyTeam — `Features/Companies/CompanyTeam.swift:7` — tab

- **Reach:** the Company detail screen's Team section (`CompanyDetailView.swift:136`). The player reads headcount and cost, hires, and opens perks.
- **Look:**
  - A two-figure hero: "12 people", a 0.5 pt rule, "€34k a month". Wage and hours caption below (`:40`).
  - A full-width primary "Hire" button and a "places free" caption.
  - A `LedgerRow` "Perks".
  - `CompanyStaffRoster` below.
  - No art. The empty state is "No staff yet" display text and a caption (`:36`).
- **Motion:** `Haptics.tap` on Hire (`:56`). Nothing else. The figures do not count up when staff change.
- **States:** empty is copy only. Blocked hiring is shown as a caution caption (`:73`). There is no first-time moment for a first hire.
- **Why it reads as web:** a dashboard header with a button and a settings row. Nothing here feels like a place where people work.
- **Signature moment:** a headcount strip of tiny portraits that slides apart to seat each new hire's face, with the monthly cost ticking up beside it.
- **Performance:** `teamMetrics`, `workplaces`, `hireBlock`, the `staffPerkOptions` filter with `staffPerkIsOn` per perk, and `staffPerksMonthlyTotal` all run on every body pass.
- **Effort:** M

### CompanyPerksPopup — `Features/Companies/CompanyPeopleActions.swift:52` — popup

- **Reach:** the Perks row opens it as a `.medium` centerSheet (`CompanyTeam.swift:24`). The player toggles company-wide perks.
- **Look:** a subtitle line, then rows of name, detail and a cost/quit line, each with a `LedgerSwitch`. Car recipients are listed as caption text (`:111`).
- **Motion:** `Haptics.tap`, plus `warning` on failure (`:121`). Each toggle also raises a toast. No row animation, and the car list pops in.
- **States:** if the engine or company is missing it closes itself (`:80`). Otherwise fine.
- **Why it reads as web:** a settings page of switches.
- **Signature moment:** switching on Company car drives a small car key or car icon onto each recipient line.
- **Performance:** `staffPerkMonthlyCost` runs again inside `toggle`. Cheap.
- **Effort:** S

### CompanyStaffRoster — `Features/Companies/CompanyStaffRoster.swift:23` — component

- **Reach:** inside `CompanyTeam`. The player scans staff, opens a worker, or lays people off.
- **Look:**
  - A search field when there are more than 12 people.
  - A "To check · n" group in caution colour.
  - "People" as `SlimWorkerRow`s. Above 8 people they are grouped by role behind `CardRowLabel` expanders (chevron, role, count, pay).
  - A "Lay off the weakest" `Menu` row with a red symbol (`:121`).
- **Motion:**
  - Role group expand: `Haptics.choose` and `Motion.animate(quickAnimation)` (`:93`), with chevron rotation (`:151`). The rows have no explicit transition.
  - Row tap: `Haptics.tap`.
  - Layoff: `Haptics.warning` (`:136`). The let-go rows just vanish on the next render.
- **States:** a "No one matches" `EmptyState` for search. A zero roster is hidden by the parent.
- **Why it reads as web:** a contacts list with a destructive menu at the bottom.
- **Signature moment:** after a layoff, the departing rows grey out and slide off one by one, and the remaining rows' mood dots flicker to caution.
- **Performance:**
  - Non-lazy `VStack`/`ForEach` for the whole roster.
  - `StaffIssue.needsAttention` builds string arrays twice per member per render (`:46-47`).
  - `engine.state.people` is looked up three times per row.
  - The Layoff `Menu` computes `layoffPreview` for up to four counts in the body (`:123`).
  - The mood map is memoised (`:34`), which is good.
- **Effort:** M

### SlimWorkerRow / StatusDot — `Features/Companies/SlimWorkerRow.swift:4`, `:45` — component

- **Reach:** roster rows.
- **Look:** a 36 pt portrait, name, role, an optional dot plus word ("Leaving", "Check", "Happy"), and the wage. Height 56.
- **Motion:** none.
- **States:** n/a.
- **Why it reads as web:** an identical row to every other list in the app.
- **Signature moment:** a mood dot that breathes slowly when someone is about to leave.
- **Performance:** none.
- **Effort:** S

### ThinPersonRow / PersonRowRule / TeamBlock / TeamHero — `Features/Companies/TeamThinRow.swift:3`, `:69`, `:73`, `:98` — component

- **Reach:** the shared building blocks of every people screen. `TeamHero` is the display-size number with a unit and context, used as the hero of six screens.
- **Look:** typography only. A caps label, then a display figure and caption.
- **Motion:** none. `TeamHero` value changes snap.
- **States:** n/a.
- **Why it reads as web:** `TeamHero` is a KPI tile. Six screens open on the same tile, so nothing distinguishes a wage from an applicant count or a licence count.
- **Signature moment:** `TeamHero` gets a rolling-digit counter whenever its value changes. That gives every people screen the same money-ticks feel.
- **Performance:** none.
- **Effort:** S

### TeamInitials / TeamBadge / PersonCard / TeamGroup / TeamCardGroup / TeamAction / CardRowLabel — `CompanyTeamRoster.swift:9-164`, `CompanyStaffRoster.swift:142` — component

- **Reach:** management rows and the slot sheet head.
- **Look:**
  - `PersonCard` is a 42 pt portrait, name or "Vacant", "role · scope", an optional note and the wage.
  - A vacant post shows a plus glyph in a circle (`:23`). It is an empty chair, drawn as a "+".
- **Motion:** `TeamAction` fires `Haptics.tap` (`:157`). Nothing else.
- **Dead code:** `TeamCardGroup` (`:133`) has no callers. `TeamInitials` uses `Theme.*` colours while its siblings use the palette `P`.
- **Signature moment:** a vacant post drawn as an empty desk chair silhouette that a portrait drops into when the post is filled.
- **Performance:** none.
- **Effort:** S

### CompanyTeamRoster (Management group) — `CompanyTeamRoster.swift:166` — component

- **Reach:** `GroupEntityManagement`. It lists the CEO and regional posts as `PersonCard`s with an "n vacant" trailing word.
- **Motion:** `Haptics.tap`, then a `.detail` centerSheet opens `TeamSlotSheet` (`:191`).
- **States:** hidden when there are no slots.
- **Performance:** `teamSlots` is computed in the body, and `TeamSlotSheet.row` does a people lookup for each slot.
- **Signature moment:** see `TeamSlotSheet`.
- **Effort:** S

### TeamSlotSheet — `CompanyTeamRoster.swift:199` — sheet

- **Reach:** the management row. Filled posts show who holds it, a budget chip and picker (for the CEO), and "Let X go…". Vacant posts show the description, "Executive search · fee", and a candidate list.
- **Look:**
  - Built from `LedgerSection`s ("Who", "Budget", "Vacant").
  - `FlatRow`s, `BudgetChip`, `BudgetPicker`.
  - A red tertiary "Let go" button.
- **Motion:** `Haptics.warning` on release (`:261`) and `Haptics.tap` when the search succeeds (`:278`). The candidates appear with no animation.
- **States:**
  - "This post no longer exists." as bare text.
  - Empty shortlist copy is present.
  - No loading state for the search. It is synchronous.
- **Why it reads as web:** an admin detail form.
- **Signature moment:** the search result deals candidate cards out like CVs onto a desk, with the fee visibly leaving.
- **Performance:** a whole-engine read through `store.engine` in the body. Fine.
- **Effort:** M

### SuccessorSection — `CompanyPeopleActions.swift:134` — component

- **Reach:** `ManagerSheet` when the manager is on notice. You find a successor, then a candidate list with `ManagerCandidateChecks`.
- **Look:** `PurposeHeader` (glyph, title, note). `ConsequenceNote` uses three glyph lines, Cost / Benefit / Risk, with **hard-coded `.system(size: 11.5)` fonts and `Theme.ivoryMuted`** (`:45`). That is off the type system. Then a `QuietButton`.
- **Motion:** `Haptics.success` or `warning` (`:168`).
- **States:** an empty list after people leave is covered.
- **Why it reads as web:** a cost/benefit/risk bullet box.
- **Signature moment:** a handover baton or key passing from the leaving manager's portrait to the chosen successor's.
- **Performance:** none.
- **Effort:** S

### CandidateHireList / CandidateHireRow — `Features/Companies/HireFlowKit.swift:214`, `:159` — component

- **Reach:** every executive, manager or vacancy search. Each row has a portrait, name, claims line, "Going rate €x a month" and a "Talk terms" secondary button.
- **Motion:** `Haptics.tap` (`:180`). It presents `HireFlowSheet` as a centerSheet (`:238`), usually stacked on an existing centerSheet.
- **States:** the empty copy is an `EmptyState` (`:230`).
- **Why it reads as web:** search results.
- **Signature moment:** the shortlist laid out as fanned CV cards. "Talk terms" lifts the card toward you and it becomes the talk page header.
- **Performance:** the `ForEach` over `Array(enumerated)` is non-lazy, but the lists are short.
- **Effort:** M

### HireWorkersView — `Features/Companies/HireWorkersView.swift:8` — screen

- **Reach:** a push from `CompanyTeam` and other places (`CompanySales`, `UsedCarYardView`, `CompanyRouteDestinations`). You pick a role, a method, post or engage, and later work the applicants.
- **Look:**
  - The `appScreen` chrome uses a company backdrop (`:81`). It is the only screen in the slice with backdrop art.
  - `TeamHero` applicant count and a running-search paragraph.
  - Role chips, a text field, the method pill.
  - A sticky primary bar with a hairline (`:146`).
- **Motion:**
  - Chips: `Haptics.choose`.
  - Applicant expand: `quickAnimation` (`:225`).
  - Ad, agency and move: `success` or `warning` (`:106`, `:172`, `:188`).
  - The sort menu uses `Haptics.choose`.
  - When an ad is posted, nothing on screen marks that it is running except a text change.
- **States:**
  - No applicants: the section simply hides. There is no "your ad is out, people will write" visual.
  - The blocked state is caution text plus "Move to bigger premises".
  - The "company not available" `EmptyState` is bare.
- **Why it reads as web:** a form with a submit bar. The ad is a fee line, not an object.
- **Signature moment:** posting the ad pins a printed job ad to a noticeboard in the hero. Each day replies arrive as envelopes that slide into an applicant tray with a count badge.
- **Performance:**
  - Sorting by wage calls `applicantAskPreview` inside the sort comparator (`:53`), which is O(n log n) engine calls. It is called again for each row (`:223`).
  - `roleSection` filters all applicants once per role (`:120`).
  - `runLines` walks the JSON ads and agencies.
  - The whole content is a non-lazy `VStack` in a `ScrollView`.
- **Effort:** L

### ApplicantRow / ApplicantTrial — `Features/Companies/HiringApplicantCard.swift:17`, `:116` — component and flow-step

- **Look:** the main tap target opens the talk. A separate 32×44 chevron expands CV, Seems, a quote, references and trial lines, plus "Pay for a trial week · €x".
- **Motion:** `Haptics.tap` on both targets, and chevron rotation ±90 (`:74`). The trial ends with `success` and a toast (`:125`).
- **States:** no "trial running" state. The trial resolves instantly.
- **Why it reads as web:** a table row with a disclosure arrow. The quote is plain caption text.
- **Dead code:** `PatienceWords` (`:8`) has no caller in the slice. The patience meter it implies is never shown.
- **Signature moment:** the CV opens as a paper card that unfolds. The trial week stamps "Trial: seen" onto it, with the observations written in by hand.
- **Performance:** none local.
- **Effort:** M

### HireOnePage / HireOnePageHost / HireFlowSheet — `Features/Companies/HireOnePage.swift:8`, `HireWorkersView.swift:258`, `HireFlowKit.swift:207` — screen, also embedded as a sheet

- **Reach:** from applicants (a push) or "Talk terms" (a sheet). This is the negotiation.
- **Look:** two stages, described in the beat list above. Ask and offer figures use `TeamHero`. The chips are `chipButton` rounded rects (`:390`), which **differ from the capsule `HireChip`** (`HireFlowKit.swift:252`) on the same page. "More terms" is a system `DisclosureGroup`. The weeks control is a system `Stepper` (`:283`).
- **Motion:**
  - Stage switch: `withAnimation(Motion.move)` with `.transition(.opacity)` (`:56`, `:137`).
  - `Haptics.choose` on chips and the slider ± buttons.
  - Hired: `Haptics.option` (`:585`), the weakest cue at the peak moment.
  - Counter: `tap`. Refused or walked away: `warning`.
  - Ended view swap: **no transition** (`:38`).
  - Slider value and hero figure: no number animation.
  - Bubbles: no entrance animation.
- **States:**
  - Hired, No deal and "no longer on the market" `EmptyState` exist.
  - Missing: the stage-1 counter display (a real bug, see above), and any patience or mood indicator.
  - `PatienceWords` is unused.
- **Why it reads as web:** a pricing form with a slider and a confirm modal. There is a `SpeechBubble`, but only the last line shows mid-talk.
- **Signature moment:** a two-sided negotiation table. Your offer and their ask are two cards that slide toward each other as the gap closes, their portrait reacts on each answer, and a deal snaps the cards together into a signed contract with a handshake haptic sequence.
- **Performance:**
  - Every body pass calls `hireDraftOptions` and `hireTermsProblem`, then `paySummary`, which calls `termsSummary` or `hireSalaryTalk`.
  - Each stage calls `hireSalaryTalk` again in its stage view and again in its actions (`:172`, `:251`, `:328`, `:344`). That is three or more engine negotiations per frame **while dragging the slider**.
  - `knownBlock` does a linear search of `applicants` (`:224`).
  - `AnyView` is wrapped in several `ForEach` loops (`:291`, `:305`, `:366`, `:492`…).
  - The promises `ForEach` uses `id: \.offset` with removal (`:305`).
- **Effort:** L

### HireChip / SpeechBubble / AskOfferCard — `HireFlowKit.swift:252`, `:120`, `:139` — component

- **Look:**
  - `HireChip`: a capsule, accent wash when on.
  - `SpeechBubble`: an uneven rounded rectangle, accent wash for your lines and surface for theirs.
  - `AskOfferCard`: a label/figure/note tile.
- **Motion:** none. The chips change state with no animation. The bubbles do not grow in.
- **Signature moment:** speech bubbles that pop in from the speaker's portrait with a typing beat before their reply.
- **Effort:** S

### WorkerProfileSheet / WorkerProfileBody / WorkerActionBar — `Features/Companies/WorkerProfileSheet.swift:12`, `:148`, `:36` — sheet

- **Reach:** a roster tap sets `store.workerPopup`, and RootView presents a centerSheet. The player reads mood, performance, promises and work notes, and acts: discuss, warn, talk, course, duty, let go.
- **Look:**
  - Hero: a 56 pt portrait, name, role and tenure, the mood word, and the wage `TeamHero`.
  - Request card. "What the pay buys" with two `ProgressLine`s, Expected and Delivers (`:234`).
  - `WorkerGrowthSection`. Promises with "Keep it now", "Ask to wait" and "Ask for 4 more weeks" tertiary buttons (`:269`).
  - Mood reasons as +/− SF Symbol bullets (`:290`), "How the work goes" text, and a "Contract and record" disclosure of `FlatRow`s.
  - All actions apart from Discuss sit in a system `Menu` behind "…" (`:62`).
- **Motion:**
  - Details disclosure: `Haptics.choose` and `quickAnimation` (`:331`).
  - The discuss swap has no transition (`:22`).
  - Warn, talk, course, duty and promises fire `tap`, `success` or `warning`, each with a toast.
  - Let go: `warning`, then the sheet dismisses (`:141`).
- **States:** "no longer works here" `EmptyState`. There is no first-week or new-hire state.
- **Why it reads as web:** an HR record page. Discipline and training are buried in an overflow menu.
- **Signature moment:** the progress bars "Expected for this pay" and "Delivers now" draw in on open. A written warning slides a yellow slip into a personnel file icon with a paper-shuffle haptic.
- **Performance:**
  - `workerProfile` and `staffProfile` are computed once in the body and again in `WorkerActionBar` (`:47`, `:160`).
  - `recommendedRoles` is called in `dutyName` and in the bar.
  - `e.promises` is called twice.
  - The whole thing is non-lazy, inside the centerSheet scroll.
- **Effort:** M

### ContractDiscussionView — `Features/Companies/ContractDiscussionView.swift:9` — sheet (embedded as a subpage)

- **Reach:** "Discuss contract" on the profile, or "Talk about pay and bonus…" in `ManagerSheet`.
- **Look:** described in the beat list. Ten blocks stacked in one scroll. The stock iOS `Stepper` and segmented `Picker` (`:185`, `:189`, `:195`, `:399`) break the look. The fallback text uses `Theme.ivoryMuted` raw (`:46`).
- **Motion:**
  - Chips: `Haptics.choose`.
  - Reply: `success`, `tap` or `warning` (`:379-387`).
  - Nothing animates: not the reply bubble, not the changing figures, not the topic switch.
  - `onChange(of: topic)` resets the editor with no transition.
- **States:**
  - "No changes yet." for history.
  - Blocked reasons are shown, and the footer button dims to 0.4 opacity.
  - No "waiting for answer" state (the answer is instant).
  - A delayed request shows risk text.
- **Broken or odd:**
  - `counterValue` returns `p.amount` on both branches (`:354`).
  - The part-way chips are never shown as selected (`:133`).
  - The footer is attached through an invisible zero-height view (`:335`).
- **Why it reads as web:** a long configuration form with a submit button and a confirm modal summarising itself as prose.
- **Signature moment:** the current contract shown as a paper sheet. Changing a term redlines that line (old struck through, new handwritten). "Put it to Ana" slides the sheet across the desk to her portrait. Her reply comes back as a bubble, and on agreement she initials the margin.
- **Performance:**
  - `contractTalk` is called four times per body.
  - `contractPreview` is called twice (`preview`, `send`) plus once more for a request.
  - `contractChoices` is called in `editor`, `currentProposal(.benefits)` and `promiseBenefits` (twice).
  - `employmentContract` and `contractHistory` are called each pass.
- **Effort:** L

### ManagerSheet — `Features/Companies/ManagerSheet.swift:9` — sheet

- **Reach:** `CompanyManagement`, `GroupHome` and `CompanySetupScreen`. With a manager: a `PersonCard`, notice and successor, and Orders/Results tabs. Without one: hire through executive search, or a `LevelLockCard`.
- **Look:**
  - Orders: hairline rows of title, value and detail, with direction `SegmentedPill`, `BudgetPicker`, "Staffing plan…", "Talk about pay…" and Replace.
  - Results: bullet text, then a `managerVoiceCard` in **system `.caption`, `.subheadline` and `.secondary` styles** (`:231-235`), which bypasses the design system. Then a `RateBar` and a 4-column `FigureCard`.
- **Motion:**
  - The subpage buttons fire `Haptics.tap` and swap with **no transition** (`:22-44`).
  - The Orders/Results tab switch has no animation.
  - Dismiss or vote: `warning`. Search: `tap`.
  - Some `store.show` branches have no haptic (`:191-192`).
- **States:** the lock card, "no longer exists" text, and empty digest copy (`:214`).
- **Why it reads as web:** a settings page with a tabbed report.
- **Signature moment:** "What they did this week" written as a handwritten memo from the manager, with their portrait, that slides up like a note pinned to the card.
- **Performance:**
  - `managerQuality` is called twice in the same line (`:238`).
  - `inbox.last(where:)` scans the whole inbox every render (`:203`).
  - `tradeInfo` is called in both `manage` and `performance`.
- **Effort:** M

### StaffingPlanView — `Features/Companies/StaffingPlanView.swift:6` — flow-step (ManagerSheet subpage)

- **Reach:** "Staffing plan…". The player sets the target headcount per role with a `StepperPill`.
- **Look:**
  - Rows of role, "3 in · 1 open for 2 weeks", the aim number and a stepper.
  - "Back to the usual" and "Every store…" tertiary buttons.
  - The title "Headcount" does not match the button name "Staffing plan…".
- **Motion:** no haptic on a successful step, only `warning` on failure (`:95`). The aim number snaps. Chain confirm has no haptic.
- **States:** "no posts to plan" text.
- **Why it reads as web:** a quantity editor.
- **Signature moment:** each role row shows a row of seat pips. Raising the aim adds an outlined empty seat, and filled seats show faces.
- **Performance:** `staffingPlan` is called once. Fine.
- **Effort:** S

### ExecutivePosts — `Features/Companies/ExecutivePosts.swift:8` — component

- **Reach:** `GroupHome` and `ChainView`. The group MD, chain CEO, chain manager and regional posts, with budget, reward, let-go, search and add-regional actions.
- **Look:**
  - Rows: a 36 pt portrait or a vacant plus, name, "title · scope", "Employed by…", and the wage.
  - The action HStack has a blanket `TertiaryButtonStyle` (`:110`).
  - The "Add a regional manager…" `Menu` has hard-coded `.system(size: 12.5)` and `Theme.gold` (`:147`).
  - The group-limit `Menu` is styled with `textStyle` (`:60`).
- **Motion:** `Haptics.tap` on search success and `warning` on let go. **No haptic on search failure** (`:120`, `:159`).
- **Broken or odd:**
  - The search **charges the fee with no `PendingAction`** (`:119`), unlike every other search.
  - One shared `candidates` array means searching a second post discards the first shortlist.
  - `@State regionCity` is declared mid-struct (`:155`).
- **States:** an empty shortlist is covered by `CandidateHireList`.
- **Why it reads as web:** an org list with inline admin buttons.
- **Signature moment:** a small org tree with gold connectors (`OrgMotion.orgConnector` already exists) that draws a line to a newly seated executive.
- **Performance:**
  - `posts` is a computed property scanning `state.rest["chains"]`, `regionalManagers` and all companies on every render.
  - `cityLabel` scans the companies per city.
  - `addRegional` rescans the companies.
- **Effort:** M

### OpenPostRow — `Features/Companies/OpenPostRow.swift:8` — component

- **Reach:** `GroupEntityManagement`'s vacancy list.
- **Look:** title and detail, an `AcctPill` "Needed now" or "Open", the hirer line, then "Find candidates · €fee…" or the list.
- **Motion:** `Haptics.tap`, then `success` or `warning`.
- **States:** fine.
- **Why it reads as web:** a job-board row.
- **Signature moment:** "Needed now" posts pulse a red edge (`orgEdge` exists) until filled.
- **Performance:** `vacancyRoute` and `vacancyHirerLine` run per render.
- **Effort:** S

### CompanyContracts (Volume contracts) — `Features/Companies/CompanyContracts.swift:8` — tab section

- **Reach:** `CompanyCustomers`. A summary card, the running contracts, booked orders, and a "Tenders" row that pushes a `SettingsPage`.
- **Look:**
  - A hero card "Promised each week 4.2 units" in `.hero(30)`, a capacity `RateBar` and a `StatStrip`.
  - A Swift Charts Gantt of terms with a dashed "now" rule (`:105`). This is the only data art in the slice.
  - Each contract is a `Card` with `IconCircle`, worth, end date, a warnings chip and an expandable detail grid.
  - It uses the **legacy `Theme.ivory`, `Theme.gold` and `ivoryDim` palette** where its siblings use `P`.
- **Motion:**
  - Expand: `quickAnimation` and `Haptics.choose` (`:158`, `:234`).
  - End contract: an inline two-step with no `PendingAction`, then `warning`.
  - Bid: `PendingAction`, then `success` or `warning`.
  - The chart does not animate in.
- **States:** "None yet. Offers… arrive in the Inbox." caption.
- **Why it reads as web:** the cards and a chart widget look like a SaaS billing page.
- **Signature moment:** each contract as a delivery lane. Weekly units roll along it like crates, and a missed week drops a red warning flag on the lane.
- **Performance:**
  - `volumeContracts` is called three times per body.
  - `contractDetail` is called once per contract in `summary` and again in `contractCard`.
  - `openVolumeTenders` is evaluated twice: in the body and in `navigationDestination`.
- **Effort:** M

### CompanyProjects / JobList / DevelopmentList — `Features/Companies/CompanyProjects.swift:7`, `:29`, `:227` — tab

- **Reach:** `CompanySectionScreen` for project trades. Jobs or bookings, tenders, developments.
- **Look:**
  - `MoreHeader` glyph and blurb, a `FigureStrip` card, `EntityCard` job rows with `RateBar` progress.
  - A tender expander with `SectionTabs` price, a gold toggle and `TinyButtonStyle` buttons.
  - Developments: a start panel, rows with a sold `RateBar` and −10% / Standard / +10% tiny buttons.
- **Motion:**
  - Job progress and sold bars animate with `.animation(quickAnimation, value:)` (`:103`, `:362`). These are the only value-driven animations in the slice.
  - Expanders use `quickAnimation`.
- **Broken or odd:**
  - "Send the bid" **spends the bid fee with no confirmation** (`:204`), unlike `CompanyContracts` and `ProjectsBidsTab`.
  - The manager-bids toggle and the price buttons ignore `store.act` results (`:123`, `:371`).
- **States:** "does not take projects" text. Job and tender empty states are caption cards. Developments use `InfoLine`.
- **Why it reads as web:** a project-management dashboard.
- **Signature moment:** a development shown as a building whose floors rise as build weeks pass and whose windows light up as units sell.
- **Performance:** lists are non-lazy. Short.
- **Effort:** L

### GroupProjectsTab / ProjectsActiveSection / ActiveVentureCard / ProjectsBidsTab / ProjectsFinishedTab — `Features/Companies/ProjectsTabs.swift:374`, `:137`, `:103`, `:207`, `:320` — tab

- **Reach:** the group-level Projects tab in `GroupHome`. Active / Bids / Done `SegmentedPill`.
- **Look:**
  - Active cards are `glassSurface(raised:)` (`:131`), with `IconCircle`, title, `AcctPill` status, a `ProgressLine` and three figures.
  - Bids: tender rows with `ProjectFigures`, Details and "Place a bid" buttons, and a bid panel with `SegmentedChoice` and an accent toggle.
  - Done: plain rows with profit in colour, and tender `AcctPill`s.
- **Motion:** the bid panel expands with `quickAnimation` (`:259`). The pill switch has no transition. Bid and withdraw use `tap`, `success` or `warning`. `NavigationLink` push to the detail.
- **States:** an `EmptyState` with message on each part.
- **Why it reads as web:** a three-tab project tracker.
- **Signature moment:** see `ProjectTimelineDetail`.
- **Performance:**
  - `ProjectBoardRows.active(engine, store)` is **not memoised** and runs `projectTimelines()` every render (`:394`), even though `rows` is memoised.
  - The Finished `ForEach` uses `id: \.offset`.
- **Effort:** M

### ProjectTimelineDetail — `Features/Companies/ProjectTimelineViews.swift:21` — screen

- **Reach:** a push from an Active card or tender "Details".
- **Look:**
  - `KeyFigures`, a progress `RateBar`, and "What is in the way".
  - A Milestones list with SF Symbols (`checkmark.circle.fill`, `circle.dotted`, `circle`) in `Theme.gold`, using hard-coded `.system(size: 13.5)` (`:84-87`).
  - "If it runs late".
- **Motion:** none.
- **States:** "finished or decided" fallback text in raw `Theme.ivoryMuted` (`:57`).
- **Why it reads as web:** a ticket detail page.
- **Signature moment:** the milestones as a vertical track. A token sits at the current stage, and completed stages fill with a gold line drawn in on appear.
- **Performance:** `projectTimelines()` builds all timelines to find one by id, every render (`:26`).
- **Effort:** M

### CompanyLicences / DocumentSignSheet / SignPopup / SignaturePad — `DocumentSignSheet.swift:63`, `:29`, `PaperSignSheet.swift:6`, `DocumentSignSheet.swift:7` — screen section, sheet, overlay, component

- **Reach:** described in flow 3 above.
- **Look:** the licence list is hairline rows. The sign popup is a settings-style `PopupSection`, a checkbox and a **white paper signature box with navy ink**. That box is the one tactile, game-like object in the slice.
- **Motion:** `Haptics.tap` to open, `choose` on the checkbox, `success` or `warning` on send (`:55`). The ink appears live as you draw. Nothing celebrates sending.
- **States:**
  - The status words include "Under review · answer in week n". That contradicts "approved as soon as you send it" (`:94` vs `:110`). Either the copy or the state is stale.
  - No empty art.
- **Broken or odd:**
  - Strokes start only when `translation == .zero` (`:23`). If the first `onChanged` event of a new touch has a non-zero translation, it joins the previous stroke with a straight line. There is no `onEnded` to close a stroke.
  - The file is `PaperSignSheet.swift` but the type is `SignPopup`.
- **Why it reads as web:** a terms-and-conditions checkbox modal.
- **Signature moment:** after "Sign and send" the paper with your actual signature folds into an envelope. An authority stamp ("APPROVED") thumps down with a rigid haptic, and the licence row flips to "Held" with the stamp mark.
- **Performance:** the `Canvas` redraws every stroke on each point. Fine at this scale. `form` is recomputed on each access (twice per body).
- **Effort:** M

### OrgMotion — `Design/OrgMotion.swift:3` — component (motion kit)

- **What it is:** `orgRow` and `orgNode` transitions, `orgArrivals` (a fresh-ID flash), `orgEdge` (a stroke flash), `orgConnector` (a trimmed elbow line draw) and `orgPin`.
- **Used by:** only `ChainView` and `CompanyManagement`. **None of the people screens in this slice use it.**
- **Odd:** the `OrgMotion` timing helpers are used only through the modifiers in the same file. `DispatchQueue.asyncAfter` resets are not cancelled, so repeated triggers stack.
- **Gap:** this is the closest thing to a bespoke people-motion vocabulary and is the natural seed for hire and seat animations.
- **Effort:** S to extend

---

## Cross-cutting

1. **One grammar everywhere.** Every screen uses caps label, `TeamHero` display number, hairline rows, `FlatRow` label/value, chips, then a `PendingAction` text dialog and a `store.show` toast. Because the confirm dialog is generic, hiring a person, ending a contract and buying a course all feel identical.
2. **No motion vocabulary for people.** The only animations are chevron rotation, `quickAnimation` expand/collapse, one crossfade (`HireOnePage.swift:137`) and two value-driven `RateBar`s (`CompanyProjects.swift:103`, `:362`).
   - Subpage swaps in `WorkerProfileSheet:22`, `ManagerSheet:22` and `HireOnePage:38` have no transition at all.
   - No number in the slice animates.
   - `OrgMotion` exists but is unused here.
3. **Haptics are flat.** `tap`, `choose`, `success` and `warning` everywhere. Hiring fires `option`, a selection tick (`HireOnePage.swift:585`). No custom patterns: handshake, stamp, payment.
   - Some failure paths have no haptic: `ExecutivePosts:120`, `ManagerSheet:191`, `StaffingPlanView` chain confirm.
   - No sound in the slice.
4. **People have no presence.**
   - Portraits are 36–56 pt `ThumbnailView` circles.
   - Mood is a coloured word.
   - Replies are one `SpeechBubble` with no entrance.
   - Nobody reacts to an offer, a raise or a dismissal.
5. **Three tender UIs.** All three bid on the same engine tender.

   | Screen | Price control | Toggle tint | Button | Confirmation |
   |---|---|---|---|---|
   | `CompanyContracts.swift:291` | `SegmentedPill` | gold | `QuietButton` | yes |
   | `CompanyProjects.swift:200` | `SectionTabs` | gold | `TinyButtonStyle` | **no** |
   | `ProjectsTabs.swift:272` | `SegmentedChoice` | accent | `PrimaryButtonStyle` | yes |

6. **Fee charged without confirmation:** the `ExecutivePosts` search (`:119`) and the `CompanyProjects` bid (`:204`). Every other spend is confirmed.
7. **Mixed styling systems.**
   - Palette: the legacy `Theme.ivory`, `gold` and `ivoryDim` in `CompanyContracts`, `CompanyProjects`, `ProjectTimelineViews` and `ExecutivePosts`, against the palette `P` in the hire and worker files.
   - Raw system fonts: `ManagerSheet.swift:231-235`, `CompanyPeopleActions.swift:45`, `ExecutivePosts.swift:147`, `ProjectTimelineViews.swift:84-87`.
   - Stock iOS controls: `Stepper` (`HireOnePage:283`, `ContractDiscussionView:185,195,399`), segmented `Picker` (`ContractDiscussionView:189`), `DisclosureGroup` (`HireOnePage:472`), `Toggle` (`CompanyContracts:292`, `CompanyProjects:201,313`, `ProjectsTabs:273`), and system `Menu`s.
   - Two chip shapes on one page: the `HireChip` capsule and the `chipButton` rounded rect (`HireOnePage`).
8. **Sheet stacking and engine reads in body.**
   - Hiring from a search opens a centerSheet on top of a centerSheet (`HireFlowKit.swift:238`).
   - Heavy engine calls run in `body` repeatedly per frame: `hireSalaryTalk` is called three or more times while the offer slider drags, `contractPreview`/`contractTalk` four times, `applicantAskPreview` inside a sort comparator, and `projectTimelines()` unmemoised.
   - All lists are non-lazy `VStack`/`ForEach`.
   - Dead or no-op code: `TeamCardGroup`, `PatienceWords`, and the no-op `counterValue`.
