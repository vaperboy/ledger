# Slice map: world-online

Files: `Features/World/*` (11 files) and `Features/Online/*` minus TermsView, AccountSettingsGroup, SignInButtons. Paths below are relative to `native/App/Ledger`.

## Overview

The World app (reached from the phone home grid via `PhoneAppScreen.swift:94`, behind `LevelGuard(.government)`) is the most art-directed part of this slice: each government page has its own palette (`WorldKit.swift:17-59`: civic navy/gold, pledge parchment, ballot paper white, oval burgundy, shadow black/amber, docket grey), serif display type, and a few fictional props (official-ballot rule lines, a hazard stripe, a rotated QUASHED stamp, case numbers). That fiction stops at static styling. There are almost no animations in the whole World folder: page changes are hard cuts, dials and bars are drawn at their final value, the treasury number never rolls, and every real game event (vote cast, candidacy filed, donation, rates set, crime started) ends with the same `Haptics.success()` plus the generic `store.outcome` popup. The one animated thing is `CivicHoldButton`'s linear fill.

The two tabs that are not government, Countries and People, drop the fiction entirely. Countries reuses Market `LedgerRow` lists. People (`WorldAroundView`) is a stack of generic `CardSection`s on `Theme.*` colours sitting inside the civic palette, so it looks like a settings page pasted into a themed app.

Online (Friends, Player profile, Report, Invite card, Link reward banner) is built from `OnlineGroup` (caps label, `Card`, hairline rows, footer). That is a grouped-table form, iOS Settings in the game's colours. The only transition in these files is the link-reward banner sliding down (`LinkRewardBanner.swift:34,41`).

Admin is a tool, summarised once at the end.

---

## WorldApp (shell and tab host)
- File: `Features/World/WorldApp.swift:24` (screen)
- Reach: Phone home, World app icon. Three tabs: Government, Countries, People, through `WorldTabBar` (`SegmentedPill`, :15) and a swipeable `SegmentPager` (:65). Government tiles open full-screen "pages" (`WorldSection`, :7).
- Looks like: `CivicHeader` (round back button, title "World", subtitle that changes per tab, :49-55), then the pill and the paged content, capped at 760pt wide, on `.outsideScreen(.civic)` (:69).
- Motion: the tab pages slide through `SegmentPager` (TabView `.page`, `Design/SegmentPager.swift:25-37`, `Motion.quick`). Opening a government page (`page = p`, :76) has no `withAnimation` and no transition. The view at :36 swaps `tabs(e)` for `pageView` in an `if`, so the header and tabs vanish and a page with a different palette and colour scheme snaps in. Some pages flip from dark to light (`.pledge`, `.ballot` and `.docket` set `isLight`), so the status bar and the whole screen invert in one frame. The comment at :35 ("only the page below slides") is false: nothing slides. Back works through `swipeBackEnabled(canStep:step:)` (:39), also a hard cut.
- States: if the world read is missing on the Government tab, `EmptyState` "The state's books did not open" with Try again (:79). Politics pages are wrapped in `LevelLockScreen` when politics is locked (:105-107). The President and Record pages are never locked. No first-time state.
- Reads as web: a URL-router-style `if page != .overview` swap with no spatial relation between the tile and the page it opens. The subtitle text changes with no crossfade.
- Signature moment: tapping a tile zooms it into its page (matchedGeometry on the tile glyph and card) while the palette dissolves from navy into that page's paper or burgundy, like walking from the treasury hall into a room.
- Performance: `.task(id: world.isLive(online))` calls `store.ensureWorld()` (which can write state) and a server refresh on each live flip. OnlineElection and OnlinePresident then refresh again with `force: true` on appear (`OnlineWorldScreens.swift:102,533`), so every open makes two network refreshes.
- Effort: M

