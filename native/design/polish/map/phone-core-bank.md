# Map: phone-core-bank

Paths are relative to `native/App/Ledger`. Read in full: the 28 slice files, plus the shared pieces they rely on (`Design/AppLaunchSplash.swift`, `Design/OutsidePalettes.swift`, `Design/NewLook.swift` AppIconTile/AppHeader/AppScreen/RedBubble, `Design/Motion.swift`, `Design/SegmentPager.swift`, `Design/MotionFinance.swift` MoneyTravel, `Features/Root/CompanyRouteDestinations.swift`).

## Overview

The phone is a flat 4-column grid of flat-colour icon tiles under a large serif clock, on a near-black radial gradient. Tapping an icon does a plain NavigationStack push. A 0.5 s splash card covers the start of the push, and then the app's own chrome takes over. Only two apps in this slice have a brand of their own. **News** is a cream newsprint page with a masthead, a red rule and serif headlines. **Bank** puts a forest-green header band over a cream "accounting" page. Desk, Rankings, Reviews, Activity, Expand-abroad and the bank's transaction detail all use the same `.appScreen` template: a dark game palette, a frosted header with a round back chevron, then cards (`CardSection`, `Card`, `LedgerRow`, `FlatRow`, `SharpTable`). Content is mostly label/value rows, prose notes and system controls (`Menu`, `Stepper`, `DisclosureGroup`, `TextField`, sliders). It reads as a well-typeset finance web app.

Motion is thin and generic:
- presses fade to 0.6 opacity (`PressableStyle`, `Design/Motion.swift:44`)
- money values roll with `.numericText` (`moneyFlash`)
- sub-tabs page sideways (`SegmentPager`)
- the loan approval flies one generic chip (`moneyTravel`)

Nothing in the slice is bespoke to banking, news, weather, ranks or reviews. There is no sound anywhere in the slice.

### How an app opens from the phone home

1. `AppIcon` button (`Features/Phone/PhoneAppScreen.swift:23`). The press dims to 0.6 opacity for 0.12 s and fires `Haptics.tap()` (`PhoneHome.swift:36`). A locked app fires `Haptics.warning()` and a "locked" toast instead (`PhoneHome.swift:33-34`, `Core/GameStore.swift:682`).
2. `path.append(.app(app))` (`PhoneHome.swift:37`) pushes `NavRoute.app` through `companyRouteDestinations()` to `PhoneAppScreen` (`Features/Root/CompanyRouteDestinations.swift:33`).
3. **The zoom transition is dead.** The icon is a `zoomSource(.app(app))` (`PhoneAppScreen.swift:25`) and the destination has `.zoomDestination`, but both are gated on `ZoomSwitch.on`, which reads `UserDefaults "ledger.zoomOn"` (`CompanyRouteDestinations.swift:75-77`). Nothing sets that key. Every player gets the default UIKit slide-from-right push.
4. `AppLaunchSplash` (`Design/AppLaunchSplash.swift`) overlays the content:
   - a top-to-bottom gradient: the palette's `ground` to `ground2`, or the icon tint at 30% to `#0B0C0D`
   - a 128 pt icon that scales from 0.86 to 1 over 0.22 s ease-in-out
   - a 30 pt serif title
   - after 0.5 s it fades out over 0.22 s, and a tap skips it

   So the player sees a slide, a still card that swells slightly, and a cross-fade. The splash also slides in with the push, so it does not feel like the icon "opening". Profile skips the splash (`PhoneAppScreen.swift:48`).
5. First visit only: `appFirstOpenHelp` (`PhoneAppHelp.swift:22`) polls up to 12 times at 0.7 s and then opens a "What this app does" centre sheet with one paragraph.
6. Chrome after the splash:
   - **Bank**: own header in a `safeAreaInset`, forest band (`BankApp.swift:46-54`)
   - **News**: `outsideScreen(.news)`, nav bar hidden, light status bar, its own `OutsideBack` inline in the masthead (`NewsView.swift:34,48`)
   - **Desk / Settings**: `.appScreen(title:subtitle:)` added in `PhoneAppContent` (`PhoneAppScreen.swift:100,104`)
   - **Rankings / Reviews**: `.appScreen` inside their own app view (`RankingsApp.swift:15`, `CompetitionApp.swift:14`)
7. Back: the edge swipe (`swipeBackEnabled`) or the round chevron. Both are a default pop with no reverse splash.

### Brand identity vs shared template

| App | Palette | Splash | Header | Distinct art |
|---|---|---|---|---|
| Bank | `.bank` = `.accounting` (cream page, `OutsidePalettes.swift:69-76`). Header swapped to `.forest` (`BankApp.swift:51-53`, and again in `NewLook.swift:405,417`) | `.forest` (dark green card, gold glyph) | AppHeader "Bank", no subtitle, "Back to Phone" | none: no card art, no logo |
| News | `.news` newsprint (`OutsidePalettes.swift:48`) | newsprint card | masthead: paper name, red 1.5 pt rule, date and weather line | serif type and kickers only |
| Desk | game (dark) | tint gradient + flat tile | generic appScreen | notebook glyph tinted by cover colour |
| Rankings | game | tint gradient | generic appScreen | player avatars |
| Reviews | game | tint gradient | generic appScreen | unicode stars |

