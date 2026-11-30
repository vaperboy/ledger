# Ledger polish plan

Goal: the game stops reading as a tidy finance app and feels like a premium studio title. Every screen is part of one world, every game event has its own moment, and everything runs at the display's full frame rate.

This file is the plan of record. Each stage has fixed work (found in the code, no choice needed) and decisions (four options each, chosen by the owner on 30 Nov). All 49 decisions are made; the owner's later rulings on the look are part of decision 1.1 and are listed with their dates in the change log at the end. The shared design system is in `DESIGN.md`; the build instructions for each stage are in `spec/`.

## Where things are

- Code map: `map/<area>.md` (20 reports, 434 screens, popups and components, each with file:line, current motion, gaps and a signature moment). Same data as JSON in `map/data/`.
- Mock-ups and demos for the look and motion decisions: `board/` (assembled by `board/build.py` into `board/index.html`).
- Screenshots of the current build: branch `screens` (128 screens, 16 Nov).

## Rules for whoever builds this

- Work on `claude/sleepy-albattani-bibb6n` or a `polish/<area>` branch. Never push `testflight-build` or `ipa-build`: both ship to players. A push to `native-swiftui` compiles only (the AltStore release is off behind the `ALTSTORE_RELEASE` repository variable).
- There is no Mac. To compile a branch: run the `native-ios.yml` workflow by hand with `which=launch` (build plus launch check, about 9 minutes on the Xcode 27 runner). To see screens: `which=screens`, then fetch the artifact by run id (the `screens` branch is one shared slot and is overwritten by every run).
- Before every push run `swiftc -parse` on changed app files where a toolchain is installed; it catches syntax errors without a Mac.
- One stage at a time, one area of files per agent, the lead integrates.
- No overrides and no patches. A package that introduces a replacement migrates every call site and deletes the old type in the same package; a forwarding shim may live at most until the end of the stage that introduced it, and that stage contains the package that deletes it. `DESIGN.md` 15.3 names the deleting package for every file.
- A stage is done when its proof (stage 0.3) exists, not when the code is written.

## What the map found (short)

1. Nothing arrives. No splash or title screen; tabs and every top-level change are hard cuts; pushes are the stock slide. A zoom transition is coded but its switch (`ledger.zoomOn`) is never set.
2. The day does not pass on screen. Next day is a 0.35 s ring, a main-thread freeze, then a blocking text card, six times a week plus a report card.
3. One popup shape serves about 200 places, so a bank notice, a hire, a deal and a trophy look the same. There are no toasts, and non-warning messages outside a confirmed action are silently dropped (`GameStore.swift:666`), so dozens of success messages never show.
4. Money never moves. `CountedFigure` shows the final value at once; the flying money chip fires from two places only.
5. Five haptic feels across 923 calls, several with the wrong weight (a successful hire and a loan approval get a selection tick), up to six in one frame at day close. Sound is seven stock system sounds, off by default.
6. Depth was removed on purpose (elevation, glass and shadows are no-ops), one brass accent carries every meaning, and one row shape is copied through nine components.
7. About 1,300 painted images are shown as small thumbnails. Home and company pages have no scene. The art has at least six clashing styles and some defects (captions burned into 141 item cells, grey shadows baked into cut-outs, seams in avatar layers).
8. Every trade shares one company template: a bakery, a bank and a car dealer look the same.
9. Founding a company, hiring, signing, selling a company, a board vote, a dividend, a level-up and game over have no ceremony.
10. Fluidity is limited by structure: one store observed at 375 sites, the day computed on the main thread, no 120 Hz key, tabs destroyed on every switch, full-size images decoded on the main thread.

## Stages

Order is by dependency first, then by how much each stage changes the feel.

| # | Stage | Decisions |
|---|---|---|
| 0 | Groundwork | 3 |
| 1 | Identity: look and sound | 4 |
| 2 | Motion and feel | 5 |
| 3 | Fluidity | 4 |
| 4 | The day loop | 5 |
| 5 | Events | 5 |
| 6 | First impression | 5 |
| 7 | Companies | 5 |
| 8 | Phone and apps | 5 |
| 9 | Rewards and store | 4 |
| 10 | Finish | 4 |

---

## Stage 0. Groundwork

Nothing the player sees; everything else stands on it.

Fixed work
- Build with Xcode 27 and the iOS 27 SDK (Apple warning ITMS-90725; required from April 2027). Done on the work branch: every job that compiles the app uses the `xcode-27` runner (commit `95f04e75`). Verified: build and launch check on Xcode 27.2 (run 1402). Not yet run on Xcode 27: screenshots, tours, IPA, TestFlight upload.
- Add `CADisableMinimumFrameDurationOnPhone: YES` to `native/App/project.yml` so ProMotion iPhones run at 120 Hz.
- Test hooks as launch arguments: open any screen, fire any game event, slow all animation by a factor, force Reduce Motion. Without these, events and animations cannot be captured on CI.
- Screenshot runs: fix the roughly 300 s wait for Home in Debug builds (the suite relaunches eight times, about 40 of its 75 minutes) and the reward popup that hid Bank, Stats, Insurance, Market and Luxury in the last run.
- Add shots for screens with no coverage: game over, World (election, president, donate, record), friends, chains, franchises, car dealer, joint ventures, contracts, paywall, auctions.
- Run the 15 `LedgerTests` unit tests in CI (no workflow runs them today).
- Install a Swift toolchain in the cloud environment (the path in `CLAUDE.md` does not exist) and correct `CLAUDE.md` and `native/README.md`, which still describe the old CI behaviour.