## WorldOverview (Government tab)
- File: `Features/World/WorldApp.swift:110` (tab)
- Reach: World, Government tab (the default).
- Player does: reads the treasury, money supply and tax rates; opens Donate, Election, President's desk or Record through a 2x2 tile grid (:169-177); taps "Off the books" (:401) to reach the crime screen.
- Looks like: a hero card (:133) with a gradient fill, gold hairline, a 40pt serif treasury balance and three stats. Below it: four `CivicTile`s; a "Tax rates" section with two static 270-degree `CivicDial` arcs (:276-279); a President card with an initials circle and a promise checklist; an Inflation list of mint events with "Show all" (:346); a Prices card with a `CivicSpark` line (:378); and "Treasury, latest" with five rows. All sections use the same `section()` helper (:413): a label above a 16pt rounded card with a 1pt border.
- Motion: none of its own. `CivicTile` taps fire `Haptics.tap()` (`WorldKit.swift:335`) plus `PressableStyle`. "Show all" toggles `showAllMints` with no animation, so the list jumps (:346). Dials and the sparkline render at their final value. The treasury balance (:142) does not use the app's existing `moneyFlash`/`LiveFigure` (`Design/Motion.swift:157`), so it never rolls.
- States: live loading shows a ProgressView row "Opening the shared world" (:212, :259); failure shows text plus "Try again" (:208, :255). Empty mints: "No new money has been added" (:348). Empty treasury: "No money has moved yet" (:389). Vacant office has a "Go to the election" CTA. No first-time explainer of what the World app is.
- Reads as web: seven stacked same-shaped bordered cards of label/value rows, like a dashboard template. "Off the books" is a faint caption row under a ledger table, so the game's most dramatic door (crime) is the least visible thing on the screen. The President card is built twice (`livePresidentCard` :220 and `presidentCard` :293, with duplicated initials helpers at :335 and `OnlineWorldScreens.swift:42`).
- Signature moment: the treasury as a vault counter. The balance rolls up digit by digit on open and after each week. A mint event stamps "+X" in caution amber and the dials sweep to the new rate. The price sparkline draws left to right.
- Performance: `priceCard` computes `GovInflation.index` for up to 26 weeks in `body` on every render (:369). `CivicSpark` uses a GeometryReader (cheap here). `r` is memoised (`cachedWorldRead`), which is good. The view observes both `ServerWorldStore.shared` and `GameStore`, so any store publish re-renders all seven cards.
- Effort: M

## CivicTile, CivicDial, CivicSpark, CivicStepper, CivicTag, CivicAmountField, CivicHeader, CivicPage (component kit)
- File: `Features/World/WorldKit.swift:173-353` (component)
- Purpose: the shared visual kit for every government page. `CivicPage` is a ScrollView with a 760pt cap. `CivicStepper` is a −/+ capsule with `Haptics.choose()` on each step (:268, :274). `CivicAmountField` is a decimal-pad field with a serif 26pt amount.
- Motion: only the stepper haptics. The dial trim is static (:221). Stepper value text changes with no `contentTransition(.numericText)`. Tile press uses `PressableStyle`.
- Gaps: the dial has no needle, ticks or range labels, so it reads as a progress ring. The stepper glyphs are text "−"/"+" with no press depth. The amount field has no currency formatting while typing, and `CivicWords.number` strips every non-digit, so "1,000.50" parses but "-" is silently dropped.
- Signature moment: the dial as a brass gauge with tick marks that swings with spring overshoot when the rate changes, and the stepper clicks like a detent.
- Effort: S

## CivicHoldButton (hold-to-confirm)
- File: `Features/World/CivicHoldButton.swift:3` (component)
- Used by: StandForm confirm (`ElectionScreen.swift:435`), OnlineStandForm (`OnlineWorldScreens.swift:477`), ShadowScreen confirm (`ShadowScreen.swift:285`).
- Looks like: a 54pt capsule outline with a tint fill growing left to right inside a `GeometryReader` (:17), and the label "Hold to stand" / "Hold to start it", which becomes "Done".
- Motion: `withAnimation(.linear(duration))` fill on press (:40) and `.easeOut(0.2)` drain on release (:42), both respecting Reduce Motion. `Haptics.tap()` on press-down (:39) and `Haptics.warning()` on completion (:50). Completion plays a *warning* haptic even for standing for office, a positive civic act. There is no ramping haptic during the hold, and no visual pop on completion: the label swaps to "Done" with no transition.
- States: `done` never resets. If the action fails (`StandForm.submit` sets `confirming = false`, :454), the view is torn down, so this is fine there. In `ShadowScreen.go` a failure returns to the list.
- Signature moment: per fiction. For standing, a wax seal presses down as the fill completes. For crimes, the capsule fills like a fuse with rising haptic ticks and a hard thud at the end.
- Effort: S

## DonateScreen
- File: `Features/World/DonateScreen.swift:8` (screen)
- Reach: World, Government, Donate tile (politics-locked).
- Player does: types an amount or taps 1/5/25% chips, taps Give, gets an inline confirm, and the gift lands on the public roll.
- Looks like: a parchment (`.pledge`) card titled "What this does not buy" with three dash lines, then the amount field, chips, and a primary button. Below it, "Roll of donors": a bordered list of up to 30 rows (name and date, amount in burgundy serif).
- Motion: chip tap `Haptics.choose()` (:78). Give swaps for `confirmBar` in an `if` (:58) with no transition: the button turns into two buttons in one frame. On success: `Haptics.success()` (:116) and the `outcome` popup. The new donor row appears with no insertion animation, and the field clears.
- States: empty roll "No one has given yet. The first name goes at the top." (:131), which is good copy. The blocked reason is shown by `PrimaryAction`. No first-time state.
- Reads as web: a checkout form with a confirm step. The fiction (pledge, roll of honour) is only in the copy and the palette.
- Signature moment: on "Yes, give", a coin drops from the amount field into a slot, the treasury figure ticks up in the header, and the donor's name is inked onto the top of the roll with a pen-stroke reveal.
- Performance: `r.gov.donations.reduce` runs on every render (:122). The list is small and capped at 30.
- Effort: S