The Bank splash is dark forest but the page it reveals is cream. The splash to page cross-fade jumps from dark to light. Every icon tile is the same flat gradient with a white line glyph. `AppIconTile` takes the `flatTile` branch whenever a tint is passed and the picture name starts with `phoneicon.` (`NewLook.swift:273-274`), and `AppIcon` always passes both. Any painted `phoneicon.*` art is therefore never drawn on the launcher or in the splash.

---

## Surfaces

### PhoneHome — `Features/Phone/PhoneHome.swift:6` — screen
- **Reach / do**: the Phone root tab. Open apps, long-press and drag to reorder, see badges.
- **Looks**:
  - `FixedScreen`, at most 560 wide
  - a 52 pt serif ivory **real-world** clock (`TimelineView(.everyMinute)`, :71) over a caption with the **game** date (:79-85). Two different "nows" are stacked together.
  - a flat `LazyVGrid` of 4 columns (:29). `PhoneSection` (`PhoneApps.swift:95`) groups the apps into Money/Market/Shops/… but the grid ignores it: no section labels, no dock, no pages.
  - backdrop: a radial gradient from `#1B1C1F` to the page colour (`PhoneAppScreen.swift:6-11`), with no wallpaper
- **Motion / feedback**:
  - `Haptics.tap()` :36; `Haptics.warning()` :33
  - reorder: `withAnimation(Motion.quick)` :45 + `Haptics.tap()` :46
  - system drag lift (`.draggable` :42)
  - clock minute change: none
  - entry animation: none
- **States**:
  - locked: icon at 35% opacity, the label replaced by "Unlocks at level N" in 2 lines (`PhoneAppScreen.swift:25-26`). Tapping shows a toast.
  - hidden: admin only
  - no-engine: empty date line, all apps open (`gateState` :65)
  - first-time: coach anchors (:40-41,52)
  - no empty or loading state needed
- **Why it reads web**: a uniform tile grid with no depth, no dock, no wallpaper, no icon art. A press is an opacity fade with no squash. Locked apps are just faded text labels.
- **Signature moment**: waking the phone. Icons settle in a quick stagger from the clock outward. A new badge pops with a spring and a soft tick. The tapped tile grows into the app's ground colour (turn the zoom on).
- **Perf**:
  - `gateState(app)` runs `launcherState` on every icon up to 3 times per render (`ordered` filter :13, `lockText` twice :31-32)
  - each call also reads `store.phoneBadges` (:66) and `store.deskWaitingNow`, which calls `engine.deskWaiting` (`DeskApp.swift:11`) per icon
  - `PhoneLayout.move` re-reads UserDefaults (:107)
- **Effort**: M

### AppIcon — `Features/Phone/PhoneAppScreen.swift:14` — component
- **Looks**: a 62 pt flat gradient tile with a white glyph, a 0.5 pt white rim and a caption label. Badge: `RedBubble`. Desk shows a 10 pt accent dot instead.
- **Motion**:
  - `PressableStyle` opacity
  - `.animation(Motion.quick, value: lock)` :28 when the lock state flips
  - `RedBubble` bounces to 1.1 when its count rises (`NewLook.swift:234-242`)
- **States**: locked (35% opacity, lock text), badge "9+", quiet dot. No "new app unlocked" state on the tile itself.
- **Why web**: the press has no scale and no shadow. It looks like a flat favicon.
- **Signature**: on unlock, the tile un-greys with a light sweep across the glass and a padlock glyph that drops away.
- **Perf**: fine.
- **Effort**: S

### PhoneAppScreen + AppLaunchSplash — `Features/Phone/PhoneAppScreen.swift:43`, `Design/AppLaunchSplash.swift:3` — flow-step / overlay
- **Reach**: every app open except Profile.
- **Looks**: a full-screen gradient with a 128 pt icon and a serif name (see Overview).
- **Motion**:
  - scale 0.86 to 1 over 0.22 s (`AppLaunchSplash.swift:23,35`)
  - fade out after 0.5 s (:36-37,62), tap to skip (:29)
  - `markSeen` on appear and on day change (`PhoneAppScreen.swift:58-59`)
  - zoom push disabled (see Overview)
- **States**:
  - `-showcase` launch arg skips it (:12)
  - Reduce Motion: no scale
  - it reappears on **every** open, not only the first
- **Why web**: it feels like a loading interstitial in front of a page push, not an app opening.
- **Signature**: one continuous move. The icon tile grows from its grid slot into the app's header band. For Bank the band is the forest strip and the balance lands in it. The splash card goes.
- **Perf**: an overlay is built over a fully built app on each push, so the app's heavy body runs under the splash.
- **Effort**: M