Decisions
- 0.1 Oldest iOS the game supports. Chosen: **iOS 18** (same phones as iOS 17: iPhone XR and later). Set `deploymentTarget.iOS: "18.0"` in `native/App/project.yml` for the polished update; the build in review stays as it is. One code path: `.navigationTransition(.zoom)`, `MeshGradient`, `TextRenderer`, `onGeometryChange`. Not chosen: iOS 17, 26, 27.
- 0.2 How polish reaches players. Chosen: **One finished drop**. Nothing is public until all stages are done and proven. All work stays on polish branches; the owner gets private TestFlight builds as stages finish (run `native-testflight.yml` by hand with `ref` set to the polish branch, only when the owner asks for a build). Do not merge to `native-swiftui` before the end. Not chosen: two waves, stage by stage, behind a switch.
- 0.3 How each stage is proven without a Mac. Chosen: **Filmstrips, the owner's phone and an in-game gallery**. (a) CI records each animation with `simctl io recordVideo` during a UI test and the video is cut into frame strips with ffmpeg and inspected; (b) each stage goes to the owner on TestFlight with a short checklist for feel, haptics and sound; (c) a hidden gallery screen inside the game (extend the existing `-popupGallery`) plays every animation, event moment, sound and haptic on demand, with a slow-motion switch. Mac minutes are billed tenfold on this private repository: batch proof runs per stage, not per commit.

## Stage 1. Identity: look and sound

One world, decided once, applied everywhere. Mock-ups: `board/world-*.html`, `board/type.html`. Published board: https://claude.ai/artifact/VTfS1mVd97dRpNiMJi9Jkf

Owner's references (four images sent 29 Nov, not stored in the repository): dark dashboard designs. What they share: a near-black ground; a grid of rounded cards of different sizes instead of a list of rows; hairline light borders and soft inner glow instead of flat fills; one vivid accent used with confidence (violet in three of them, green in one) plus a second highlight colour for badges (acid lime); charts that glow, with ringed dots; very large light-weight numerals with a small unit beside them; a clean modern sans; pill chips and round icon buttons; generous spacing. Mock-ups `world-violet`, `world-brass` and `world-skyline` follow them; `world-counting` is a contrasting direction drawn earlier.

Fixed work
- Give colour meaning: hold back colours for reward, rarity and danger so brass stops carrying everything. One rarity palette (three exist today) and one picture of gold (three exist).
- Bring the Store into the same world (today it has its own palette, corners and type).
- One icon language (today: 28 custom line glyphs, SF Symbols and painted icons are mixed).
- Replace the 268 by 479 blurred lake photo behind every screen.
- Repair art defects: captions on 141 item cells, baked grey shadows, 8-bit banding on 533 PNGs, avatar layer seams, rival logos on cream squares, the mixed-style trade icon set.
- Remove or wire the six cosmetic colour themes (nothing can select them today).
- One scale for everything (the zoomed-out, airy scale of 1.1), one set of five outline buttons, flat tonal cards under floating glass, and the bank card for net worth. The old kits are deleted in the stage's closing package, not carried into later stages.