## ElectionScreen (offline election)
- File: `Features/World/ElectionScreen.swift:8` (screen)
- Reach: World, Government, Election tile (politics-locked). Offline only; online uses `OnlineElectionScreen`.
- Player does: in nomination, stands (opens `StandForm`) or withdraws. In voting, taps a candidate box, then "Cast my vote" in an inline bar. After the count, sees the winner.
- Looks like: the strongest fiction in the slice. A white ballot-paper palette, a 4pt black rule, the tracked caps "OFFICIAL BALLOT", a serif title, and a 4-step progress (Nominate, Vote, Count, Result) with filled circles and checks (:60-81). State blocks are 4pt-corner outlined boxes. The candidate table has black rules between rows and a square checkbox per row (:182). Vote bars are a flat 8pt rectangle (:207-217).
- Motion: the candidate tap gives `Haptics.choose()` (:225) and the check glyph appears instantly. The vote bar appears and disappears in an `if` with no transition (:40). Cast gives `Haptics.success()` (:267) and the outcome popup; there is no ballot animation. `standing` swaps the whole screen for `StandForm` with no transition (:32). The step indicator does not animate between phases. Vote bars have no grow-in.
- States: with no election, the steps all read grey and the time line explains. No candidates means the ballot is hidden (:39), so in nomination with zero candidates the page has no "no one has stood yet" line (the online version has one, `OnlineWorldScreens.swift:122`). The "cannot vote" and "voted" states are text only. Withdraw has no confirmation, although the fee is not refunded (:115, :271).
- Reads as web: the tick is a SwiftUI glyph popping in, and the confirm is a two-button bar under the table, which makes it a radio-list form.
- Signature moment: marking the box draws a hand-drawn ink X stroke by stroke (trim animation). "Cast my vote" folds the ballot and slides it into a ballot box glyph with a paper thunk haptic. At the count, bars fill in order and the winner's row gets a stamped "ELECTED".
- Performance: `citizen` (:18) calls `GovernmentBridge.citizen(e.state, r.world)` each time it is read. It is read in `nominationBlock`, `votingBlock` and `ballotPaper` per render. `r.gov.tally()` and `hasVoted` are recomputed in `ballotPaper` per render. GeometryReader sits in each candidate row (:208).
- Effort: M

## StandForm (offline nomination form and confirm)
- File: `Features/World/ElectionScreen.swift:305` (flow-step, two steps)
- Reach: ElectionScreen, "Stand as a candidate".
- Player does: writes a manifesto (counter, hard limit), toggles up to 3 promises (transfer tax, gains tax, price support) with steppers and a trade menu, gets live realism errors, then Continue. The confirm page has four bullet consequences and a hold-to-stand button.
- Looks like: caps section labels, a 1.5pt black-bordered text box, promise cards with iOS `Toggle`s (:368), steppers, and a `Menu` for trades. The confirm page is a bordered bullet list plus the hold button.
- Motion: none between form and confirm (`confirming` swap, :340). Promise card expansion when toggled on (:372) has no animation. The stepper gives `Haptics.choose()`. On submit: `Haptics.success()` (:455) and an outcome popup.
- States: blocked reasons cover eligibility, realism and cash (:330-335). Errors are shown inline in red. The manifesto may be empty.
- Reads as web: a literal form with system Toggles and a Menu dropdown.
- Signature moment: the confirm page shows the filled nomination paper. On hold completion the candidacy fee counts out of your cash and a "FILED" stamp lands with a thud.
- Performance: the `blocked` computed property calls `GovernmentBridge.citizen` and `problem()` for every draft on each render. `e.supportTrades()` builds an array per render (:407).
- Effort: S

## PresidentScreen (offline President's desk)
- File: `Features/World/PresidentScreen.swift:8` (screen)
- Reach: World, Government, "President's desk" tile. Not politics-locked.
- Player does: everyone sees the seat (holder, term, promises kept), price supports and Decisions. The president also gets the "New rates" desk (±1 point steppers, a cooldown block) and a "New price support" desk (trade menu, % stepper, weeks stepper, budget field).
- Looks like: an "oval" burgundy and gold palette, a hero seat card with a gradient, and then four same-shaped `desk()` cards (:241) holding rows, steppers, `CivicTag` status pills and a `Menu`.
- Motion: stepper haptics only. On success `Haptics.success()` (:128, :184) and an outcome popup. The rates do not visibly change on the card. `.onChange(of: r.gov.policy)` re-seeds the steppers (:47) with no animation.
- States: vacant office has copy. "No price support yet." and "Nothing has been decided yet." are text-only empties. The cooldown appears only as a blocked reason. A non-president sees the seat plus two lists, which makes for a thin page.
- Reads as web: an admin control panel. Setting national tax rates, the most powerful act in the game, is a stepper and a primary button.
- Signature moment: signing an executive order. Tapping "Set the new rates" slides a decree card up, the president's initials sign across it in a stroke animation, and the two rate dials on the Overview sweep to their new positions when you return.
- Performance: `r.gov.supports.reversed().filter` and `pending.filter` run in body. Fine at this size.
- Effort: M