### AppFirstOpenHelp — `Features/Phone/PhoneAppHelp.swift:22` — popup
- **Looks**: a `centerSheet` titled "What this app does", with the app name in headline style and one body paragraph (:29-35). Copy for 11 apps (:4-19).
- **Motion**: whatever `centerSheet` does. Nothing app-specific. It polls with `Task.sleep` (:38-39).
- **States**: shown once per app, skipped when a coach tour covers the app.
- **Why web**: a modal help paragraph.
- **Signature**: the app's mascot or clerk (bank teller, newspaper editor) leans in with a speech bubble anchored to the header.
- **Effort**: S

### BankApp (shell) — `Features/Phone/BankApp.swift:30` — screen
- **Reach**: the Bank icon, or `store.appRequest` deep links (`take()` :64-68 sets the tab and a pending loan amount).
- **Looks**:
  - `ReturnLine` + `AppHeader("Bank", backLabel: "Back to Phone")` in a forest-green inset band (:46-54) over a cream `ledgerBackground`
  - `ReturnLine(tab: .company)` (:48) only renders at `depth(tab)==0` (`NewLook.swift:432`), so it probably never shows inside the pushed phone stack
- **Motion**: none of its own.
- **States**: none. It delegates to BankAccountScreen.
- **Why web**: a coloured nav bar over a cream content area. No bank name, logo, vault or card.
- **Signature**: a bank name and crest in the band, with the balance printed as if stamped in a passbook.
- **Effort**: M (palette juggling is duplicated with `NewLook.swift:405,417`)

### BankAccountScreen — `Features/Phone/BankAccountView.swift:7` — screen with 2 tabs
- **Looks**:
  - a display-size `Figure("Balance")` (:19), turning red when negative
  - `SegmentedPill` Loans | Statements (:20)
  - `SegmentPager` of two `ScrollScreen`s (:26-35)
  - Statements also gets a "Giving back" `CardRow` (:50-56) that pushes `GivingView`
- **Motion**:
  - balance `moneyFlash` (numeric roll, 0.6 s ease-out) via `live:` (:19, `Design/SystemKit.swift:144`)
  - tab pager slide (`SegmentPager.swift:35`)
  - no haptic on tab change
- **States**: closed account → bare `EmptyState("This account is closed.")` (:41). There is no "first deposit" state.
- **Why web**: a big number, a segmented control, then cards.
- **Signature**: when money moves while the page is open, the balance rolls and a slip of the matching transaction slides up under it like a teller-printed line.
- **Perf**: `e.bankAccount(id)` runs on each body. `clearLoanDot` loops `markItemSeen` on appear and on tab change (:45-48).
- **Effort**: M

### BankLoansTab / BankAccountLoans — `Features/Phone/BankView.swift:7`, `:52` — tab
- **Reach / do**: the Loans tab. Apply for a loan, see what you owe, open a loan.
- **Looks**:
  - an "Apply for a loan" `CardRow` (:42-49)
  - a "You owe" card: a 2-column `KeyFigures` (owed, credit word + bank rate) and a red triangle `Label` for missed instalments (:73)
  - a "Your loans" card of rows: name, rate · monthly · months left, "% repaid · interest to come", balance right with a chevron (:95-117)
- **Motion**:
  - apply `Haptics.tap()` :44
  - row balance `moneyFlash` :111
  - loan row tap: no haptic (:89)
  - opens `centerSheet` (apply: `.tallBleed`, :22; detail: :80)
- **States**:
  - empty: `EmptyState("You owe nothing.")` with a check (:86)
  - `.investments` account → `EmptyView` (:38), a dead branch since only `.personal` is shown
  - the `loans:` parameter is unused (:11)
- **Why web**: three lines of grey caption per loan. The "% repaid" is only text here, while the detail sheet has a bar.
- **Signature**: each loan as a promissory note with a repaid bar that fills like ink. A missed instalment gets a red rubber stamp that thumps on with a heavy haptic.
- **Perf**: `e.loanPayoff(loanID:)` per row (:97). Fine for small counts.
- **Effort**: M

### LoanDetailSheet — `Features/Phone/BankLoanDetail.swift:8` — sheet
- **Reach**: tap a loan row.
- **Looks**:
  - `LoanSummaryPanel`: name, display balance, "left to pay of X", a 6 pt capsule progress bar, "% repaid" (:212-236)
  - `PopupSection` of 7-9 `FlatRow`s (:55-70)
  - a "View schedule" `PopupOptionButton` that reveals a `SharpTable` of every payment (:125-142)
  - personal guarantee negotiation: a system `Stepper` for the extra margin, a counter-offer line and an "Ask the bank" button (:166-178)
  - footer: pay instalment / pay off early / pay back part (:72-82)
- **Motion**:
  - balance `moneyFlash` :222
  - bar `.animation(Motion.fill)` :228
  - schedule toggle `Motion.quickAnimation` :88
  - haptics: success/warning :111,115; guarantee replies success/tap/warning :189-203
  - every action goes through the `confirmAction` alert (:29)
- **States**: paid off → bare `Text("This loan is paid off.")` (:26). The empty schedule has an EmptyState (:131). The guarantee "unavailable" text is a risk line.
- **Why web**:
  - a spec-sheet table and a Stepper bargaining over "0.1%"
  - the bank's answer arrives as one line of text (`talk`, :157-159)
  - no banker, no negotiation beat
