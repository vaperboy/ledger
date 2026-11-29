# Slice map: new-company-startups

Paths are relative to `native/App/Ledger`. Read-only mapping; nothing here was built or run.

## Overview

Two separate fictions share this slice:

1. **Founding a real company** (trades: cafe, gym, workshop...). Three parallel flows exist, chosen by `NewCompanyRoute` (Features/Phone/NewCompanyRoute.swift:23):
   - **First company ever** (per device, `UserDefaults`, not per save): `GuidedStartView` -> `StartChooseView` (3 questions) -> `StartMatchesView` (Monte Carlo trial runs) or `StartBrowseView` -> `StartConfirmView` -> registered.
   - **Every later company**: `NewCompanyView` (step 1, trade table) -> `NewCompanySetupView` (step 2, quick) or `NewCompanyDetailedSetupView` (step 2, customise) -> `NewCompanyReviewView` (step 3) -> `registerNewCompany`.
   - **Franchise route**: `NewCompanyDetailedSetupView` -> "Under a franchise brand instead" -> `TradeDetailView` (an older all-in-one page, still fully wired, with its own confirm popup and its own success copy).
   After registration the company exists in `.setup` status and the player lands on `CompanySetupScreen` (checklist), then later on `FirstItemPicker` once the company is open.
2. **Startups** (the Startups tab, `.projects`): the player's own founded startups, other players' crowd-funded startups, and share holdings, all through centred popup sheets.

**What the player feels at the moment the company opens:** nothing designed. On the main paths (`registerNewCompany`, Features/Phone/NewCompanyOnePage.swift:12-24, and `StartConfirmView.open`, Features/Phone/StartCompanyConfirm.swift:162-173) the sequence is: tap a full-width "Pay X and start" / "Open the company" button -> `Haptics.tap()` (PrimaryAction) -> `Haptics.success()` -> `store.show("Registered. Set it up, then open for business.", tone: "good")` -> `store.openCompany(id, section: .setup)`. `store.show` with tone "good" only appends to `outcomeCapture`, which is nil outside a confirm popup (Core/GameStore.swift:666-673), so **the success line is silently dropped**: no toast, no sound, no outcome card. The navigation stack is rewritten (`collapse` strips `.newCompany`, GameStore.swift:787), so the 3-deep flow disappears and a plain "Setup" screen with "0 of N" and a 4pt progress bar slides in. The only founding path that gets any ceremony is the legacy franchise `TradeDetailView`, which runs through `confirmAction` -> `runConfirmed` -> `SoundCues.play(.paymentOut)` (a system "payment out" click, GameStore.swift:738) and an outcome card with "Started...". The peak moment of the game currently reads as submitting a form and being redirected.

Motion inventory for the whole slice: no `withAnimation`, no `.transition`, no `matchedGeometryEffect`, no `contentTransition`, no phase/keyframe animation in any of the 15 files. All motion comes from shared components: `PressableStyle`/`AcctPressStyle` press-opacity, `ProgressLine` fill animation (Design/SystemKit.swift:235), `SegmentTrack`, `ChoiceCard` radio dot (no animation, instant swap), default NavigationStack pushes and the centre-sheet host.

---

## Founding flow

### NewCompanyRoute + PlayerHistory
- **File:** Features/Phone/NewCompanyRoute.swift:5-25. Kind: component (router).
- **Reached:** `.newCompany` route from Companies list "Start a company"/"Choose a trade" (Features/Companies/CompaniesView.swift:100,109), Group add menu, World country page "Open a company here", inbox/coach links.
- **Does:** picks Guided vs table flow. `isFirstCompany` writes `UserDefaults` from inside `body` (line 14) and is device-global: a player who starts a new save on the same phone never sees the guided flow again; a reinstall sees it again on a 10-company save only if `companies.count` is 0.
- **Motion:** none. **Smell:** side effect in `body`.
- **Signature moment:** n/a (router). Effort S (move first-time flag into the save).