## RecordScreen (convictions and watchlist)
- File: `Features/World/RecordScreen.swift:7` (screen)
- Reach: World, Government, Record tile. Not politics-locked.
- Player does: "My record" shows bans (Trading, Office, Voting with Free or Barred-until tags), a case count, and case cards. "Watchlist" shows the publicly named grave offenders.
- Looks like: a grey "docket" palette, monospaced caps ("CASES", "CASE No. 0007"), and case cards with fact rows. Quashed cases get a rotated green "QUASHED" outline stamp (:130-137). Watchlist entries have a 64x76 grey mugshot placeholder with a person glyph (:178-183).
- Motion: tab buttons give `Haptics.choose()` (:38). The selected background jumps with no `matchedGeometryEffect` and the content swaps instantly (:21). The stamp is static.
- States: a clean record has a "A clean record" card. Empty watchlist: "No one is on the list." The mugshot is always the same placeholder glyph, never the player's avatar or look. A hand-rolled segmented control duplicates `SegmentedPill`, which the World tab bar uses.
- Reads as web: tabs and a card list. The case card is close to a document, but nothing makes it feel like a court file.
- Signature moment: a new conviction arrives as a manila case file that slides in and stamps "GUILTY". A quash animates the QUASHED stamp slamming down with a slight bounce, and the ban tags flip from red to green.
- Performance: `banEnd` re-filters `justice.own` per scope (three times per render), and `justice.barred` runs per row. Small.
- Effort: S

## ShadowScreen (Off the books: crime routes and dirty tricks)
- File: `Features/World/ShadowScreen.swift:8` (screen plus a 4-step flow: list, target, warning, confirm)
- Reach: World Overview, the faint "Off the books" row in "Treasury, latest" (`WorldApp.swift:401`). Politics-locked.
- Player does: picks a company (chips), sees running routes (Stop), picks a route (severity tag) or a dirty trick (cost line). A trick asks for a target name (free text plus up to 6 rival suggestions). A full-screen warning ("This is a crime.") follows, then a GAIN/RISK consequence table, then hold-to-confirm.
- Looks like: a black and amber "shadow" palette with an 8pt `HazardStripe` under the header (:36, :357). Rows are 12pt cards with a serif title and a chevron. The warning card has a 40pt warning glyph. The consequence table has GAIN/RISK labels.
- Motion: chip `Haptics.choose()` (:114), row `Haptics.tap()` (:153, :180), target pick `Haptics.choose()` (:214), stop `Haptics.tap()` (:353). The hold button is described above. Step changes swap content and header with no transition (:37-48). The hazard stripe is static. A completed crime gives only an outcome popup: no "money laundering in" moment, and no "traced!" alarm when `out.detected` is true (:343-344).
- States: no open company gives a one-line text with no CTA (:47). No rivals gives a caption explaining that tricks are unavailable (:98). A full or banned route is dimmed to 0.45 with only an accessibility hint and no visible reason (:171-173).
- Bugs and oddities: tapping a route row calls `issueWarning`, which mutates the save through `store.act` (:237) just to browse the warning. Backing out leaves a warning token issued. The target step is a free-text `TextField` ("Name"), although the code knows the valid targets; a typo is accepted and the trick lands on nothing ("if it is a company in this game", :315).
- Reads as web: a legal-disclaimer wizard. The fiction calls for a back-alley deal and the screen is a terms-acceptance flow.
- Signature moment: the hazard stripe scrolls slowly like tape when a route is running. Starting a route makes a sealed envelope slide across the table and the stripe flicker. If a trick is traced, the screen flashes red with a siren haptic pattern.
- Performance: `world` (:29) calls `GovernmentBridge.world(e.state)`, which decodes the government from the save (`WorldKit.swift:77` says so), every time it is read. `listPage` reads it once and `routeRow` reads it again for each of the 5+ routes (`world.justice.barred`, :151). `trickTargets` (:31) runs `e.rivalMarkets()` and is read in `listPage` and `targetPage`. `trickRow` computes `trickCost` per row per render. This is the heaviest body in the slice; it should use `store.cachedWorldRead` and memoise.
- Effort: M