- **Signature**: paying off early stamps the note "PAID IN FULL", tears it along a perforation, and the balance drops to zero with a roll. The guarantee talk becomes a back-and-forth across a desk with the banker's counter sliding in.
- **Perf**: `record(e,l)` → `e.loanRecords` runs twice per body (:23, :85). The schedule table is not lazy (60+ rows on long terms). `GeometryReader` only in the single bar.
- **Effort**: M

### RepayLoanSheet — `Features/Phone/BankView.swift:120` — sheet
- **Reach**: LoanDetailSheet → "Pay back part" (`BankLoanDetail.swift:30,121-123`).
- **Looks**:
  - a caps name and a 34 pt hero balance
  - three compact secondary buttons: One instalment / Half / All (:144-146)
  - an `AmountField`
  - a 3-column KeyFigures: pay now / left after / available, red if short (:149-153)
  - a gold button
- **Motion**: success/warning haptics :156,159 + toast. No figure animation as the amount changes.
- **States**: paid-off fallback text (:163). It has a redundant nested `Group { Group {} }` (:130-131).
- **Why web**: a payment form.
- **Signature**: as the amount moves, "Left after" ticks down and coins slide visibly from Available into the loan. On pay, the bar fills.
- **Effort**: S

### BankLoanApplyFlow — `Features/Phone/BankLoanApply.swift:6` — flow (3 steps)
- **Reach**: "Apply for a loan", or a deep link with a prefill (`BankView.swift:28-33`).
- **Looks**:
  - its own `AppHeader` with a back chevron **and** a "Done" button (:34-36), with `StepDots` and labels under it (:137-156)
  - Step 1 Offer: an ivory panel "Maximum approved amount" in hero type, then a `FlatRow` spec list (:201-225), CONDITIONS prose and a "Choose an amount" quiet button. Refused: a caution-tinted box (:177-188).
  - Step 2 Choose: an ivory panel with a hero amount, a `LedgerSlider`, min/max captions and 25/50/75/Max outline chips (:311-357); a term slider with a boxed number (:267-288); payout `ChoiceCard`s; a 3-cell StatStrip; "Continue" `PrimaryAction`
  - Step 3 Confirm: the approved banner (:503-511), two receipt-style cards of lines (:526-551), a refusal box, an underlined "View repayment schedule" link (:562-570), the `LoanAgreeBox` checkbox, a system `DisclosureGroup("More options")` hiding a papers form (name `TextField`, income-proof and company-papers `ChoiceCard` lists, clause text) (:359-438, :490-494), and "Take the loan"
- **Motion**:
  - back step `Motion.animate(quickAnimation)` :78, but **forward steps cut** (`step = 2` :101, `step = 3` :86 with no animation)
  - chips and agree `Haptics.choose()` :346,445, schedule toggle :563
  - final `confirmAction` alert with a 3-sentence prose message (:108-115)
  - approval: `Haptics.option()` (a selection tick, the weakest haptic, for the biggest bank moment) :124, a toast :127, and a `MoneyBurst` chip flown via `moneyTravel` :128,51
  - refusal: `Haptics.warning()`
- **States**:
  - refused-at-offer
  - refused-at-apply (opens More options, :494)
  - approved (the Done button replaces the CTA)
  - "The bank could not be reached" (:132)
  - no loading needed
  - the papers step is buried in a disclosure, so first-timers never see the "your papers" fiction
- **Why web**:
  - a checkout funnel: step dots, sliders, checkbox "I agree", a disclosure triangle, an underlined link, a modal confirm
  - two back affordances plus Done
- **Signature**: the bank officer's decision. The application sheet slides across a desk, there is a beat, then an "APPROVED" stamp thumps down with a heavy impact. A banded bundle of notes drops into the balance and the balance rolls up.
- **Perf**: `loanAssessment` and `loanApplicationQuote` are recomputed on every body, so on every slider tick (:31-32). `loanAgreement` is rebuilt on each step-3 body (:89). The schedule table is not lazy.
- **Effort**: L

### BankStatementsTab — `Features/Phone/BankStatementsTab.swift:8` — tab
- **Looks**:
  - `SegmentedPill` week/month/… (:24)
  - a statement card: "‹ Earlier" / "Later ›" text buttons (:42-48), a 4-cell StatStrip (opening, in, out, closing), up to 60 `BankTransactionRow`s with hairlines and a "latest 60 of N" caption (:58-62)
  - a "Where the money goes" card: a month/year `SegmentedChoice`, a 132 pt Swift Charts donut with the total in the centre, a 6-row legend and a full `FlatRow` list (:69-116)
- **Motion**: `Haptics.choose()` on Earlier/Later (:43,46). No transition between periods: the numbers swap in place. The donut does not animate. `BankTransactionRow` has no `moneyFlash`.
- **States**:
  - no closed period → a prose card (:29-32)
  - empty lines (:55-57)
  - no costs (:77)