### GuidedStartView ("Start a company")
- **File:** Features/Phone/StartCompanyView.swift:8-48. Kind: screen.
- **Looks:** a `Figure` "Cash available" in display type with an empty note (line 16), two plain `Card` rows ("Help me choose", "Browse every business") with a chevron, and a grey disclaimer. Empty subtitle passed to `appScreen` (line 29). No art, no illustration, no character, no sense of "your first business".
- **Motion/feedback:** `AcctPressStyle` press tint only. `.task` warms `StartEstimator` (Monte Carlo for every funded trade) invisibly.
- **States:** no loading/locked/error; if `store.engine` is nil the screen is blank (no else branch).
- **Why web:** it is a two-link landing page with a balance on top.
- **Signature moment:** the player's cash as a physical stack of notes on a desk; the two choices are a folded "advisor's notebook" and a "street map of shopfronts" that you pick up.
- **Effort:** M.

### StartChooseView ("Help me choose")
- **File:** Features/Phone/StartCompanyView.swift:85-143. Kind: flow-step.
- **Looks:** three numbered headline questions ("1. How much do you want to spend?"), two `SegmentedPill`s and a `LazyVGrid` of `StartChip` capsules, bottom `StartBar` with "See my matches". Survey form layout.
- **Motion:** `StartChip` fires `Haptics.choose()` (line 71); selection swaps fill/stroke instantly, no animation. SegmentTrack default motion.
- **States:** no empty state for `interests` (grid just shows "Anything").
- **Why web:** literally a numbered questionnaire.
- **Signature moment:** answers drop tokens onto a "business plan" card that fills as you go (coin stack height for budget, a clock dial for hands-on/hands-off).
- **Effort:** M.

### StartMatchesView ("Your matches")
- **File:** Features/Phone/StartCompanyView.swift:145-224. Kind: flow-step.
- **Looks:** while loading, a single `ProgressLine` "Trying businesses on a copy of your game - n of N"; then up to three `Card`s with name, `Chip` pill, three label/value lines and a risk sentence.
- **Motion:** `ProgressLine` width animates per estimate. Cards pop in all at once when `finished` flips (line 189); no stagger, no reveal.
- **States:** loading = progress line only; empty = `EmptyState` "Nothing fits your cash right now"; no error state; subtitle "".
- **Bugs/smells:** `load()` ignores task cancellation (lines 184-187): leaving the screen keeps estimates running; returning re-runs from scratch because `finished` is view state. Each estimate is a detached simulation (StartCompanyEstimator.swift:27).
- **Why web:** progress bar then a results list, like a search page.
- **Signature moment:** this is the one screen with real game fiction already in it — "trying businesses on a copy of your game". Show it: tiny storefronts flicker through simulated weeks with a running P&L tick, the three survivors slide forward as cards dealt from a deck, with payback weeks counting up.
- **Effort:** M.