## GovernmentNewsSection (component on the News screen)
- File: `Features/World/GovernmentNewsSection.swift:5` (component)
- Reach: Phone, News app, government source (`Features/Phone/NewsView.swift:92`).
- Looks like: a source caption, a lead story (tone kicker in caps, 26pt serif headline, date), then up to 39 dated rows with serif text, and an "Open the World app" link.
- Motion: none. Press style only on the link.
- States: "No announcements yet." Tone colour only.
- Reads as web: it is the strongest newspaper treatment here, but it has no masthead, art or seal.
- Signature moment: a government seal watermark behind the lead story, and a new announcement slides in at the top like a press wire.
- Performance: `store.cachedWorldRead ?? engine.worldRead()` (:11) falls back to a full decode on a cache miss. The 40-row `ForEach` in a non-lazy VStack is acceptable at this size.
- Effort: S

## WorldCountriesPage (Countries tab)
- File: `Features/World/WorldCountries.swift:7` (tab)
- Reach: World, Countries tab.
- Looks like: a `MarketHero` ("Your reach": "Home only" / "N countries"), "Your countries", then region groups of `LedgerRow`s (flag emoji, name, population, currency, tax, demand note). It is a borrowed Market list sitting on the civic palette.
- Motion: none beyond row press. Tapping pushes `CountryPage` through `navigationDestination` (the system push).
- States: no empty state is needed. There is no map.
- Reads as web: a directory listing of ~19 countries as table rows. A world business game with no map or globe anywhere.
- Signature moment: a stylised world map header with your countries lit in gold and pins for your companies. Tapping a region scrolls the list and pulses the pins.
- Performance: memoised `mk.countries` (good). Filtering and `Set` region sorting run in body. Fine.
- Effort: L (if a map is added), S otherwise

## CountryPage
- File: `Features/World/WorldCountries.swift:70` (screen)
- Reach: Countries tab, a country row. Also reached from Market routes.
- Looks like: `.appScreen` chrome (the standard app nav, not the civic header), a `MarketHero`, a 3x2 `FigureRow`, "Yours here" rows with trade thumbnails, "Cities" (top 12), and a sticky bottom "Open a company here" (a Menu when several companies can expand).
- Motion: menu item `Haptics.tap()` (:156). System pushes. Nothing else.
- States: "Unknown country" `EmptyState`. A blocked open shows "No company of yours can start here yet". City rows are not tappable.
- Reads as web: a country profile as a spec sheet. The flag is an emoji in the title.
- Signature moment: a passport-stamp header. The flag and country name stamp in on arrival, and "Open a company here" unfolds a pin dropping onto the city you pick.
- Performance: `MarketData.cities(...)` and `MarketData.expanders(...)` run unmemoised in body, and `e.state.companies.filter` runs each render.
- Effort: M

## WorldAroundView / WorldPeoplePage (People tab)
- File: `Features/World/WorldCountries.swift:172` (tab), wrapper at :58
- Reach: World, People tab.
- Player does: reads how they are seen; asks a contact for a favour (relationship >= 64); calls in or keeps favours and promises; views the ownership tree, presence by city, and circles of influence.
- Looks like: five `CardSection`s with `Theme.accent/inkSoft/ivoryFaint/gold` colours (:192-269). These are not the civic palette `P`, although the parent applies `.outsideScreen(.civic)`, so the tab is visibly off-palette next to Government. It uses `.font(.caption)` system styles mixed with `textStyle`, its own padding (18 vs `Theme.Space.page`), and `QuietButtonStyle` buttons. There are no avatars for people.
- Motion: on an action result, `Haptics.success()` or `warning()` and a toast (:176-177). No list animation when a favour is called in and the row disappears.
- States: "You know nobody in business yet." `What you own`, `Where you are` and `Circles` have no empty states (an empty ownership list renders a blank card). `report(nil)` shows "No game is open."
- Bugs and smells: `if var e = store.engine` (:183) is a needless mutable copy of the whole engine. `e.worldImage()`, `peopleYouKnow()`, `favours()`, `mapInfluence()`, `mapOwnership()` and `mapPresence()` all run in `body` unmemoised, on every store publish while the tab is on screen, and the pager keeps neighbouring pages alive. The relationship threshold `64` is a magic number in the view (:215).
- Reads as web: an untitled settings dump. The densest social fiction in the game (favours, debts, circles) is shown as key/value rows.
- Signature moment: circles of influence drawn as concentric rings with contact avatars orbiting, and calling in a favour pulls an avatar inward along its ring.
- Effort: L

## ServerWorldGate (online loading and error gate)
- File: `Features/World/OnlineWorldScreens.swift:50` (component)
- Looks like: a ProgressView and the caption "Opening the shared world" in a 240pt-tall frame, or an `EmptyState` with Try again. When data is present, a red stale note above the content (:64).
- Motion: none. Content pops in when it loads, with no crossfade.
- Signature moment: the civic dome glyph draws itself as a loader.
- Effort: S