- **Why web**: a report table with a donut chart, like a banking web portal.
- **Signature**: flicking Earlier/Later feeds a printed statement slip out of a slot. The old slip slides off and the new one prints line by line. The donut sectors sweep in clockwise.
- **Perf**: `e.reports(kind)`, `e.bankStatement` and `e.financeOverview()` all run on every body (:20,26,71). `ForEach` of 60 rows is not lazy, inside a ScrollScreen. The palette array is rebuilt per access (:67). Legend `ForEach id: \.offset` (:102).
- **Effort**: M

### BankTransactionRow — `Features/Phone/BankAccountView.swift:59` — component
- A compact `LedgerRow`: label, date, signed amount in gain or loss colour. No category glyph, although `BankTxGlyphs` exists (`BankTransactions.swift:6`). S.

### BankTransactionDetailScreen — `Features/Phone/BankTransactions.swift:27` — screen
- **Reach**: company supplier records (`Features/Companies/CompanySupplierRecords.swift:130`), not the Bank app itself.
- **Looks**: `.appScreen("Transaction", co.name)`. An `AcctPanel` header (category icon circle, label, category · date, `ArrowAmount`), a `FlatRow` field list, a "Note" multi-line `TextField` with a "Save note" secondary button, and a linked-record row (:114-125).
- **Motion**: success/warning haptics + toast on save (:106-110).
- **States**: folded or missing transaction → `AcctNotice` (:46-47). There is no unsaved-changes cue.
- **Why web**: a form-detail page.
- **Signature**: shown as a receipt with a torn, perforated bottom edge. A saved note appears as handwriting in the margin.
- **Effort**: S

### PlanStatement — `Features/Phone/PlanStatement.swift:8` — component (new company set-up)
- **Reach**: new company flows (`NewCompanySetupView.swift:67`, `NewCompanyStart.swift:50`).
- **Looks**: two `SharpTable`s (cost groups with subtotal rows; you have / set aside / left), an opening-stock `SegmentedPill` card, a caution `NoteCard` on shortfall, `QuietButton` fixes, and a "Cheaper ways to start" card (:83-94). It uses `Theme.*` directly, not the palette (:54,64,74).
- **Motion**: none. Choices change the numbers instantly.
- **States**: shortfall, custom put-in, alternatives. No empty state.
- **Why web**: a spreadsheet.
- **Signature**: an itemised receipt that tallies as the choices change. Lines slide in, the total rolls, and "Left in your account" glows red or green as it crosses the reserve line.
- **Effort**: M

### ActivityView — `Features/Phone/ActivityView.swift:5` — screen
- **Reach**: Stats → "Where the money went" (`Features/Stats/StatsApp.swift:107`).
- **Looks**:
  - a search field
  - two horizontal chip rows (accounts, kinds) as ink-filled capsules (:141-158)
  - a 3-cell summary card
  - a `LazyVStack` feed grouped by day with figure-style date headers and `LedgerRow`s with arrow glyphs (:193-220)
  - a caption on retention
- **Motion**: chip `Haptics.choose()` :146. Nothing else. Filter changes cut.
- **States**: never-moved empty (:98), no-match empty (:103). No loading.
- **Why web**: a search + filter-chips + list pattern, like an online-banking transactions page.
- **Signature**: a ledger tape. Each day group is a stub, and filtering collapses the non-matching lines like folding paper.
- **Perf**: `rows(e)` builds up to 300 + all company movements, lowercases and keyword-classifies each, then sorts, **on every body and every keystroke** (:64-80,94). `groups()` and `summary` recompute.
- **Effort**: M

### DeskApp — `Features/Phone/DeskApp.swift:33` — screen
- **Reach**: the Desk icon (appScreen chrome from `PhoneAppScreen.swift:100`).
- **Looks**:
  - a "Today" `CardSection`: kind label, title, prose, then "Decide" primary or "You chose: X"
  - a "Playing out" list
  - `WeeklyPlanCard`
  - a "Notebook" card: glyph tinted by cover colour, "N stories kept", cover colour chips, and expandable chapters with `ProgressLine` and indented story entries on a 1 pt left rule (:104-199)
- **Motion**:
  - Decide `Haptics.tap()` :74
  - pick `Haptics.success()` + `store.tell` toast :89-90
  - cover `Haptics.tap()` :131
  - chapter expand `Haptics.tap()` :152, **no animation** (the Set insert is not wrapped)
  - `onAppear` mutates the engine (`deskOpenToday`) :54
- **States**: not open (NoteCard :44), nothing today (NoteCard :82), no stories (:176), finished chapter (fact).
- **Why web**: the "notebook" is a card with coloured dots. Nothing looks like paper or a book.
- **Signature**: a leather notebook whose cover takes the chosen colour. A finished chapter closes with the earned cover embossed. Today's question sits as an index card that flips when decided.
- **Perf**: `deskPages()`, `deskCovers()` and `deskToday()` (called twice) per body. `RealDay.today` (:15) differs from the `GameStore.calendarDay()` used by `deskWaitingNow` (:11): two definitions of "today".
- **Effort**: M