### StartBrowseView ("Every business")
- **File:** Features/Phone/StartCompanyView.swift:226-316. Kind: screen.
- **Looks:** search `LedgerField`, a horizontal row of 4 filter chips, a "Working out paybacks n of N" progress line, then a hairline-separated list of every trade: name / sector / "Payback x to y weeks · Risk ..." on the left, start cost on the right. Unfunded rows at 0.55 opacity and disabled with no explanation besides "Needs more cash".
- **Motion:** chip haptics; press tint; payback text swaps from "Working it out" to a value with no transition.
- **States:** empty filter result handled; no thumbnails/art per trade (the table in NewCompanyView doesn't have them either, while `ThumbSpec(kind: .trade)` exists and is used in the Startups tab).
- **Performance:** non-lazy `VStack` + `ForEach` over every trade (line 262). `body` recomputes `e.startableRows`, `e.startCostTiers`, and calls `estimator.cached` 2-3 times per row (lines 240-244, 291, 297); `StartEstimator.done` is `@Published`, so every finished background estimate re-renders the whole list. `e.data.catalog[...]` lookups in `keep` per row per render.
- **Signature moment:** a high street: each trade a shopfront tile with its sign, price tag swinging; filters dim the street; paybacks "light the windows" one by one as estimates finish.
- **Effort:** L.

### StartConfirmView ("Check it before you open")
- **File:** Features/Phone/StartCompanyConfirm.swift:8-181. Kind: flow-step (final step of the first-company flow).
- **Looks:** `CardSection` "The setup" (name text field, city menu, size, opening cost), `SalesChannelPicker`, `PremisesPicker` (with premises photo thumbs), `CardSection` "If you open it" with seven label/value rows, a runway `ProgressLine` against "one year", and two warning captions. Bottom bar: "Open the company" + "Choose something else".
- **Motion:** none beyond components. Changing city reruns `.task(id:)` and the content jumps.
- **States:** "working it out" text placeholders for payback; refusal is plain red text at the bottom of the scroll (line 37), possibly below the fold; no loading spinner.
- **Bugs/inconsistencies:** button says "Open the company" but the action only registers it (status `.setup`); size is fixed (no stepper here, unlike TradeDetailView); `premisesPlan` recomputed in body every render (line 34) and again on open (line 161); `PremisesPicker` uses `.popupText` typography on a full screen. Success line dropped (see overview). Duplicates the switch in `registerNewCompany` instead of calling it.
- **Signature moment:** see "Founding moment" below; this is the first-company version of it.
- **Effort:** M (screen) + L (founding moment, shared).

### NewCompanyView (step 1 of 3, "choose the trade")
- **File:** Features/Phone/NewCompanyView.swift:8-128. Kind: flow-step.
- **Looks:** caption row "Priced for [city v]" + "You have X"; `SectionTabs` of sectors; a `SharpTable` with columns Trade / Advised / Demand / Staff, every row a text line plus a grey note; `InfoLine` about estimates; sticky `NewCompanyStepBar` "Continue · <trade>". It is a spreadsheet. No trade art at all, though `TableRow` supports `thumb:` (Design/NewLook.swift:631).
- **Motion:** `TableRow` taps fire `Haptics.tap()`; selection is an instant `accentWash` background. Sector tab switch re-filters with no transition. Button title change ("Continue" -> "Continue · Cafe") is instant.
- **States:** empty handled (`EmptyState`); unaffordable rows at 0.55 opacity with reason in the note; no loading state while `rows` is empty on first frame (shows the "No trades are on offer here" empty state for a frame until `.task` fills `rows` — a flash of wrong empty state).
- **Performance:** rows computed in `.task` (good), but rendered in a non-lazy `ForEach` in a VStack; `e.data.catalog[r.tradeID]?.blurb` and `reason()` per row in body.
- **Signature moment:** trade cards with their shop sign and a demand "footfall" meter (little walking figures) for the chosen city; picking one lifts the card and slides it into a "plan folder" docked at the bottom bar.
- **Effort:** L.

### NewCompanySetupView (step 2 of 3, quick)
- **File:** Features/Phone/NewCompanyOnePage.swift:38-96. Kind: flow-step.
- **Looks:** display `Figure` "Start-up cost", a name text field, `SalesChannelPicker` (two `ChoiceCard`s), a "Customise" `LedgerRow`. Bottom bar "Review · X".
- **Motion:** none.
- **States:** shortfall caption in warn tint; else branch `EmptyState` when trade missing.
- **Bugs:** typed name and channel are lost when tapping "Customise" (`NewCompanyDetailedSetupView` starts with fresh `@State`, NewCompanySetupView.swift:38,43). Quick setup uses `e.suggestedChoices` (line 48) but Customise starts from `SetupChoices()` (NewCompanySetupView.swift:42), so the same trade prices differently between the two step-2 screens. `fund` unused (line 10); `t` parameter of `draft` unused. File name `NewCompanyOnePage.swift` no longer matches its content.
- **Performance:** `draft()` + `plan()` run `affordableStartSize`, `suggestedChoices` and `newCompanyPlan` on every body pass — every keystroke in the name field (lines 55-56).
- **Signature moment:** the company name being typed appears live, letter by letter, on a shop sign / brass plate above the cost figure.
- **Effort:** M.

### NewCompanyDetailedSetupView (step 2 of 3, customise)
- **File:** Features/Phone/NewCompanySetupView.swift:33-262. Kind: flow-step.
- **Looks:** a hand-rolled form table (Name / City / tax note / Opening "After set-up"), `SalesChannelPicker`, premises block (`SegmentedPill` Rent/Buy + `ChoiceCard`s with premises photo thumbs + `InfoLine`), `PlanStatement`, a "monthly, estimate" card with amount lines, optional franchise link. Title "Set up: <name>".
- **Motion:** none. Home premises shows a one-item `SegmentedPill` bound to `.constant` (line 166): a fake control.
- **Dead code:** `costCard` (lines 206-231) is never called. "Opening: After set-up" row is static text styled as a field.
- **Performance:** body builds two drafts and computes `basePlan`, `plan`, `costs`, `monthly` (four engine computations) per render, including per keystroke (lines 53-59). `store.engine?.data.catalog` read twice per premises option (lines 184, 187).
- **Hard-coded styling:** `amountLine` uses `.font(.system(size: 13.5))` and `Theme.ivory` directly (line 251-253), bypassing `textStyle` and the palette.
- **Signature moment:** premises as a floor-plan card: switching Rent/Buy flips a "TO LET" board to "SOLD"; the m² and seat count draw in as desks on the plan.
- **Effort:** L.

### NewCompanyReviewView (step 3 of 3, "check and pay")
- **File:** Features/Phone/NewCompanySetupView.swift:264-364. Kind: flow-step.
- **Looks:** display `Figure` "Paid today from your cash", a 3-cell `FigureRow`, `LedgerSection` "The company" and "The cost" with hairline label/value rows, "Risks" with captions. Bottom bar "Pay X and start". An invoice.
- **Motion:** none. `working` is set and cleared synchronously around the call (lines 360-362), so "Registering…" never renders.
- **States:** refusal text at the end of the scroll (line 320), likely off-screen above the sticky bar; else `EmptyState` "can no longer be priced".
- **Why web:** checkout summary page.
- **Signature moment (the founding moment for every later company):** the pay button is a hold-to-sign: the player presses and a signature draws across the registration certificate; on release the company stamp slams down (heavy haptic + stamp sound), cash visibly leaves the "You have" figure and flows into the new company's account, then the certificate folds into the company's card on the Companies list. Must work on every founding path (`registerNewCompany`, `StartConfirmView.open`, `TradeDetailView`).
- **Effort:** L.

### registerNewCompany (shared commit function)
- **File:** Features/Phone/NewCompanyOnePage.swift:7-36. Kind: component (logic).
- **Feedback:** `Haptics.success/failure/warning`; `store.show(... tone: "good")` is dropped (no capture); warn tone becomes a toast. `fund` computed and unused.
- **Inconsistency:** the same outcome switch is copied in `StartConfirmView.open` (StartCompanyConfirm.swift:162-179) and `TradeDetailView.confirmation` (NewCompanyStart.swift:200-215) with different words ("Registered" vs "Started"), different landing (`.setup` section vs company root) and different failure display (inline text vs toast).
- **Effort:** S to unify, then the founding moment hangs off one place.

### TradeDetailView (franchise / legacy all-in-one)
- **File:** Features/Phone/NewCompanyStart.swift:8-218. Kind: screen.
- **Reached:** only from `NewCompanyDetailedSetupView` "Under a franchise brand instead" (NewCompanySetupView.swift:70) with `startUnderBrand: true`.
- **Looks:** blurb, a funding gauge (`ProgressLine` 6pt, gain/loss tint), `SegmentedPill` On your own / Under a brand, then either a franchise brand list (`FranchiseBrandRow`) or the full independent setup: system `Picker(.menu)`, system `Stepper` for size, name field, `PremisesPicker`, `PlanStatement`, channel, risks list, inline `PrimaryAction`. The confirm popup message is a single ~90-word paragraph of figures (line 190).
- **Motion:** `ProgressLine` fill; confirm popup host; `runConfirmed` plays `SoundCues.paymentOut` and shows an outcome card — the only founding path with a sound.
- **Dead/unfinished:** `costLines` (lines 120-144) never called; `premises()` is a pass-through; massive one-line `.onAppear` (line 69). The "On your own" branch duplicates the 3-step flow the player just left, so the franchise entry lets the player found an independent company through a third UI.
- **Effort:** M (strip to franchise only) or S (delete independent branch).

### PremisesPicker
- **File:** Features/Phone/NewCompanyStart.swift:220-269. Kind: component.
- **Looks:** `CardSection` "Premises" with `ChoiceCard`s carrying a 36pt premises photo thumb (`ArtLibrary.premisesKey`), Rent/Buy pill, a long mode note. Uses `.popupText` styles though it lives on full screens (StartConfirmView, TradeDetailView). A near-duplicate `placePicker` exists in NewCompanySetupView.swift:175-204 with `InfoLine` instead.
- **Motion:** `ChoiceCard` `Haptics.choose()`; instant radio swap.
- **Signature moment:** see floor-plan idea above; the thumbs are the only art in the founding flow and are 36pt.
- **Effort:** M.

### SalesChannelPicker
- **File:** Features/Phone/StartCompanyView.swift:329-346. Kind: component.
- **Looks:** `CardSection` "How you sell", a warning caption, two `ChoiceCard`s with two-line pitches from `SalesChannelWords`. Hidden when only one option.
- **Motion:** `Haptics.choose()` via ChoiceCard; no animation. Irreversible choice presented like a radio button.
- **Signature moment:** two doors: a shop counter with a queue vs a loading bay with a pallet; the chosen door opens.
- **Effort:** S.

### NewCompanyStepBar / StartBar
- **Files:** Features/Phone/NewCompanyOnePage.swift:98-112; Features/Phone/StartCompanyView.swift:50-61. Kind: component.
- **Looks:** identical bottom bars (page background, top hairline, padded `PrimaryAction`) defined twice. Blocked reason shows as a caption under a disabled button.
- **Effort:** S (merge).

### StartEstimator / StartText
- **File:** Features/Phone/StartCompanyEstimator.swift:6-64. Kind: component (logic, not visible).
- **Notes:** cache key includes week and integer cash, so any cash change invalidates every estimate; `warm` runs sequential detached simulations for all funded trades whenever Guided/Browse appears. Publishing each result re-renders Browse in full.

---

## After registration

### CompanySetupScreen (company in `.setup`)
- **File:** Features/Companies/CompanySetupScreen.swift:7-99. Kind: screen (hosted in `CompanyDetailView` when status is `.setup`, Features/Companies/CompanyDetailView.swift:57-64, or `CompanySectionScreen` `.setup`).
- **Reached:** automatically right after founding; later from the company.
- **Looks:** `CompanyHero` "Before opening · 0 of N · N left · about X still to spend", a 4pt `ProgressLine`, optional "Appoint a manager" row (chains only), "Still missing" rows each with a glyph and an accent hint ("Fill in", "Rent in AirStay", "Buy in TechPro", "Get a loan"), "Done" rows with check glyphs. Title is literally "Setup".
- **Motion:** `ProgressLine` fill animates when an item completes (only visible if the player is on this screen when it changes). Rows jump from "Still missing" to "Done" with no transition. Document signing and manager sheets via centre sheet.
- **States:** "Ready to open" state is the same layout with green tint; no first-time framing ("You just founded X"); no celebration when the last item is ticked.
- **Performance:** `openingChecklist` computed in body; per-row `engine.state.company(...)` JSON lookup (line 76).
- **Why web:** a to-do list. This is the first thing a new founder sees.
- **Signature moment:** an empty shell of the premises that furnishes itself: each ticked item (permit, equipment, stock) drops into the room; at N of N the shutter rolls up and the "OPEN" sign flickers on.
- **Effort:** L.

### FirstItemPicker
- **File:** Features/Companies/FirstItemPicker.swift:7-52. Kind: component (inside `CompanyMorePages`, Features/Companies/ItemPriceSheet.swift:37, when an open company has nothing on sale).
- **Looks:** caption, `LazyVStack` of radio `LedgerRow`s (SF Symbol circle/checkmark, name, Product/Service, market price), `AcctPrimaryButton` "Start with this product", text button "Or add your own".
- **Motion:** `Haptics.tap()` per pick (line 31), `Haptics.success()` on confirm (line 50); radio swap instant; no transition when the picker is replaced by the item list.
- **States:** no empty state if `firstItemChoices` is empty (button shows enabled=false with no explanation).
- **Signature moment:** the first product placed on an empty shelf/counter with a price tag clipped on; it is the company's first real act.
- **Effort:** M.

---

## Startups tab

### StartupsView (tab root)
- **File:** Features/Phone/StartupsView.swift:102-156. Kind: tab.
- **Looks:** `AppHeader` "Startups", `SectionTabs` Yours / Browse / Your shares, `SegmentPager` with `ScrollScreen` pages. Locked state shows `StartupsLockCard`.
- **Motion:** `SegmentPager` swipe; centre sheets for every action.
- **Performance:** `StartupsFigures(e, market:)` built in body (line 114) — iterates founded, stakes, holdings and computes `fairPrice` for each on every render; `StartupMarketStore.shared` is `@ObservedObject` here and in every child, so any market publish rebuilds the whole tab.
- **Effort:** M.

### StartupsHeader
- **File:** Features/Phone/StartupsView.swift:158-189. Kind: component.
- **Looks:** caps label, a 40pt serif figure (total value or "Nothing yet"), change line, parts line, `AcctPill` notes, compact "Open a startup" button. Closest thing in the slice to a hero, still text only.
- **Motion:** none; value changes are not animated (no `moneyFlash`/`contentTransition`).
- **Signature moment:** a portfolio "cap table" ring that fills by holding, ticking the value with a rolling counter when a milestone releases.
- **Effort:** S.

### StartupsLockCard
- **File:** Features/Phone/StartupsView.swift:191-215. Kind: component (locked state).
- **Looks:** gold lock glyph, "Startups open soon", condition text, 4pt gold progress line, caption. `glassSurface`.
- **Motion:** progress fill only. No unlock moment lives here.
- **Effort:** S.

### YourStartupsSection + StartupPanel
- **File:** Features/Phone/StartupsYours.swift:10-78 and 80-215. Kind: component (Yours page).
- **Looks:** `LedgerSection` "Your startups" with exits/failures, rows (`LedgerRow` with trade thumb keyed by `f.sectorName`, valuation, cash, status pill). Tapping a row expands `StartupPanel` inline: `FigureCard` (own %, cash, burn), product line, warnings, funding block, launch/price buttons, "− builder / + builder / Work on it yourself" buttons, "Use it in your companies" toggles, a 0/50/100% pill, "Shut down". A control panel of buttons.
- **Motion:** expand/collapse is an instant insert (no animation on `open` change, line 63). Builder +/- results go through `store.settle`/`store.show` (tone "n" dropped silently outside a confirm — the explanatory text after hiring is never shown). Shut down via destructive confirm popup.
- **States:** empty handled; past startups list behind a toggle.
- **Bugs:** internal price pill's setter calls `store.act` and `store.show` from a Binding set (line 196-198); thumbnail key is the sector display name, not a catalog id (Browse uses `tradeKey` mapping) so art may fall back to initials.
- **Signature moment:** a build bar that is a little workbench: builders as figures at desks, progress as a product being assembled; "Ready to launch" pulses like a parcel ready to ship.
- **Effort:** L.

### FoundStartupSheet ("Open a startup")
- **File:** Features/Phone/StartupsYours.swift:218-331. Kind: sheet (centre sheet, `.found`).
- **Looks:** five stacked `CardSection`s: sector `Picker(.menu)` + caption, product and model menus, builder pill + seed pill + three rows, investor ask pill + rows, multi-line pitch field, then a cost summary and "Open it for X". Confirm popup on top.
- **Motion:** none in the sheet. Confirm -> `runConfirmed` plays `paymentOut` and fires `Haptics.success()` immediately (outcome with empty result, GameStore.swift:727), **before** the async server call resolves; if the server refuses, a "Not opened" warn toast follows a success haptic and payment sound.
- **States:** gate/insufficient cash shown as `.risk` text; no loading state while `market.busy` beyond a disabled button.
- **Why web:** a long form in a modal.
- **Signature moment:** a pitch deck card that assembles live as you choose: sector icon, product name, builders' avatars, and your pitch typed onto the slide; on open, the deck is pinned to a public board others browse.
- **Effort:** L.

### OpenToInvestorsSheet
- **File:** Features/Phone/StartupsYours.swift:334-393. Kind: sheet.
- **Looks:** name, one `CardSection` (factor pill + three rows), pitch field, risk text, button. Same premature success sound/haptic as above.
- **Effort:** S.

### StartupLaunchSheet ("Launch" / "Change the price")
- **File:** Features/Phone/StartupsYours.swift:395-469. Kind: sheet.
- **Looks:** 7-step price pill, marketing pill, 4-cell `FigureCard` funnel preview, caption, button. Launching a product is a second peak moment.
- **Motion/feedback:** `Haptics.success()` then `store.show("... is launched. Sales start next week.", tone: "good")` — dropped (no capture), so launching shows nothing but the sheet closing.
- **Performance:** `startupLaunchPreview` in body on every pill change (acceptable).
- **Signature moment:** a launch countdown: the product box slides onto a conveyor, price tag snaps on, and the first customers' dots stream toward it.
- **Effort:** M.

### StartupBrowseSection (Browse page)
- **File:** Features/Phone/StartupMarketView.swift:64-147. Kind: component (page).
- **Looks:** title "Startups of other players", `InfoLine`, filter box on `glassSurface` (system `Picker(.menu)`, button-style `Toggle` with an orange flame, stage `SegmentedPill`), then hairline list of `LedgerRow`s with trade thumb, founder record, plan cost, stage, health pill, and a flame overlay.
- **Motion:** none; filter changes re-sort instantly. `ViralFlame` is a static orange SF Symbol using `Color.orange` (line 12), off-palette.
- **Performance:** non-lazy list; `tradeKey` (line 122-129) does up to two linear scans of `e.data.catalog.all` per row per render; `viral(today:)` computed in the sort comparator and again per row.
- **Signature moment:** viral startups get a living flame/heat shimmer on the card and a ticker "+3 backers today" that slides in.
- **Effort:** M.

### StartupPageView (one startup, investor view)
- **File:** Features/Phone/StartupMarketView.swift:149-298. Kind: screen.
- **Looks:** title + flame, trade/stage caption, pitch, `CardSection`s: The plan (`PlanRows`), Raised so far (text + accent `ProgressLine`), The founder (link to `PlayerProfileView`), Escrow milestones (three SF Symbol check/circle rows), Your holding (`glassSurface`), actions (Invest primary, Sell/Take off offer, offers list). Uses system `.navigationTitle` instead of `appScreen`, so its chrome differs from every sibling screen.
- **Motion:** progress fill only; milestones static.
- **States:** "This startup is gone." as bare padded text (line 163); offers load via `.task` with no loading indicator.
- **Signature moment:** escrow as three locked vaults along a track; money visibly sits in the first vault and the lock pops open with a clunk when a milestone hits.
- **Effort:** M.

### PlanRows
- **File:** Features/Phone/StartupMarketView.swift:300-317. Kind: component. Five `PopupRow`s + caption. Used on a full screen and in a popup. Effort S.

### InvestStartupSheet
- **File:** Features/Phone/StartupFlows.swift:16-88. Kind: sheet.
- **Looks:** name, `PlanRows`, `LedgerSlider` "Put in X", "What you get" rows, primary button; confirm popup with a bullet list ("If you do this, this will happen:").
- **Motion:** slider; on confirm `paymentOut` sound + success haptic before the async `market.invest` result; second `Haptics.success()` and a toast on `.done`. Double success haptic on the good path; success-then-warning on refusal.
- **Signature moment:** dragging the slider pours coins into the startup's stage jar; ownership % fills a pie slice in real time.
- **Effort:** M.

### BuySharesSheet / SellSharesSheet
- **File:** Features/Phone/StartupFlows.swift:90-149, 151-224. Kind: sheet.
- **Looks:** rows of label/value, `SegmentedPill`s (share %, Low/Fair/High), primary button, bullet confirm popup. Pure forms.
- **Motion:** same premature sound/haptic pattern.
- **Performance:** `offer` getter scans every startup's offers each access (lines 100-103), called in body.
- **Effort:** S each.

### StartupSharesSection (Your shares page)
- **File:** Features/Phone/StartupsShares.swift:10-89. Kind: component (page).
- **Looks:** empty state, "In players' startups" rows with gain/loss, "Earlier stakes" rows that expand inline to "Help the team" / "Sell part" buttons.
- **Motion:** instant expand; no animation.
- **Bugs:** thumbnail key uses `s.trade` (display name) here but `tradeKey(s.trade, e)` in Browse, so the same startup can show different art on two pages. "Help the team" result uses `store.show` tone "good"/"n" — dropped, so the player gets no feedback at all.
- **Effort:** S.

### SellStakeSheet
- **File:** Features/Phone/StartupsShares.swift:91-163. Kind: sheet.
- **Looks:** rows, fraction pill, `VenturesAskControl`, `VenturesSaleReply`, "Ask X" button, destructive confirm.
- **Feedback:** via confirm path the "Sold for" line becomes an outcome card; via the counter-offer reply path (line 131, direct call) it is dropped.
- **Effort:** S.

---

## Cross-cutting

1. **The founding moment does not exist.** Three commit sites with copied logic (NewCompanyOnePage.swift:7-36, StartCompanyConfirm.swift:156-180, NewCompanyStart.swift:200-215), three wordings, two landing targets, and on the two main paths the success message is discarded by `store.show` (GameStore.swift:666-673). Unify into one commit + one bespoke "company founded" overlay before polishing any screen.
2. **`store.show(..., tone: "good"/"n")` outside a confirm is a silent no-op.** Hit in this slice by registerNewCompany, StartConfirmView, StartupLaunchSheet, builder +/- , "Help the team", "Use/Stop", internal price, SellStakeSheet counter path. Players get haptics with no visible acknowledgement.
3. **Premature success feedback on async online actions.** Every startup popup (found, open, invest, buy, sell) goes through `runConfirmed`, which plays `SoundCues.paymentOut` and `Haptics.success()` synchronously while the server call is still in flight; refusals then arrive as warn toasts after a success cue.
4. **Zero bespoke motion in 3,000 lines.** No `withAnimation`, transitions, matched geometry or content transitions in any slice file. Selection states (ChoiceCard, TableRow, StartChip) swap instantly; inline expanders (YourStartupsSection, StartupSharesSection) pop; results lists appear in one frame.
5. **Two parallel founding UIs plus a legacy third.** Guided (first company, StartCompany*.swift) and step table (NewCompany*.swift) differ in layout language (Cards vs SharpTable), bottom bar (`StartBar` vs `NewCompanyStepBar`, identical code), premises picker (`PremisesPicker` vs `placePicker`), success copy and landing section. `TradeDetailView` duplicates both. Dead code: `TradeDetailView.costLines`, `NewCompanyDetailedSetupView.costCard`, `fund` in registerNewCompany.
6. **Popup typography and chrome leak onto full screens and back.** `PremisesPicker` and `PlanRows` use `.popupText`/`PopupRow` on full screens; `StartupPageView` uses system `.navigationTitle` while siblings use `appScreen`; system `Picker(.menu)` and `Stepper` sit next to custom `SegmentedPill`s; hard-coded `.system(size: 13.5)`, `Theme.ivory`, `Color.orange` bypass tokens.
7. **Heavy work in `body`.** Engine plan/size/choices/costs recomputed per render and per keystroke in both step-2 screens and the review; `StartupsFigures`, `tradeKey` catalog scans, `BuySharesSheet.offer` scans, estimator cache lookups per row; `StartEstimator` publishes per estimate and re-renders the entire Browse list. Long lists (trade table, Browse, startup Browse) are non-lazy.
8. **Almost no art.** The only images are 36pt premises thumbs and 30-ish trade thumbs in the Startups tab; the founding table, guided cards, review, and setup checklist are text and hairlines. Thumbnail keys are inconsistent (`s.trade` vs `tradeKey`, `f.sectorName`, `st.sector`).