## OnlineElectionScreen
- File: `Features/World/OnlineWorldScreens.swift:81` (screen)
- Reach: as ElectionScreen when `world.isLive(online)`.
- The layout is a copy of the offline ElectionScreen (sheetHead, steps, blocks, ballot rows, voteBar, rules), roughly 250 duplicated lines. Additions: candidate level, conviction count, turnout, "No one has stood yet."
- Motion: same as offline. `Haptics.choose()` (:305), success or warning on cast (:344-345), and warning on a withdraw failure (:355). `.task` forces a refresh (:102). No transition into `OnlineStandForm` (:92).
- Bugs: `phase()` has no "counted" case (:106-114), so the "Count" step is never lit online. `noElectionLine` shows "You hold" or the name. Withdraw has no confirmation. Cast clears `pick` before the network call, so the vote bar disappears with no in-flight state; only `.disabled(world.busy)` covers the button, which is already gone.
- Signature moment: as offline, plus a live turnout counter ticking while voting is open.
- Performance: GeometryReader per candidate row (:288).
- Effort: M (best done together with the offline version, as one shared ballot component)

## OnlineStandForm
- File: `Features/World/OnlineWorldScreens.swift:376` (flow-step)
- Same structure as StandForm, with two drafts only (transfer and gains) while the label reads "PROMISES, UP TO 3" (:431). The manifesto limit is hard-coded at 300 (:386). Hold to stand (:477). `Haptics.warning()` on failure (:498), `success()` (:503).
- Gaps: no in-flight state after the hold completes. The button reads "Done" while the network call runs, and on failure the form returns silently to the form with a toast.
- Effort: S

## OnlinePresidentScreen
- File: `Features/World/OnlineWorldScreens.swift:510` (screen)
- Seat card, "New rates" desk (president only), "Rates in force" card. The cooldown is not shown up front ("the server refuses a change that comes too soon", :607), so the player learns about it only after trying.
- Motion: `Haptics.success()` or `warning()` on set (:629, :632). No visible rate change on the card.
- Signature moment: as offline, with the decree seal.
- Effort: S

## FriendsScreen
- File: `Features/Online/FriendsScreen.swift:6` (screen)
- Reach: Profile, Friends row (`Features/Profile/ProfileView.swift:147`); Joint venture partners (`Features/Companies/JointVenturePartners.swift:61`). Uses `.appScreen` chrome.
- Player does: searches by name or code (300 ms debounce, :189), shares their own code (`ShareLink`), accepts or declines incoming requests, cancels sent ones, opens friend profiles, sends a once-a-day gift (centre sheet), and sees the weekly race and shared goal (`FriendPlayGroups`).
- Looks like: an `OfflineNote`, then `OnlineGroup` sections ("Find a player", "Requests", "Sent", "Friends"). Each section is a caps label, a card of hairline-separated `PlayerRow`s (40pt avatar, name, subline) with small buttons, and a footer. When signed out, the whole screen is `AccountSettingsGroup`.
- Motion: gift tap `Haptics.tap()` (:160). Search shows a system spinner in the field (:55). Accept, decline, add and cancel each open a `confirmAction` popup (`OnlineConfirm.swift:4`). On confirm, `GameStore.runConfirmed` (`Core/GameStore.swift:731-739`) plays `SoundCues.play(.paymentOut)` (when sounds are on), because the async online call has not "told" anything yet. Accepting a friend therefore plays the *payment out* sound. The lists then reload, and rows jump with no insertion or removal animation.
- States: loading uses `OnlineWaiting` (a spinner that becomes a retry after 12s). Failed shows `OnlineListState`. "No friends yet. Search above to add one." "Nobody found." A failure while data is shown appears as red caption text at the bottom (:44), far from the action that failed.
- Reads as web: the textbook grouped-table settings form. Requests use button pairs. The confirm popups say "If you do this, ..." for something as light as sending a friend request.
- Signature moment: accepting a request makes two avatars slide together and clasp, a handshake card, with a soft success chime, and the new friend's row drops into the Friends list with a spring.
- Performance: non-lazy `ForEach` over friends inside a card. Fine for tens, poor for hundreds. Each `act` reloads the overview and re-runs the search (:204-205).
- Effort: M