### DeskChoicePopup — `Features/Phone/DeskApp.swift:202` — popup
- A `GamePopup` (medium, info) with prose and `DecisionChoices` buttons, hosted via `hostedPopup` (:56-58). Motion is the shared popup's. Signature: the options as index cards; the picked one slides into the notebook. S.

### WeeklyPlanCard — `Features/Phone/DeskApp.swift:217` — component
- "N weeks planned", perk text, a "Plan this week" secondary button (`Haptics.tap()` :234, opens the decision popup), and up to 4 result rows with `EffectArrow` chevrons. There is no animation. Signature: each planned week as a filled calendar tick; the next-step perk unlocks with a seal. S.

### HostingSection — `Features/Phone/MoneyPeopleActions.swift:8` — component
- **Reach**: group entity deals (`GroupEntityDeals.swift:73`).
- **Looks**: a "Host a deal" card of guest rows (icon circle, title, detail) with a gold-outlined "Host ▾" `Menu` listing venues and costs.
- **Motion**: a confirm alert, then success/warning haptics + toast (:68-71).
- **Why web**: a dropdown menu to throw a party on a yacht.
- **Signature**: an engraved invitation card slides into an envelope addressed to the guest.
- **Effort**: S

### LendPieceSection — `Features/Phone/MoneyPeopleActions.swift:78` — component
- **Reach**: the luxury vault piece (`LuxuryVault.swift:168`). It shows a "Lent to X until month" caption, or a gold-outlined `Menu` "Lend to a manager or star worker". `Haptics.success()` + toast. Signature: the keys handed over, with the piece greying behind an "away" tag. S.

### FundManagerCard — `Features/Phone/MoneyPeopleActions.swift:122` — component
- **Reach**: the Market app (`Features/Market/MarketApp.swift:118`).
- **Looks**:
  - hired: an identity row, display balance and a ±% line, plus a "Move money" card with an AmountField and Add / Take out / Let go (:138-163)
  - not hired: a "Meet fund managers" button; then a mandate `SegmentedPill`, an amount field and candidate cards with "Hire" (:177-211)
- **Motion**: haptics + toasts only (:167-240). The balance has **no** `moneyFlash` (:149).
- **States**: no candidates, hired, not hired. Candidates use a generic person glyph with no faces.
- **Why web**: an admin form for a person.
- **Signature**: candidate CVs fanned like cards with portraits. The hired manager's balance draws a live sparkline against the index.
- **Effort**: M

### NewsView (front page) — `Features/Phone/NewsView.swift:7` — screen + tabs
- **Reach**: the News icon, or a deep link to Players (`take()` :103-105).
- **Looks**:
  - masthead: back chevron and paper name in title style, a 1.5 pt red rule, a tracked caps date and a weather glyph line, then a hairline (:42-64)
  - section chips: red filled or outlined capsules (:113-127)
  - `SegmentPager` with World / Players / Government / Weather
  - World: a "How the paper sees you" link, a source note, a lead story (tracked red dateline, display headline, italic serif standfirst, em-dash briefs, :181-199), a "THIS WEEK" two-column story grid with a centre rule (:209-228), and an "EARLIER" dated list (:258-275)
  - the strongest identity in the slice
- **Motion**: page swipe; chips have **no haptic** (:116); `newMarker` dots on stories (:254,269). No headline entry, no edition change moment.
- **States**: "No news yet" centred title + prose (:158-164). The weather section is hidden when gated (:81).
- **Why web**: it still reads as a blog, with no photos, no column widths and no fold. Section chips sit where a paper has section tabs. The first-screen clutter (source note, paper-sees-you link) sits above the lead.
- **Signature**: a new week's edition. The paper drops in folded and unfolds to the front page, with headline ink settling. A bad-news week gets a bold red "WARNING" banner rolled across the masthead.
- **Perf**:
  - `e.news` filter and sort plus `lead` on each body (:147-155)
  - `weatherForecast` in the masthead, and again in each weather card
  - `TabView(.page)` builds the pages, so PlayerNewsSection's network `.task` fires even when that page is not shown
  - `ForEach id: \.offset` everywhere
- **Effort**: M

### Paper page — `Features/Phone/NewsView.swift:277` — screen
- **Reach**: "How the paper sees you". `.appScreen` + newsprint palette + `preferredColorScheme(.light)` (:285-287).
- **Looks**: the paper name repeated as a title, a "How the paper sees you" `FlatRow` list, and every front page as a `CardSection` with headline, deck and side bullets.
- **Motion**: none.
- **States**: no front page NoteCard (:303).
- **Why web**: generic card list, losing the newsprint layout the front page has.
- **Signature**: an archive drawer of yellowing clippings. The image axes show as a press-cutting with a reputation word stamped.
- **Perf**: all front pages built eagerly (:305).
- **Effort**: S