Decisions
- 1.1 The look. Chosen: **Midnight Brass, drawn as liquid glass on black with the reference game's chat, a bank-card hero and an airy scale.** One decision with these parts (`DESIGN.md` 1 to 6 describe the result):
  - World. The card grid, glow and large light numerals of the owner's references in black and gold (`board/world-brass.html`): a near-black navy ground (#0B0D12) with warm glows, flat tonal cards (white at 7 percent, 1 pt hairline), brass-gold (#D6B889) as the single vivid accent, gains green, losses soft red, ivory text. Gold is a flat colour used as outline, line, text and tint, never as a solid fill and never as a gradient, except on the one bank card of a screen. Not chosen: Violet Pro, Aurora, The Counting House.
  - Surface. **Liquid glass on black** (decided 1 Dec after the first mock-ups looked dated): glass is only the floating layer (tab bar, toasts, chips, round buttons, the glass layer of buttons, sheets, morning card, moment and alarm cards; iOS 26 `glassEffect` in `GlassEffectContainer`, flat translucent fill below); content is flat on a darkened picture ground; glow on one thing per screen. The deployment target stays iOS 18 (decision 0.1).
  - Home. **Liquid** (`mockups/home-liquid.png`, `mockups/merged.png`): glass only on the floating layer, content flat, the net worth bank card as the hero.
  - Buttons. Every button is a capsule outline over glass, never a solid fill: main action = 1.5 pt gold outline, a very slight gold tint (brass at 10 percent) on glass and gold text, nothing moving across it (one per screen); secondary = the same outline at 1 pt, 6 percent tint; negative (Decline, Sell, Close) = red outline; postpone (Later, Not now) = soft blue outline; neutral = grey outline. Weighted press (sink to 97 percent, spring 0.30 / 1.0).
  - Reference look (1 Dec, owner's screenshots of another game, no clicker mechanics): **one chat system for every conversation** (decisions, hiring, pay talks, boards, tenders, suppliers, franchise, buyers, joint ventures, accountant and banker, Marketplace haggling, friends, player deals), flat tonal content cards, and menus that keep our own picture-and-figure design, not generic boxes.
  - Hero card. The net worth is drawn as an actual bank card (ISO 7810, 1.586 : 1, 300 by 189 pt on Home and Group and up to 340 pt in the Bank app, gold to dark gold with a fine specular sheen, chip, contactless mark, holder, a number line made of company count and level, expiry = season end, the Ledger mark) on Home, the Group tab and the Bank app.
  - Scale. Zoomed out and airy: type 40, 30, 18, 17, 15, 13, 12 (floor 11); margin 20, card padding 16, gap 12, section gap 32, row 52; card radius 18; button 40 (44 for the main action); icons 18 (tab bar 22); picture badges 40; at most 5 elements per card, 4 cards per section, at least 28 percent of each screen empty.
  - Welcome back. A returning player (away more than 30 minutes) first sees one screen that reports what happened while away in the online world (auctions, Marketplace sales, offers, expired decisions, gifts, messages, market and rival moves, server news) as a rolling net worth change, the first action needed, a real three-step loading checklist and a progress line, then Continue. There is no idle income, so it never shows earnings that time alone produced.
  - Cosmetics. Bank card skins and screen backgrounds are cosmetic categories in the same system as backdrops, flair and name plates, with five sources (a player level, a Season Pass tier, the Store for gold, normal chests, themed event chests); 12 skins and 12 backgrounds at launch from existing art and code.
- 1.2 The typeface that carries the money. Chosen: **Pro sans**: Plus Jakarta Sans for everything (one variable file, `PlusJakartaSans[wght].ttf`, 176 KB, OFL). Hero figures Light (300 to 400) with the currency sign at about 54% size and raised; labels 500 to 600, sentence case in pills; `.monospacedDigit()` on every figure (the default figures are proportional); Light only at 24 pt and above; each amount needs one accessibility label because the small sign is a separate run. Details: build notes in `board/type.html`. The mock-ups were drawn in Manrope; build in Plus Jakarta Sans.
- 1.3 How much new painted art. Chosen: **Moments only**: about 30 new paintings, one key image per family of game event (stage 5 lists the families). Screens keep code-drawn glow, charts and cards plus the best existing art inside cards. New paintings must match one style (the painted gold-trim props) and are generated only after the owner confirms the cost.
- 1.4 What the game sounds like. Chosen: **A crafted sound set**: a haptic language of about 20 Core Haptics patterns plus about 30 short sounds matched to the look (taps, coins, signature, stamp, till, alert). On by default, silent when the phone is on silent, one Sounds switch plus a volume. The owner approves every sound by ear; nothing is judged from here.

## Stage 2. Motion and feel

One motion kit that every screen uses. Demos: `board/motion-*.html`.

Fixed work
- A single named set of springs and durations; delete the dead helpers (`GoldPulse`, `StoreFloat`, `StoreSheen`, `PulseOnce`, `CountingNumber`, unused `OrgMotion` pieces).
- Fix `CountedFigure` so figures count on first appearance at display rate.
- Tabs: stop rebuilding the tab on every switch (`TabPager` `.id(tab)`), animate the change, glide the selected pill.
- Popup exits mirror their entrances; keep the bouncy entrance for real rewards only.
- Reduce Motion replaces movement with cross-fades instead of removing all animation; Low Power Mode keeps feedback motion and drops only decoration.
- Haptics: a vocabulary of about twelve feels on Core Haptics, one per kind of action and event; correct the wrong weights; never more than one per frame.
- Popups waiting in the queue must not play their entrance, haptic or confetti while hidden.

Decisions
- 2.1 Motion character. Chosen: **Weighted** (`board/motion-character.html`, option A). Recipe: spring 0.40 / 0.94 in, 0.32 / 1.0 out; popups rise 24 pt and scale from 0.96; press sinks to 0.97 over 90 ms ease-out and releases on spring 0.30 / 1.0; row contents stagger 35 ms; no overshoot anywhere except real rewards. Transform and opacity only.
- 2.2 Moving between screens. Chosen: **Grow from what you touched** (`board/motion-transitions.html`, option B). The tapped card or icon becomes the screen: `.matchedTransitionSource` plus `.navigationTransition(.zoom(sourceID:in:))` (iOS 18), with the name and figure travelling into the title and hero via matched geometry; an app icon floods its colour into the app header; Back shrinks home. Zoom spring 0.42 / 0.86, corner 12 to 0 pt, source colour holds to 40% then fades by 85%, page under scales 1.04 and dims 0.3. Tabs: pill glides on spring 0.38 / 0.92 and content cross-zooms 0.96 / 1.04 on spring 0.40 / 0.90. Remove the dead `ledger.zoomOn` flag and the 0.5 s app splash.
- 2.3 Touch: how controls answer a finger. Chosen: **Tiered by importance**. Small controls sink slightly and settle with a light tick. Main actions raise their gold tint under the finger and release with a firmer tap. Irreversible actions are held: a ring fills while the haptic climbs, then lands. About 12 distinct feels, one per kind of control, defined once in the haptic kit.
- 2.4 Money in motion. Chosen: **Rolling digits only** (`board/motion-money.html`, option A). Every money figure rolls to its new value: `.contentTransition(.numericText(value:))` inside `withAnimation(.spring(response: 0.5, dampingFraction: 0.82))`, changed digits staggered 30 ms from the right, a gain or loss colour flash (120 ms in, 480 ms out), and a small signed delta label that rises 12 pt and fades over 900 ms. No flying coins, receipts or ink anywhere in the game. Remove the existing money chip (`MotionFinance` money travel) or restyle it as the delta label.
- 2.5 Ambient life: what moves when nothing is happening. Chosen: **A living dashboard**. A breathing gold outline on the main action, pulsing chart end-dots, a slow sheen across the bank card face and rarity frames, sparklines that draw on, company cards showing small signs of activity (customers served, open or closed), and a tint that follows the game's time of day. Everything pauses in Low Power Mode, with Reduce Motion on, and off screen; no tilt effects. No button has a sheen or shine.

## Stage 3. Fluidity

Motion only reads as quality if frames are never dropped. Detail: `map/performance.md`.

Fixed work
- Images: decode off the main thread, downsample to display size, bound the caches; flatten and cache avatar heads (each small head composites six full layers today); stop keeping whole face sheets decoded.
- Stop app-wide redraws for small changes: publish only when something changed (`act()` always publishes and saves), no animated global publish for seen marks, no store writes in `onAppear` just before a push.
- `SegmentPager` builds every page at once; build the visible page and its neighbours lazily.
- Remove the live blur from the 89 app headers and the window colour-scheme flip during pushes into light apps.
- Popups register a frame late and render twice; fix the registration.
- Launch: parse content once and cache it; replace the bare spinner hand-off; move the save flush off the main thread and inside a background task.
- Instrument day advance, pushes, popups, image decode and launch with signposts so a regression is visible.

Decisions
- 3.1 How deep to rebuild the way screens observe the game. Chosen: **Per-field watching**. Move `GameStore` from `ObservableObject` with 28 `@Published` to the Observation framework (`@Observable`, read with `@Environment(GameStore.self)`, `@Bindable` where bound) so a view redraws only for values it reads. Do it once, before screens are restyled (about 375 sites). Each screen rebuilt in stages 4 to 9 gets a precomputed, `Equatable` summary struct so `body` never calls the engine. Keep one store; do not split it.
- 3.2 How the day is computed. Chosen: **In the background while the night plays**. `nextDay` runs detached on a copy of the engine (a value type) and the result is swapped in on the main actor; `act()` is blocked while `isAdvancing` so no write is lost; remove the fake 350 ms sleep. Requires a `Sendable` audit (`NeedsMemo` and friends) and the engine tests green on Linux before and after. No change inside the engine's rules.
- 3.3 How art reaches the screen. Chosen: **Right-size while running, and shrink the files**. One image loader: ImageIO thumbnail at the exact pixel size shown, decoded off the main thread, `NSCache` with a cost limit, a brass placeholder while loading; avatar heads flattened once and cached per look. Re-encode the shipped art: remove banding (533 palette PNGs) and baked grey shadows, opaque premises as JPEG or HEIC, target about half of today's 160 MB. Rewrite the deleted art scripts under `native/tools/` first.
- 3.4 How fluidity is measured. Chosen: **Timers in code, CI checks and a live overlay**. `OSSignposter` intervals on day advance, screen open, popup show, image decode and launch (Release builds too); `XCTOSSignpostMetric` and hitch metrics in one CI test to compare run to run; a frame-time and dropped-frame meter in the hidden gallery for the owner's phone.

## Stage 4. The day loop

The heartbeat: Next day, the night, the morning, the week. Detail: `map/day-loop-reports.md`, `map/shell-start-home.md`.

Fixed work
- Remove the fake 350 ms sleep and the forced waits (a normal day costs two taps and about 2.2 s of waiting today).
- Outcomes that need no answer become non-blocking (toast or in-place change) instead of a Done card.
- Draw the pieces that are computed and never shown (`paymentNotice`, `homeEvents`, `lastDayChanges`, `homeCliffhanger`).
- Decisions open the one chat (decision 4.5) and the old decision popups are deleted in the same stage.
- Fix the dead Inbox pinning, the silent Settings confirmations and the unreachable message layouts.

Decisions
- 4.1 What happens when the day turns. Chosen: **The day plays on Home**. No popup. On Next day: the grid dims to a night tint, the day ring advances one segment, each company card posts its result in place (figure rolls, card edge glows gain or loss), net worth rolls, the chart grows one point, the dawn tint returns. About 1.4 s, skippable with a tap, one distinct haptic and sound for the turn of the day. The background compute (3.2) must finish inside it; if it runs long the night holds on a breathing glow.
- 4.2 How the day's result is told. Chosen: **A morning card you swipe away**. After the day has played, a briefing card rises over Home with three or four tiles (profit today, best company, what is coming, what needs you), figures rolling. One swipe down or a tap outside dismisses it; no Continue button. Quiet days show a shorter card.
- 4.3 Week, month and year. Chosen: **A recap you scroll**. At week end Home hands over to a full-screen recap in the card language: headline figure rolls, then four to six cards reveal in a 35 ms stagger (best seller, biggest cost, team, cash runway, records broken with a gold flare). One swipe finishes it. Month and year add chapters; the year ends in a gold-covered annual report (replaces `AnnualReportView`).
- 4.4 Home as a living headquarters. Chosen: **The card grid, rearranging itself** (`board/world-brass.html`, `mockups/merged.png`). The net worth bank card, a chart card with range switch, this-week card with seven day slots, rewards card, company cards with premises picture and sparkline, Next day bar. Cards reorder and resize by what matters today (a company in trouble grows and moves up) with matched-geometry moves on the weighted spring. No edit mode.
- 4.5 Decisions and the Inbox. Chosen: **A decision card on Home opens a chat**. The card in the grid is the entry: the sender's face, the question, Reply and Later. Reply opens the one chat of the game (decision 1.1): the person's lines, the player's answer as a gold-outlined bubble, and the answers as full-width option cards with a consequence line. The outcome arrives as the person's next bubble, the status pill turns Resolved, and the Home card folds into its real outcome line (good or bad, with the matching haptic and sound); no popup, no Done card. Expiry shows as a thinning ring on the card. The Inbox keeps the whole thread.

## Stage 5. Events

Every family of event gets its own moment. Catalogue: `map/game-events.md` (62 events and families).

Fixed work
- Route each event to a family (money in, money out, a person joins, a person leaves, deal signed, deal lost, something breaks, law and authorities, a rival moves, weather, economy, rank and reward, debt and the end) and give each family one presentation.
- An answered decision reports its real result; a bad result is not a green Done card.
- Give a moment to what has none today: rich list, top ten, business awards, first year, company sold, startup exit, lost court case, scandal, storm damage, rival opening next door, fire, ransomware, strike, level-up reward.
- `RedAlertPopup` uses its real title; game over is a transition, not a hard cut, and counts the final worth.

Decisions
- 5.1 How loud each kind of event is. Chosen: **Four levels**. Toast (gold-edged pill at the top, about 2 s, never blocks, at most two stacked) for routine results; Card (in the Home grid, in its family style) for notable events; Moment (full screen with one of the 30 paintings, choreography, sound, haptic) for milestones; Alarm (full-screen red and gold, must be answered) for crises. Assign every event in `map/game-events.md` one level; build the toast (none exists today) and make `store.show` route to it instead of dropping messages.
- 5.2 Money events. Chosen: **The figure is the event**. The amount appears large, then the figure it changes (cash, net worth, a company's profit) flashes and rolls wherever it is on screen, with tick haptics and a tone that deepens with the size of the sum. Large payments get a gold-edged card. Cash running low turns the cash figure amber, then red (today the warning is invisible).
- 5.3 People events. Chosen: **Faces first**. Every people event leads with the person's portrait, large. A hire: the portrait slides into the team strip while headcount and wage cost roll. A leaver: the portrait fades to grey and slides out. A poaching offer: the rival's crest pulls at the portrait. Uses existing portraits; none of the 30 paintings go to people events.
- 5.4 Deals and milestones. Chosen: **The gold card moment** (`board/world-brass.html`, moment screen). A black glass card edged in glowing gold rises over the dimmed grid; the figure is huge and rolls; the two parties' crests are joined by a gold thread that draws in; a seal pill (Signed, Sold, Listed, Won) lands with a thud; gold dust and faint rays. One template, about eight layouts (contract, tender, sale, listing, exit, trophy, net-worth threshold, level or rank). The biggest milestones (company sold, listed, first million, rich list, awards, first year) add one of the 30 paintings behind the card.
- 5.5 Crises and the end of a career. Chosen: **Red and gold alarm**. The grid loses its colour, the affected card pulses red and moves to the top, then a full-screen alarm shows what happened, what it costs (figure rolling down) and the choices, with a heavy double-thud haptic and a low tone. Each crisis has its own title and glyph (no shared hard-coded title). Game over: the dashboard powers down card by card, the final net worth rolls to rest, a scrollable career summary follows, then New career. Bankruptcy and game over each take one painting.

## Stage 6. First impression

The first five minutes. Detail: `map/shell-start-home.md`, `map/new-company-startups.md`.

Fixed work
- One founding flow (three copies exist with duplicated commit logic) that ends in a real moment; today the success message is dropped and the player lands on a checklist.
- No main-thread stalls without feedback at New game, Continue, career switch.
- Online startup actions play their success cue after the server answers, not before.

Decisions
- 6.1 Launch and title screen. Chosen: **The gold line**. Cold start: a single gold line draws the Ledger mark on black, blooms, and the Home grid assembles card by card out of it, about 1.2 s, while content loads. The very first launch adds a title screen (mark, one line, Start) over drifting gold dust. Returning players go straight to their game; after more than 30 minutes away they first see the welcome back screen (decision 1.1). Replace the placeholder app icon to match.
- 6.2 Creating your character and choosing a trade. Chosen: **Your founder card is issued**. One founder card sits at the top and fills in as the player chooses (face, name, country, trade); choices are large picture cards below it with costs that roll. At the end the card is signed and stamped and becomes the profile card (`OwnPlayerCard`).
- 6.3 The founding moment. Chosen: **The company card is struck**. Hold to sign; on release the company's card is made on screen: the name sets in gold letter by letter, the crest lands, the start-up cost rolls out of cash, and the card travels into its place in the Home grid. The first company adds one painting behind it. One founding flow replaces the three existing ones.
- 6.4 The tutorial. Chosen: **Light the way**. The screen dims except the one card to use next, which glows gold with a single line of advice; acting moves the light on. No arrows or blocking overlays, skippable, and a first-week goal card on Home tracks progress. Replaces `CoachMarks` and `GuideMarks`.
- 6.5 Menus: settings, saves, paywall. Chosen: **Part of the game**. Settings are cards that demonstrate themselves (Sounds plays one, Haptics fires one); saved careers are cards with net worth, day and a small chart that grow open; the paywall is a gold membership card. No stock iOS rows, toggles, menus or pickers. Settings confirmations use the toast.

## Stage 7. Companies

Where the player spends most time. Detail: `map/company-*.md`, `map/group-ownership.md`, `map/chain-franchise-supply.md`.

Fixed work
- The Startups tab (found, build, launch, back, buy and sell shares) had no decision of its own: it follows the same languages (objects with gauges, a ring per escrow stage, the gold card moment for a launch or an exit, one order ticket shared with the Market).
- One container, row, selector and button set (six containers and six button styles are mixed across sibling tabs; two palettes).
- Engine work out of `body`: item and car price forecasts per drag tick, salary talk per slider tick, contract talk four times per redraw.
- One tender talk (three bid screens exist; it is a chat); confirm the two spends that skip confirmation.
- Bugs listed in the reports: discarded car price result, wrapping brand steppers, `cities[0]` crash, wrong copy, a failed sale shown as returned, duplicate confirm hosts.

Decisions
- 7.1 What makes each trade look like itself. Chosen: **A header that belongs to the trade**. Every company page opens with a hero card: the trade's picture from existing art (graded warm), the company crest, a status light (open, closed, at capacity) and one signature gauge per family of trade (covers served for food, vehicles out for haulage, build progress for software, cars on the lot for dealers, and so on for about ten families). The five tabs keep their structure.
- 7.2 People: team, hiring, negotiation, signing. Chosen: **A team you can see**. The Team tab is a wall of portraits (managers large, staff smaller, big teams grouped by role with counts), each with a mood ring and cost. Hiring is a short stack of candidate cards with skill gauges and asking pay. Hiring and pay talks are chats with the candidate or employee; a pay talk shows two figures sliding toward each other inside the thread. Hold to sign; the portrait joins the wall as the wage cost rolls. One hiring flow, one contract talk, no sheet on top of a sheet.
- 7.3 Things: equipment, premises, stock, pricing. Chosen: **Objects with gauges**. Each machine, vehicle and property is a card with its real picture, a wear or occupancy gauge that settles to its value and a status light. Servicing sweeps the gauge back up. Pricing is a slider over a live demand curve with customers and profit rolling as it is dragged (forecast computed off the drag path, not per tick in `body`), and a haptic tick when crossing cost and market price.
- 7.4 Power: group, boardroom, dividends, selling. Chosen: **The boardroom table**. A board meeting shows members' portraits around a table seen from above, seats sized by share; votes light seats gold or grey one by one while a tally sweeps to the 50% line. A dividend splits the profit figure into shares that roll to each owner's portrait. Selling a company is a buyer chat in which the bids climb as offer cards, then the gold card moment with a Sold seal and a painting. Board votes and joint venture meetings are chats with a vote card.
- 7.5 Empire: chains, franchises, supply. Chosen: **A map of your reach**. Chains and franchises open on a glowing network drawn in code (Canvas): each location a gold node sized by profit, lines running to suppliers. A new location drops in and lights up, a rule change ripples across the nodes, shipments travel along the lines as moving dots. No paintings.

## Stage 8. Phone and apps

Detail: `map/phone-core-bank.md`, `map/phone-outside-apps.md`, `map/market.md`, `map/world-online.md`.

Fixed work
- Opening an app is one move from the tapped icon, not a push under a 0.5 s splash.
- Purchases end the same way everywhere (today: success page, toast, or nothing; Luxury skips its confirmation; TechPro takes ten steps and ends with typing an account number).
- Prices that change show that they changed (Market uses the static sparkline; the 15 s live poll updates silently).
- One money formatter (six are in use); merge the duplicated offline and online election and president screens (about 400 lines) and fix their count bugs.

Decisions
- 8.1 The phone and opening an app. Chosen: **A phone home screen in gold**. It stays a phone home screen: one family of icons on tinted glass with live badges, the game clock and date, and small widgets at the top (bank balance, next bill, market mover). An icon grows into its app with its colour flooding the header (2.2); Back shrinks it home. Remove `AppLaunchSplash`.
- 8.2 Bank and money apps. Chosen: **A private bank in black and gold**. Balance as the bank card with its chart under it, accounts as cards, loans as cards with a repaid ring that fills, statements as a clean ledger with a running balance. A loan ends in a gold card moment (Approved) with the amount rolling into the balance. Transfers show both figures rolling in opposite directions. The forest-and-cream palette goes.
- 8.3 The brand apps. Chosen: **One language, each brand its own accent and signature**. All use the dark glass cards; each has its own accent colour, logo, opening layout and one signature interaction (AirStay: a photo opens into its listing; TechPro: a basket that fills and a three-step checkout; Luxury: a slow showroom with sheen; Marketplace: haggling in the chat; Auctions: a live bid ladder; Atlas: shield segments that lock). Every purchase ends the same way: hold to pay, the amount rolls out of cash, a receipt card. The light palettes and the window colour-scheme flip go.
- 8.4 Market and live prices. Chosen: **A trading floor that moves**. Each price change rolls its digits and flashes gain or loss, charts extend live, a ticker band runs under the header, and the day's close plays as a closing bell with prices settling row by row. Placing an order: a slider with the cost rolling, hold to place, a Filled seal. One order ticket replaces the four existing ones.
- 8.5 World, news, rankings, friends. Chosen: **Rooms with their own light**. Each World room keeps its own accent on the same dark glass and grows open from its tile. Votes and decrees get small drawn moments (a ballot folding into the box, a seal on a decree). News is a front page with real hierarchy and stories sliding in. In Rankings the player's row slides past those overtaken while the rank rolls. Gifts travel to the friend's avatar. No world map.

## Stage 9. Rewards and store

Detail: `map/profile-cosmetics-store.md`, `map/day-loop-reports.md`.

Fixed work
- The box opening is the best motion in the game and plays silent inside a generic dialog, shows the rarity early and replays in full every time; fix all three.
- Gold and cash count and travel when earned or spent.
- Replace stock iOS controls that show through (Menu, Toggle, PasteButton, ProgressView).
- Legendary item loops look for clips that do not exist; add them or remove the feature.

Decisions
- 9.1 The Store's look. Chosen: **Louder on purpose**. The same card shapes, lettering and motion as the rest of the game, with gold as the base, but more colour and energy: vivid rarity colours (one set), bolder offer cards, livelier sheen. It must still read as the same game: no separate palette file, no 4 pt corners, no italic capitals.
- 9.2 Box opening and reveals. Chosen: **Today's opening, finished**. Keep the existing opening (video clips, gas, sparks, flip) and complete it: full screen on a black stage instead of inside a dialog; hold to open while the haptic climbs; sound added; the rarity colour held back until the last beat; the reward figure rolls into the balance; a short version from the second box on; ten boxes revealed as a fan of cards in order of rarity.
- 9.3 Profile, avatar, wardrobe, cabinet. Chosen: **Your founder card, alive**. The profile opens on the founder card (6.2), large, with a level ring and trophies as a gold strip. The wardrobe shows the avatar tall with outfits changing as the player swipes. A Customise screen equips the bank card skin and the screen background. The cabinet is a wall of lit niches, each collectible in its own spotlight, new ones glowing.
- 9.4 Goals, missions, season pass. Chosen: **A track you travel**. The season pass is a gold track of tiers with a marker that moves as XP rolls. Claiming lifts the reward off the track; its figure rolls into the balance or it lands in the cabinet. Goals are cards with a ring that fills; finishing one stamps it and it folds into a tally. Claim all plays as a quick cascade. No Done dialog.

## Stage 10. Finish

Fixed work
- Every screen has designed empty, loading, error, locked and first-time states.
- Delete the dead code named in the reports that no earlier stage touched.
- Confirm the sweep of the bypasses (193 direct fonts, 105 hex colours, 101 raw corner radii) was done by stage 1's closing package, and add the guard.

Decisions
- 10.1 Empty, loading and locked states. Chosen: **Designed for the main screens, shared elsewhere**. About 40 main screens each get their own empty state (a gold line drawing, one line of text, one action), card outlines that shimmer while loading, and locked features as frosted cards saying what unlocks them and how close the player is. Smaller screens use one shared set of three components.
- 10.2 Accessibility: Reduce Motion, text size, VoiceOver. Chosen: **Full parity**. Reduce Motion gets a designed cross-fade version of every moment. Layouts hold at the largest text sizes (cards reflow to one column). Every figure and control has a spoken label. Gold-on-black text meets contrast. No extra in-game accessibility settings.
- 10.3 Consistency sweep. Chosen: **Sweep, then a guard in CI**. Check that every one-off font, colour, corner and spacing value is a token (stage 1's closing package replaced them), delete the dead code that remains, then add a CI check (it also fails on any file in the deletion list of `DESIGN.md` 15.3 that still exists) (a script over `native/App/Ledger`) that fails the build when a new one-off appears.
- 10.4 Final proof and release. Chosen: **Full check, then the owner's sign-off**. Every screen screenshotted on Xcode 27 and compared with the mock-ups; feature tours and engine tests passing; a scripted 30-day play recorded as filmstrips; then the owner plays a TestFlight build against a short checklist per stage. Only after sign-off are release notes written and the build submitted.

## Open points for the owner

- The build Apple is reviewing (1.0.0, build 3) is the unpolished game. When the polish is signed off, decide whether it goes out as an update or replaces the build in review.
- The 30 paintings are generated only after the owner confirms the tool and the cost.
- Every sound is approved by ear by the owner; none can be judged from the build machine.
- Mac minutes are billed tenfold on this private repository; proof runs are batched per stage.

## Change log of rulings

Decisions are history here; the decision lines above state the result. Each ruling is folded into `DESIGN.md` and the specifications as if it had always been so.

- 30 Nov. 49 decisions chosen (0.1 to 10.4).
- 1 Dec, surface. 1.1b Liquid glass on black replaced the glossy gold-gradient look; 1.1c Liquid Home chosen over the glass-card and native versions.
- 1 Dec, buttons. 1.1d chose a gold glass fill for the main action. Replaced later (below).
- 1 Dec, reference look. 1.1e: decisions open a chat; flat tonal content cards; menus keep our own picture-and-figure design; no clicker mechanics.
- Latest rulings, all part of decision 1.1:
  1. Hero card is an actual bank card (`MBBankCard`, 1.586 : 1, 16 pt radius at 350 pt, gold-to-dark-gold with a fine specular sheen, chip, contactless mark, holder, company count and level as the number line, expiry = season end, Ledger mark). It replaces the net worth card, the group value card and the Bank balance hero. The gold gradient exists only here, once per screen.
  2. Zoomed out and airy: displayFigure 40, heroFigure 30, cardFigure 18, title 17, headline 15, body 13, caption 12 (floor 11); margin 20, card padding 16, gap 12, section gap 32, row 52; card radius 18; button 40, main action 44, touch target 44; icons 18, tab bar 22; picture badges 40; at most 5 elements per card, 4 cards per section; at least 28 percent of every screen empty. It replaced the 78, 56, 46, 48 and 52 pt hero values and the older paddings.
  3. One chat system for all conversations (`MBChatScreen` and its parts). It replaced the card-only reading of 4.5, `MBPayTalk` as a sheet, `SpeechLine`, `SheetSteps` talk sheets and the popups used for conversations. The Home decision card stays only as the entry.
  4. Buttons: every gold solid button became the gold outline over glass (main action) or a 1 pt outline (secondary); negative red, postpone soft blue, neutral grey. It replaced 1.1d's gold glass fill. No solid gold fill anywhere.
  5. Integration rule (process): no overrides or patches; each package migrates every call site and deletes the old type in the same package; a shim lives at most to the end of its stage, which contains the deleting package; the CI guard also fails on any file of the `DESIGN.md` 15.3 deletion list that still exists.
  6. No shine on buttons. The 6-second diagonal shine of ruling 4 was removed before it was built: a button is the outline, the tint and the label; the sheen survives only on the bank card face and on rarity frames.
  7. Smaller bank card: 300 by 189 pt (chip 30 by 23, net worth figure 26) on Home and Group, up to 340 pt in the Bank app; it replaced the 350 by 221 pt first size.
  8. Welcome back screen (`MBWelcomeBack`): the first screen after a return of more than 30 minutes, reporting what happened while away online. It replaced the return recap popup and its 15 minute threshold.
  9. Card skins and screen backgrounds as cosmetics (`MBCardSkin`, `MBGroundSkin`), five sources, 12 and 12 at launch, equipped in Profile and shown to friends.