## FriendPlayGroups (weekly race and shared goal)
- File: `Features/Online/FriendPlayViews.swift:4` (component)
- Looks like: "Weekly race", up to 8 ranked rows (position number, gold for the top 3, growth %), an optional "Claim N gold" row; "Shared goal", a sentence, a 5pt `ProgressLine`, a count, and a claim button.
- Motion: claims give `Haptics.success()` (:82, :90) and a `store.tell` toast. The race has no podium and positions do not animate when they change. The progress line does not fill on appear.
- States: "Add a friend to start a race." (fewer than 2 entries). The goal group is hidden entirely when there is no goal. No loading state: it is empty until `FriendPlayModel` refreshes.
- Reads as web: a leaderboard as a table, and claiming gold is a small button.
- Signature moment: a three-step podium for the top three with avatars. Claiming the race reward bursts gold coins into the wallet counter.
- Effort: M

## GiftChoices (centre sheet)
- File: `Features/Online/FriendPlayViews.swift:96` (sheet)
- Reach: FriendsScreen, Gift.
- Looks like: a popup with a caption and a list of `ChoiceCard`s (piece name, label). No art of the piece, although these are cosmetics.
- Motion: none. Choosing sends immediately (no confirm) and the sheet closes. Success is a toast (`GiftSender`, :124). If sending fails the item is put back, and the error lands in the Friends failure caption.
- States: "Your cabinet is empty. Open a box in the Store..." with no button to the Store. There is no loading state while `StoreSession.load()` runs (:113).
- Signature moment: the chosen piece wraps itself in paper and ribbon and flies off the top of the sheet toward the friend's avatar.
- Performance: non-lazy list of the whole cabinet (could be large).
- Effort: S

## PlayerProfileView
- File: `Features/Online/PlayerProfileView.swift:3` (screen)
- Reach: many places: Friends, news, rankings, marketplace, suppliers, joint ventures, competitors, deep link (`Core/Online/OnlineWiring.swift:62`).
- Looks like: a `PlayerCard` header (shared `Design/PlayerCard.swift`), then "Companies and how they are doing" (`OnlineCompanyList`, the first 3, "All N" link), then a vertical stack of full-width buttons for the relation (Add / Cancel / Accept and Decline / Remove / Unblock), Block (tertiary, red), and Report.
- Motion: retry `Haptics.tap()` (:73). Each relation change goes through a confirm popup and then a reload. The button stack swaps in place with no animation. The fallback card shows while loading, and the real one replaces it with no crossfade.
- States: fallback card from known data (:61-66), a 12s timeout with retry (:186-208), blocked text, privacy notes. A spinner while loading. Most states are covered. Report sends with `try?` and shows "Report sent" even if the request failed (:53-54).
- Reads as web: a profile page with an action-button column at the bottom.
- Signature moment: the player card arrives as a dealt trading card that flips from back to front when the full profile loads, with the backdrop look sliding in behind it.
- Effort: M

## ReportSheet (centre sheet)
- File: `Features/Online/PlayerProfileView.swift:222` (sheet)
- Looks like: a radio list using SF Symbols `largecircle.fill.circle` / `circle` (:237). This is the only place in the slice using system symbols for selection; elsewhere the slice uses `GlyphView`. Optional note field, then a `PopupFooter`.
- Motion: `Haptics.tap()` on a reason (:233). Nothing else.
- Effort: S (functional, a utility surface)

## FriendCompaniesView
- File: `Features/Online/PlayerProfileView.swift:256` (screen)
- One `OnlineGroup` with `OnlineCompanyList`. Each company row has "Visit" and "Trade" buttons (`OnlineKit.swift:166-171`) that both just open *your* Market tab (`store.openMarket(tab:)`), not the friend's company. They look like deep links but are generic, which is misleading.
- Motion: `Haptics.tap()` on Visit and Trade.
- Effort: S

## InviteAcceptCard
- File: `Features/Online/OnlineKit.swift:180` (component, on ProfileView)
- Reach: arriving through an invite link (`online.pendingInvite`).
- Looks like: an `OnlineGroup` "Friend invite" with a looked-up `PlayerRow`, an "Add <name>" line with a chevron, and "Not now".
- Motion: none. It disappears on dismiss with no transition. "Looking up the invite" is a static line with no spinner.
- Signature moment: an envelope opening that reveals the inviter's card.
- Effort: S

## LinkRewardBanner (overlay)
- File: `Features/Online/LinkRewardBanner.swift:3` (overlay, mounted at `Features/Root/RootView.swift:40`)
- Looks like: a top-anchored card on the passport palette: a gold achievement glyph in a circle, "N gold added", a caption, and a drop shadow.
- Motion: the only bespoke transition in the slice: `.move(edge: .top).combined(with: .opacity)` (:34) driven by `.animation(Motion.arrive, value:)` (:41), with a Reduce Motion fallback. It auto-dismisses after 7s (:35-38). `Haptics.tap()` on dismiss (:11). No haptic or sound on *arrival*, and the gold amount does not count up.
- Signature moment: coins tumble into the glyph circle and "N gold" rolls up with `numericText`.
- Effort: S