### PlayerNewsSection — `Features/Phone/PlayerNewsSection.swift:7` — tab
- **Looks**: a source caption, "worth a look" red alert lines (friend requests, auctions ending), filter chips (a duplicate of NewsView's chip code, :66-84), rows (red tracked kicker, country, age, serif 16 sentence), friend activity rows, and a footer with the online count.
- **Motion**: none. No haptics on filters. Rows are `NavigationLink`s with an opacity press.
- **States**:
  - loading: `OnlineWaiting` (:40)
  - empty: per-filter text (:57-64)
  - offline: not distinct
  - `loaded = true` set twice (:181,187)
- **Why web**: a social feed list.
- **Signature**: a wire-service ticker strip. New items clatter in at the top with a typewriter tick.
- **Perf**: `rows` recomputed per body, with `isFriend` per event. `load()` also syncs the world and auctions on every appear.
- **Effort**: S

### WeatherSection — `Features/Phone/NewsWeather.swift:7` — tab
- **Looks**:
  - warning cards (red icon circle, "WARNING", title, "Can hit: …")
  - a city `Menu` bar
  - a "now" card: city title, 34 pt glyph, 64 pt serif temperature, word, rainy-days line (:113-133)
  - "The weeks ahead" rows
  - "Typical day (illustration, not a forecast)" with 8 identical glyphs and a sine-wave temperature (:135-157)
  - "Your companies here" effect lines
- **Motion**: none. `noteVisit` on appear (:23).
- **States**: forecast arriving Monday (:168), no company here (:204), no reading (:230).
- **Why web**: weather-widget cards with no sky, no animation and no colour by condition. The "typical day" row admits it is fake.
- **Signature**: a living sky behind the now card (Canvas rain streaks, drifting cloud, heat shimmer, lightning flash for a storm warning) tinted by condition. Company rows nudge their effect arrows.
- **Perf**: `engine.weatherForecast(country)` is called separately in 3 cards plus the masthead.
- **Effort**: M

### RankingsApp / RankingsBoards — `Features/Phone/RankingsApp.swift:8`, `:20` — screen + 2 tabs
- **Looks**:
  - generic appScreen
  - a `SegmentedPill` Net worth / Trading result
  - a pager
  - `MarketHero` "Your place by net worth: #N" with the value and player count
  - a "Top N" list of rows: rank number, 44 pt avatar or backdrop tile, name, value, a 3 pt `ProgressLine` relative to the leader (:105-129)
  - "Around you", a caption, then `RankingRecords`
  - a pinned "your row" bar in the bottom `safeAreaInset` (:74-76,151-166)
- **Motion**: page swipe. No haptics. No rank-change animation. The hero shows "…" while loading (:83).
- **States**:
  - loading `OnlineWaiting` (:71)
  - offline EmptyState + retry (:52-55)
  - not placed
  - rivals always pad the board (:172)
- **Why web**: a leaderboard table. Climbing a place has no moment.
- **Signature**: on open after a week, your row slides up past the players you overtook (matched-geometry reorder) while the rank number counts down, with a podium glint for the top 3.
- **Perf**:
  - `OnlineDirectoryCache.players.first(where:)` linear search per row (:132)
  - `BoardProfiles.privacy` per row
  - both board pages built
  - `.task(id: week)` re-publishes on each open (:42,169)
- **Effort**: M

### RankingRecords — `Features/Phone/RankingRecords.swift:7` — component
- A "Hall of Fame" `LedgerSection` with one row (rank title, in/not in), and "Retired from your companies" with name and date rows. No motion. Signature: a brass plaque that engraves your rank title when it changes. S.

### CompetitionApp / CompetitionReviews — `Features/Phone/CompetitionApp.swift:7`, `CompetitionReviews.swift:29` — screen
- **Reach**: the Reviews icon (gated).
- **Looks**:
  - a business `Menu` picker (`BusinessPickerLabel`: caps caption plus figure-size name and chevron, :160-177)
  - a 44 pt serif rating "out of 5"
  - `StarRatingView` (unicode star text from `StandingWords.starGlyphs`, :19)
  - word · count
  - a 5-row histogram of `ProgressLine` bars
  - "What customers say", a `LazyVStack` of review texts with ★☆ strings (:147), when and who
- **Motion**: `Haptics.choose()` on business pick (:81), `newMarker` dots on new reviews (:105). Nothing else.
- **States**: no companies EmptyState (:57), no reviews (:110), "No rating yet" (:124). The fin/energy/club trades are silently excluded (`CompetitionApp.swift:21`).
- **Why web**: an app-store review page. Two different star renderings, and the custom `Glyph.reviewStar` (:7) is only used in empty states.
- **Signature**: stars fill one by one with a soft tick up to the rating. A new review card drops in like a pinned comment card with the customer's flag.
- **Perf**: `reviewSummary(limit: all)` per body. OK, lazy list.
- **Effort**: M

### AbroadOptionsView — `Features/Phone/ExpandAbroadView.swift:8` — screen
- **Reach**: company "abroad" (`EntityAbroad.swift:46`) and World countries (`WorldCountries.swift:91`).
- **Looks**: `.appScreen("Where to?")`. A `HeroFigure` of cash and savings, a caution `InfoLine` if the brand is weak, a `SharpTable` of countries (start-up and weeks, selectable rows), an "Open in X" card with two `RowLine`s and a `PrimaryAction`, and an info line.
- **Motion**: row select has no haptic and no animation, and the detail card pops in (:38,66). Register: confirm alert, success haptic + toast + `openCompany` jump (:92).
- **States**:
  - weak brand
  - no options EmptyState
  - missing company → "Your first week's data arrives on Monday" (:49), the wrong message for that case
- **Why web**: a pricing table for choosing a country.
- **Signature**: a globe or map with a route line from home to the chosen country and a pin drop. Registering stamps a passport page.
- **Perf**: `abroadOptions` and `context.currency` per row per body.
- **Effort**: M

### PhoneKit components — `Design/PhoneKit.swift` — component
- `CardSection` (:49): a caps label above a `Card`. The `rule` parameter is unused (:51).
- `HeroFigure` (:92), `FigureCard` (:82), `NoteCard` (:106), `RowLine` (:123), `LinkLabel` (:139), `PhonePageScroll` (:157).
- `GreyOutlineButtonStyle` (:151) is just an alias of `SecondaryButtonStyle`.

These are the cards that make every screen look the same. None has motion or press depth.

### Non-visual support (in slice)
- `Core/UpdateBadges.swift`: badge counts and seen marks behind the red bubbles. `phoneBadges` memo (:105). `markSeen` JSON-encodes to UserDefaults on every open and on every day change (:152-169). `freshMessages` filters the whole inbox for each of 8 apps on rebuild (:57-60).
- `Core/PhoneAlerts.swift`: `PhoneAlerts.all` (:18) is only referenced by `GameStore.phoneAlerts` (`Core/GameStore.swift:969`), and **nothing reads `phoneAlerts`**. This is dead code: there is no in-phone alert banner. `Reminders` (:38) is live (local notifications, `.default` sound).
- `Features/Phone/OutsideChrome.swift`: the `outsideScreen` modifier and `StatusBarScheme` for a light status bar over light palettes. Only News uses `outsideScreen` in this slice.
- `Features/Phone/BankMoveSheets.swift`: the name is misleading. It holds only `BankPay`. `BankPay.early` (:9) has no caller. `BankPay.instalment` is used by LoanDetailSheet.

---

## Cross-cutting

1. **Opening an app is a push with a splash, not an opening.** The zoom is gated by an unset UserDefaults key (`CompanyRouteDestinations.swift:75-77`). The splash repeats on every open. Painted icon art is bypassed (`NewLook.swift:273`). Fixing these three things is the biggest single lift for the whole phone.
2. **One template for most apps.** `.appScreen` plus `CardSection`/`Card`/`FlatRow`/`LedgerRow`/`SharpTable`. Only News (newsprint) and Bank (forest band over cream) have their own palette. Desk, Rankings and Reviews are indistinguishable apart from their content. The Bank splash (dark forest) does not match its page (cream).
3. **Presses are opacity fades.** `PressableStyle` everywhere, with no scale, depth or spring. The only shared motion is `moneyFlash` (numeric roll), `SegmentPager` slides, `RedBubble` bounce and one `moneyTravel` chip (loan approval). There is no sound in the slice.
4. **The haptic vocabulary is inconsistent.** The loan approval uses `Haptics.option()` (a selection tick). Statements Earlier/Later use `choose`. News and player chips, ranking rows, loan rows and abroad table rows have none. Desk chapter toggles fire `tap`.
5. **Four selector styles for one job**: `SegmentedPill` (Bank, Statements, Rankings, FundManager, PlanStatement), `SegmentedChoice` (Statements costs), ink-filled chips (Activity), red outline chips (News and PlayerNews, duplicated code), plus system `Menu` pickers (Reviews, Weather, Hosting, Lend).
6. **Form controls carry the game fiction**: `Stepper` for guarantee bargaining, `DisclosureGroup` for loan papers, `TextField` notes, underlined text links, checkbox "I agree", and the `confirmAction` alert with paragraphs of prose for every money action. Outcomes are announced by toast (`store.show`) rather than by on-screen change.
7. **Heavy engine reads in body**: loan quote and assessment on every slider tick, Activity rebuilds and sorts up to hundreds of rows per keystroke, Statements runs three engine reports, and Weather recomputes the forecast up to 4 times. Paged `TabView`s build hidden pages, so player news hits the network without being viewed. Linear avatar lookup on each ranking row.
8. **Dead or unfinished pieces**: `PhoneAlerts`/`phoneAlerts` unused; `BankPay.early` unused; `BankLoansTab.loans` and the `.investments` branches unused; `CardSection.rule` unused; the `ReturnLine` in BankApp likely never shows; `PhoneSection` grouping unused on the launcher; two "today" sources (`RealDay.today` vs `GameStore.calendarDay()`); the real-time clock sits over the game date on the home; the abroad fallback copy is wrong; two star renderings and an unused `Glyph.reviewStar`; refusal and approval banner code duplicated in BankLoanApply (:177-188 vs :513-524); News and PlayerNews chip code duplicated.