## PlayerRow, ProfileAvatar, OnlineLine, OnlineGroup, OfflineNote, OnlineCompanyList, HallOfFameMark, PlayerBackdropTile (component kit)
- File: `Features/Online/OnlineKit.swift:8-178`, `Features/Online/PlayerLookArt.swift:13`
- `ProfileAvatar` (:8) is an initials circle in 8 fixed colours, and its `colours` table sits in this file. `PlayerRow` picks `PlayerBackdropTile` or `PlayerAvatar` (:60-64). `ProfileAvatar` is not used in these files (it may be dead here; grep before removing).
- `PlayerProfile.subline` "seen" time is computed from `Date()` at render time and never refreshes.
- `SupplierOwners` (`PlayerLookArt.swift:26`) is a cache of profiles, not UI.
- `HallOfFameMark` is a small gold glyph with no shine.
- Effort: S

## Admin (AdminApp, AdminScreen, AdminAccessView, sections): summary entry
- Files: `Features/Online/AdminApp.swift:6`, `AdminScreen.swift:3`, `AdminAccessView.swift:3`, `AdminModel.swift`, `AdminGiftSections.swift`, `AdminOtherSections.swift`, `AdminStoreSections.swift`
- Reach: Settings, Administrator access (`Features/Phone/SettingsView.swift:41`), then the Admin phone app. Admin accounts only.
- A "control" palette with a horizontal capsule section picker (`withAnimation(Motion.quick)`, `AdminApp.swift:77`), cards, fields, a rule editor with a slider and an expand transition (`AdminScreen.swift:173,194`), and confirm popups for every change. Haptics on almost every button. Utilitarian by design; no polish needed beyond palette consistency. `AdminAccessView.entry` tells the user to type the code in the Store, and there is no link to get there.
- Effort: S (leave as is)

---

## Cross-cutting

1. **No transitions between World pages or flow steps.** `WorldApp.page`, `ElectionScreen.standing`, `StandForm.confirming`, `DonateScreen.confirming`, `ShadowScreen.step`, the `RecordScreen` tabs and the Online equivalents are all bare `if` swaps with no `withAnimation` or `.transition`. Palette changes between light and dark pages flip the colour scheme in one frame. One shared "civic page transition" (tile zoom plus palette crossfade) and one "flow step" transition (push with paper slide) would fix six screens.
2. **Every game event ends in the same generic beat:** `Haptics.success()` plus `store.outcome(...)` or `store.tell(...)`. That covers a vote, candidacy, donation, rates, price support, crime and gift. None of these events has an animation of its own.
3. **Haptic vocabulary is thin and sometimes wrong.** Only `tap`, `choose`, `success` and `warning` are used. `CivicHoldButton` completion fires `warning` for positive acts (standing for office). Online confirmations route through `runConfirmed`, which plays `SoundCue.paymentOut` for friend requests (`Core/GameStore.swift:737`). No `SoundCues` call sites exist in these files.
4. **Money never moves on screen.** The app has `moneyFlash` and `LiveFigure` (`Design/Motion.swift:157-175`), but the treasury hero, donor amounts, the candidacy fee, gift gold and race gold use static `Text`.
5. **Offline and online duplication.** `ElectionScreen` vs `OnlineElectionScreen`, `StandForm` vs `OnlineStandForm`, and `PresidentScreen` vs `OnlinePresidentScreen` repeat about 400 lines of identical layout: the steps view, ballot rows, vote bar, seat card, `desk()`/`section()` helpers, and two `initials()` functions. A polish pass on one will drift from the other unless they share components first. The online side has small bugs (no "Count" phase, "UP TO 3" with 2 drafts).
6. **Three visual dialects in one app.** Government pages use `OutsidePalette` plus `CivicPage`/`CivicHeader`. Countries and CountryPage use Market `LedgerRow`/`MarketHero` and `.appScreen` chrome. People uses `CardSection` with `Theme.*` colours. Friends and Profile use `OnlineGroup` (a settings card) with `.appScreen`. Sibling tabs inside one app do not look like one game.
7. **Repeated whole-state work in body.** `GovernmentBridge.world(e.state)` (a save decode) in `ShadowScreen.world`; `GovernmentBridge.citizen` in Election and StandForm; unmemoised `WorldAroundView` derivations (six engine calls); `MarketData.cities/expanders` in CountryPage; `rivalMarkets()` in ShadowScreen. Everything should go through `store.memo` or `cachedWorldRead`. GeometryReader sits in each ballot row (both election screens) and in `CivicHoldButton`.
8. **No art anywhere in World.** No map, no seal, no portraits: watchlist mugshots are a placeholder glyph, presidents are initials circles, and people have no avatars. Country identity is an emoji flag. The palettes and serif type carry the fiction alone; one illustrated asset per page (treasury seal, ballot box, oval desk, court stamp, world map) would do more than any animation.
