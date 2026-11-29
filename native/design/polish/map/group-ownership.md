# Group and ownership: polish map

Slice: the Group tab (home, structure tree, people, suppliers), the per-company "entity" page (Overview / Boardroom / Money), boards and board meetings, dividends, ownership and selling, joint ventures with friends, shares in other players' companies, player-to-player deals, and player groups (trade associations).

All paths are relative to `native/App/Ledger`.

## Overview

The slice is the money-and-power end of the game, and it looks like settings pages. Almost every surface is a vertical stack of `textStyle(.label)` captions, `KeyFigures` / `FigureRow` strips, `Card`s, hairline-separated rows and full-width `PrimaryButtonStyle` buttons. Nothing has art: no table, no building, no certificates, no money. Faces show up only in `ThinPersonRow`, `ThumbnailView` and `PlayerAvatar` rows.

Motion is close to zero:
- Built-in: `PressableStyle` press scale, `SegmentPager` page slides (a `TabView` page style), `LiveFigure`'s `.numericText` on two value figures (GroupHome.swift:86, GroupEntityPage.swift:70), one `Motion.quickAnimation` on tree expand (GroupStructureTab.swift:73) and on "show all countries" (EntityAbroad.swift:39), and one linear progress bar in the board meeting (GroupBoardroom.swift:345).
- No `.transition`, no `matchedGeometryEffect` and no `phaseAnimator`/`keyframeAnimator` anywhere in the 28 files.
- No sound call site in the slice. The only sound on these flows is the generic `SoundCues.play(.paymentOut)` in `GameStore.runConfirmed` (Core/GameStore.swift:738), which fires for any confirmed action. Sounds default to off (Design/SoundCues.swift:23).
- Haptics are `Haptics.tap/choose/success/warning` on nearly every button. That is the whole feedback vocabulary.

The three big-money moments (selling a company, a board vote, a dividend) all end in a generic outcome popup or toast. A dividend payment has no moment at all inside this slice.

Two findings affect correctness, not only polish:
1. **Non-warning `store.show` calls outside a confirm action are dropped.** `GameStore.show` (Core/GameStore.swift:666-673) only appends to `outcomeCapture`, which is set only inside `runConfirmed` (Core/GameStore.swift:732-736). Every `show(..., tone: "good"/"n")` made outside a confirm dialog, or from an async `Task` after one, goes nowhere. Affected call sites in this slice:
   - online company sale success (CompanySaleSection.swift:72)
   - "Take it off the market" (CompanySaleSection.swift:159)
   - buyer counter-offer results `.agreed` / `.stretched` / default (CompanySaleSection.swift:217, 218, 221)
   - dividend policy set (GroupEntityMoney.swift:114 via `settle`)
   - BoardProposal `.applied` (JointVentureMeetings.swift:377)
   - SaleToPlayersCard (PlayerDealsViews.swift:140)
   - server-route franchise apply (PlayerDealsViews.swift:92 when reached from the async Task at :78)
   - PlayerCompanyOfferSheet `sendOnline` and `buy` (PlayerDealsViews.swift:291, 370)
   - deal answers that need no question (GroupEntityDeals.swift:108)
   Warnings work because `show` routes "warn"/"bad" to `tell`, which makes a toast.
2. **Dead code:** `BoardVoteLines` (GroupBoardroom.swift:364), `PopupChoiceRow` (GroupBoardroom.swift:411) and `PlayerCompanyOffers` with its `PlayerCompanyOfferSheet` (PlayerDealsViews.swift:149-383) have no references in the app. `GroupAddDestination.club` (GroupAddMenu.swift:8, routed at GroupView.swift:50) has no menu row, so `ClubMarketView` cannot be reached from Group.

---

## The three big-money moments, beat by beat (as built)

### A. Selling a company (NPC buyers)
1. Group tab → tap a company card in the structure tree (`StructureRow` onOpen → `GroupStructureTab.perform`, GroupStructureTab.swift:100). `Haptics.tap` → `store.push(.entity…)` (GroupView.swift:42). Standard navigation push.
2. Entity page → tap "Money" in `GroupSectionBar` (`Haptics.choose`, GroupTabs.swift:55). The page slides via the TabView pager. The 1.5pt accent underline jumps with no slide (GroupTabs.swift:72).
3. Money tab: the "Profit and loss" strip, a dividend box, the label "Owners and sales", then a `SegmentedPill` Owners/Sell/Offers (GroupEntityDeals.swift:19). Tap "Sell". The content swaps instantly with no transition (GroupEntityDeals.swift:20-24).
4. `CompanySaleSection`: the caption "Your part is worth about", then a plain `Text` display figure (CompanySaleSection.swift:23, not a `LiveFigure`), then the full-width "Sell or go public…" button (`Haptics.tap`, :32). The "Other players" glass card sits beneath it.
5. `CompanySellSheet` opens as a `.centerSheet(category: .medium, tone: .investment)` (CompanySaleSection.swift:41):
   - a caption line
   - a `LedgerSlider` from 10 to 100% in steps of 5
   - `SegmentedChoice` Auction / Go public / Offers, listed in that order while the default is Offers (CompanySellSheet.swift:55)
   - a one-line blurb
   - four `PopupRow`s: Likely price, Fee and tax, You get, You keep
   - one primary button
   The figures change with no numeric transition.
6. Primary button → `PendingAction` confirm (tone `.investment`, icon `chart.pie`, destructive for auction/IPO; CompanySellSheet.swift:99). Confirm → `startSale` → `Haptics.success`, the message is captured, `dismiss()` (:103-105). `runConfirmed` then plays `.paymentOut` if sounds are on and shows the outcome popup "Start · X is on the market. Watch the offers come in."
7. Weeks pass. Offers appear in `listed()` (CompanySaleSection.swift:132):
   - a long header sentence
   - for auctions, a `KeyFigures` strip (Round, Reserve, Top bid)
   - a hairline list of offers: buyer name, an accent price, the note, and compact `DecisionChoices` "Accept…", "Talk to the buyer", "Decline"
   Nothing marks a new offer arriving: no badge, no slide-in.
8. Optional "Talk to the buyer" → `BuyerTalkSheet` (:165):
   - a buyer-name figure
   - a `KeyFigures` strip (They offer, Mood, Open until)
   - the transcript as "You: …" / "Buyer: …" text lines
   - two QuietButton questions
   - an `AmountField` with +3/+8/+15% chips
   - "Ask X for your share"
   Counter results `.agreed` / `.stretched` / default are dropped (finding 1). Only "refused" and "walked away" reach the player as toasts. "Sign at X…" dismisses, then re-asks (:226).
9. "Accept…" → `askToSell` → confirm "Sell X?" with a three-sentence consequence paragraph and the button "Sell for X", destructive (:57). Confirm → `CompanySale.accept` → `Haptics.success`, the captured line "X is sold to Buyer." → the generic outcome popup, plus `.paymentOut` if sounds are on.
10. Aftermath: the company leaves `GroupEntities.build` because it is no longer `isLive` (GroupTabs.swift:135). The `GroupEntityScreen` under the popup most likely falls to `EmptyState("This company is no longer in your group")` (GroupView.swift:71). The player's biggest sale ends on an empty-state page, with no cash arrival animation and no change to the Group value figure in view.
- Online buyers (`acceptOnline`, :61): the success message is dropped. The player gets a haptic and nothing else.
- Auction "Hammer now at X" is a `QuietButtonStyle` text button (:128): no gavel, no rounds visual.

### B. A board vote
1. Entry: the red badge on the Group home "Overview" tab (GroupHome.swift:25) and on the entity "Boardroom" tab (GroupEntityPage.swift:38-42), or the "N board decisions waiting" tile in the Overview "Decisions waiting" list (GroupHome.swift:119-139). Its glyph is `Glyph.achievements`, a trophy-like icon for a board decision. Tap → push the entity on Boardroom.
2. Boardroom tab (`BoardroomContent`, GroupBoardroom.swift:29):
   - `BoardTable`, "At the table": member rows with 32pt avatars, a gold "Chair" chip and dashed-circle "Open seat" rows (GroupEntityBoard.swift:50-56)
   - the rule caption
   - "Could be invited" rows with initials avatars
   - `BoardDecisions`: a "To decide" label and a display-size "N points" (GroupBoards.swift:67)
   - emergency cards with a warning `IconCircle` and `DecisionChoices`
   - read-only decision cards ("If it passes / Cost now / Risk")
   - a "Call a board meeting" block with a full-width "Call the meeting" button (GroupBoards.swift:87)
3. `BoardMeetingScreen` is pushed (GroupBoards.swift:77). The joining phase (GroupBoardroom.swift:264):
   - the text "Waiting for the shareholders to join."
   - a system `ProgressView` filled in 20 steps over 4 seconds with `withAnimation(.linear(duration: 0.2))` (:341-346)
   - up to six text rows "Name … 40% · Waiting…" that switch to "Joined" as the bar passes each `arrives`, a hard text swap
   No faces, no seats. With no other shareholders the phase is skipped.
4. Question phase (:276):
   - "Question 1 of N", the title, the effect, the advisor reason, a hairline
   - text rows "Name … 25% · Here/Away"
   - `DecisionChoices` "Vote yes" / "Vote no"
   Voting calls `voteOnBoardPoint` and fires `Haptics.success` (carried) or `.warning`. Every row's status text flips at once to "Voted yes/no". A coloured result line appears. There is no tally, no 50% line and no sequence: the share-weighted vote is invisible.
5. "Next question" (`Haptics.tap`) → the next question swaps in with no transition (:297).
6. Summary: the "Meeting closed" headline, 6pt gain/caution dots with ruling lines, and "Close" (:307-321).
- No sound at any beat. The only art is an optional `LookKit.boardBackdrop` cosmetic behind `appScreen` (:260).
- Joint-venture boards (friends) differ. `JointVentureMeetingsView` cards → "Vote" → `JVVoteSheet` with an Against/For/Abstain `SegmentedPill` per item → "Cast my votes" → `Haptics.success` + toast "Votes recorded" (JointVentureMeetings.swift:209-221). Results show later as `StockArrow` + "Passed. …" captions (:121-126). Partners voting in other players' companies use the same pattern in `PartnerMeetingSheet` (JointVenturePartnerShares.swift:412).
- Emergency decisions: confirm "Decide: X?" (destructive) → `pickEmergency` → `Haptics.success` + `store.outcome` (GroupBoards.swift:136-145).

### C. Paying a dividend
1. Setting the policy: Money tab → `dividendBox` ("Dividends · Name" label plus one `SettingsTableRow` "Dividend policy · Mid") appears only when outside owners exist and the company is not listed (GroupEntityMoney.swift:26-27, 56-69). The same row appears again inside `CompanyOwnershipSection` under the Owners pill on the same tab (CompanyOwnership.swift:136-141), even at 100% ownership.
2. `DividendPolicySheet` (GroupEntityMoney.swift:72) shows four `ChoiceCard`s: None/Low/Mid/High, each with a one-sentence blurb.
   - Solo owner: tapping calls `setDividendPolicy` through `store.settle`. The confirmation is dropped (finding 1). The selected card flips and the sheet stays open.
   - Joint venture: the sheet's content is swapped in place, with no transition, for `BoardProposalSheet` (:83-85) and `BoardChoiceFooter` (two full-width primary buttons, "Decide now" tinted loss). Choosing one → `Haptics.success` + toast.
3. A one-off JV dividend: `JVCallSheet` "Dividend" `ChoiceCard` → a `LedgerSlider` up to `maximumDividend` → "Add to next board meeting" / "Decide now" (JointVentureMeetings.swift:247-259).
4. The payout itself is booked by the engine each quarter. Nothing in this slice shows it happening. The only trace is the caption "Last payout €X on profit €Y" (GroupEntityMoney.swift:59-61), or "Passed." on a JV history card. There is no coin split to owners, no "your share" figure and no sound.

---

## Surfaces

### GroupView (Group tab root)
- **File:** Features/Companies/GroupView.swift:6. **Kind:** screen.
- **Reach / do:** Group tab of the phone shell. It hosts a NavigationStack, the "Group" title, `GroupHome`, and the add menu.
- **Looks:**
  - A left-aligned `.title` "Group" at 44pt min height (:37-40).
  - The navigation bar is hidden. The background is `ledgerBackground()`.
  - No header art or group crest.
- **Motion / feedback:**
  - `Haptics.tap` on entity pick (:42).
  - Add menu: `centerSheet`. Picking a row closes the sheet and pushes the destination after a hard-coded `asyncAfter(0.35)` (:27). The push races the sheet's dismiss animation.
  - `.id(store.rootToken(.group))` (:17) rebuilds the whole tree when the tab is re-tapped. No transition.
- **States:** no engine gives a blank VStack (:15). There is no first-time state for "you own one shop".
- **Why it reads as a web page:** a page title over a tab strip over scrolling cards, like a dashboard. Nothing tells the player this is their holding company.
- **Signature moment:** a holding-company "brass nameplate" header. The player's group name is engraved and the group value ticks underneath. Re-tapping the tab sweeps back to it.
- **Perf:** `rootToken` id reset rebuilds the whole subtree.
- **Effort:** S.

### GroupEntityScreen / EntityBreadcrumb
- **File:** GroupView.swift:55 and :82. **Kind:** screen and component.
- **Reach / do:** pushed per entity (chain or company). The breadcrumb reads "Group › Name".
- **Looks:** `StructureCrumbs` on the palette ground. The breadcrumb duplicates the back button and the name already shown in `GroupEntityPage`'s header (GroupEntityPage.swift:51-63): two back affordances and the name twice.
- **Motion:** system push plus `swipeBackEnabled`. None custom.
- **States:**
  - Missing entity: `EmptyState(Glyph.group, "This company is no longer in your group")` (:71). This is what the player is left on after selling (beat A10).
  - Line 70 has a stray `}            } else {` layout: dead formatting.
- **Why it reads as a web page:** web-style breadcrumbs inside an iPhone game.
- **Signature moment:** after a sale, replace the empty state with a "SOLD" plaque. The company nameplate is stamped and slides off, then the view auto-pops to Group with the card collapsing out of the tree.
- **Perf:** `EntityBreadcrumb` builds or reads the `GroupEntities` list only to ignore it (`crumbs(e, list)` never uses `e` or `list`, :100).
- **Effort:** S.

### GroupHome + GroupSectionBar
- **Files:** GroupHome.swift:15; GroupTabs.swift:26. **Kind:** tab and component.
- **Reach / do:** under the Group title. The tabs are Overview / Projects (conditional) / People / Suppliers, paged by `SegmentPager`.
- **Looks:**
  - Text tabs with a 1.5pt accent underline and a `RedBubble` badge.
  - A `ViewThatFits` fallback turns the bar into a horizontally scrolling strip with gradient edge masks (GroupTabs.swift:35-48).
- **Motion:**
  - `Haptics.choose` on tab tap (GroupTabs.swift:55). `Motion.quickAnimation` scrolls the selected tab to centre (:47).
  - The underline appears and disappears with no slide, because it is a conditional overlay per cell with no `matchedGeometryEffect` (:72).
  - Page swipe comes from the TabView pager (Design/SegmentPager.swift:26-35).
- **States:** a badge only on Overview, summing board decisions.
- **Why it reads as a web page:** the underline-tab pattern of a web dashboard. The same bar is reused for the entity page and player groups, so every section looks the same.
- **Signature moment:** the underline glides between tabs as a brass slider (matchedGeometry). The badge pops in with a seal-stamp bounce when a decision arrives.
- **Perf:** `GroupHome.body` computes `GroupWaiting.count` (boardKey + boardOpenDecisions) for every entity (GroupHome.swift:24). `GroupOverviewTab.needsYou` repeats the same loop (:107). The TabView pager may build neighbouring tabs: the People tab's heavy body runs when Overview is visible.
- **Effort:** S.

### GroupOverviewTab (hero, Add, tree, Decisions waiting)
- **File:** GroupHome.swift:55. **Kind:** tab.
- **Reach / do:** default Group tab. Read the group value, add a company, open entities, act on waiting decisions.
- **Looks, top to bottom:**
  - Hero: the label "Group value" or "Group value before loans"; a display `LiveFigure` (:86); a change line "▲ 12% +€40k in 30 days"; a `KeyFigures` triple (Your account / Profit this month / Staff); a 44pt `Sparkline` (:97); `GroupBrandLine`.
  - A `LedgerRow` "+ Add to group" (:67).
  - `GroupStructureTab`.
  - "Decisions waiting" tiles: card, trophy glyph, "N board decisions waiting", chevron (:119-139).
  - `PartnerSharesSection(.decisions)`.
- **Motion:** `LiveFigure` numericText on value change (Design/Motion.swift:171). `Haptics.tap` on tiles. The sparkline appears static. None else.
- **States:** "No history yet" / "No change" text from `GroupFmt` (GroupTabs.swift:168-169). There is no first-time state for one company; the tree is hidden when `nodes.count <= 1` (GroupStructureTab.swift:26), so a new player sees the hero, the Add row and nothing else.
- **Why it reads as a web page:** a KPI header plus a list of cards, the layout of an analytics landing page. "Add to group" is a settings row, not an action.
- **Signature moment:** the sparkline draws itself left to right on appear while the value counts up from last session's figure. A day's change "drops" onto the figure like a ledger entry.
- **Perf:** `needsYou` loops over all entities each body. `keyFigures` reduces over the list (fine). It falls back to `engine.teamOverview()` (:64) when the memo misses.
- **Effort:** M.

### GroupAddMenu
- **File:** GroupAddMenu.swift:12. **Kind:** popup.
- **Reach / do:** "Add to group" → a center sheet with two rows: "New company" and "Apply to franchises".
- **Looks:** two text rows with a 1pt top divider and a chevron, titled "Add to group".
- **Motion:** `Haptics.tap`. The push is delayed 0.35s (GroupView.swift:27).
- **States:** none needed. The `.club` destination has no row (dead path).
- **Why it reads as a web page:** a two-item action list with no visual of what you are founding.
- **Signature moment:** two charter cards ("Found a company", "Take a franchise") fan out. The picked card stamps and flies into the push.
- **Perf:** none.
- **Effort:** S.

### GroupStructureTab (ownership tree)
- **File:** GroupStructureTab.swift:6. **Kind:** component (the main Overview content).
- **Reach / do:** Overview. A hero card shows the Control/Influence/Passive `StructureSplitBar` and three Chips, plus a "N managers · you run N yourself · N decisions waiting" caption (:112-132). Below it, indented `StructureRow`s with expand chevrons (:86-89). Rows with problems are auto-expanded once (:52-70).
- **Looks:** cards in a VStack, with indentation of `depth * Theme.Space.l` only. No connector lines, so it does not read as a tree.
- **Motion:** expand and collapse run in `Motion.animate(Motion.quickAnimation)` (:73), but rows insert with the default fade: no transition, no chevron rotation in `StructureRow`. `Haptics.choose` on toggle and `Haptics.tap` on open (Design/StructureKit.swift rows).
- **States:** hidden when there are two or fewer nodes, with no placeholder.
- **Why it reads as a web page:** a nested list or file browser. The control split is a stacked bar with legend chips.
- **Signature moment:** a live org chart. Connector lines are drawn from "You" to each holding. Expanding a chain unfolds its stores like filing cards dealt from under the parent. The control bar fills as stacked share certificates.
- **Perf:**
  - `rows(nodes)` is computed twice per body (:24, :29).
  - `hasKids` scans all nodes per row (`nodes.contains`, :80), which is O(n²).
  - `engine.companyLogoID` and `engine.state.company` run per row.
  - `structureTree` and `groupMgmt` are memoised (good).
- **Effort:** M.

### GroupPeopleTab
- **File:** GroupHome.swift:159. **Kind:** tab.
- **Reach / do:** Group → People. Staff, managers and wages; executive posts; a group office list; per-entity blocks of exec, company and board-seat rows. These open `ManagerSheet` or `TeamSlotSheet` in a center sheet, or the entity page.
- **Looks:** a `KeyFigures` triple, `ExecutivePosts`, then label-headed blocks of `ThinPersonRow` with face thumbnails and hairlines inset 40+m. Long and uniform.
- **Motion:** `Haptics.tap` on rows (:276). Center sheet. None else.
- **States:** no empty state. With a solo company and no managers it shows "You run it" rows only.
- **Why it reads as a web page:** a staff directory table. It gives no sense of an organisation.
- **Signature moment:** each entity block opens with a "staff photo" strip of overlapping faces that fan out on tap. Promotions and new hires slide into the photo.
- **Perf:**
  - For every entity it filters `ov.companies`, `ov.members` and `ov.issues` (:236-253), which is O(E·N).
  - `companyRow` scans all `engine.state.people.values` by name for a boss (:302), which is O(people) per row.
  - The list is non-lazy inside `ScrollScreen`, and the pager may build it while Overview is visible.
- **Effort:** M.

### GroupRewardMenu
- **File:** GroupRewardMenu.swift:7. **Kind:** popup (system `Menu`) plus confirm.
- **Reach / do:** inside `ExecutivePosts` (ExecutivePosts.swift:108), "Reward" on an executive. A list of up to 11 text items (pay review, promotion, benefits, hours) → a confirm with a preview paragraph → `Haptics.success` + captured message.
- **Looks:** a system UIKit menu in a compact `SecondaryButtonStyle`. The confirm is a paragraph.
- **Motion:** system menu animation only. Success and warning haptics (:76-77).
- **States:** the failure toast is generic: "it may already be the case, or the cash is short" (:77).
- **Why it reads as a web page:** a dropdown of text options. The preview's wage before/after is buried in a sentence (:56).
- **Signature moment:** a pay-slip card showing old wage → new wage with the digits rolling, and the person's face reacting (mood).
- **Perf:** `rewards` reads `GroupPeople.percent` each body (cheap).
- **Effort:** S.

### GroupSupplierDirectory / GroupSupplierScope
- **Files:** GroupSupplierDirectory.swift:10; GroupSupplierScope.swift:9. **Kind:** tab (embedded) or screen (route at Features/Root/CompanyRouteDestinations.swift:36).
- **Reach / do:** Group → Suppliers.
  - A `SegmentedPill` "Same for all / Per company" plus a caption.
  - Per company: a `SupplierTile` plus a name and a summary row that pushes `.ops(id, supply)`.
  - Same for all: one row per input with a `Menu` "Set/Change" → confirm "X for every company?" → toast.
  - Moving back to per company confirms "Release".
- **Looks:** `SupplySection` grouped rows. The menu items are long concatenated strings: "Name · subtitle · 3 of 5" (GroupSupplierScope.swift:51).
- **Motion:** `Haptics.tap`, `success` and `warning` (GroupSupplierDirectory.swift:61, 69; Scope :76-77). The pill flip swaps content instantly.
- **States:** "No companies yet" empty state (:35). "Your companies buy nothing a shared supplier could cover." (Scope :18). With a single company the pill is hidden.
- **Why it reads as a web page:** a settings radio plus a dropdown.
- **Signature moment:** choosing "Same for all" draws supply routes from every company logo converging on the one supplier tile, with a lorry glyph running the line once.
- **Perf:**
  - `hasRules` calls `groupSupplierRule` per input each body (:32).
  - `summary` loops all supply lines per company (:74-83).
  - Scope calls `groupSupplierChoices` per row in body (:32).
- **Effort:** M.

### GroupEntityPage (header + section bar + pager)
- **File:** GroupEntityPage.swift:7. **Kind:** screen.
- **Reach / do:** pushed from Group. A back glyph, the name and "kind · Group view", a display `LiveFigure` value with the change line, a 96×36 unfilled sparkline, then the Overview / Boardroom / Money pager.
- **Looks:**
  - The header is text plus a tiny sparkline.
  - The trailing "· Group view" subtitle reads like a debug label (:62).
  - `visibleSections` always returns all cases (:36), so the `onChange(of: shown)` guard is dead logic.
- **Motion:** `LiveFigure` numericText (:70), `Haptics.tap` on back, and the pager.
- **States:** a Boardroom badge only.
- **Why it reads as a web page:** a detail page with tabs. There is no image of the business, though `companyLogoID` and backdrops exist elsewhere (GroupSupplierDirectory.swift:86).
- **Signature moment:** a storefront or logo plaque hero using the company's own backdrop. The value sits on a brass plate and the sparkline is etched beneath it.
- **Perf:** `.id(entity.id)` on the pager (:24). Each section body runs heavy engine reads (see below).
- **Effort:** M.

### GroupEntityOverview + GroupEntityActions + GroupGrowScreen
- **File:** GroupEntityPage.swift:110, :177, :196. **Kind:** tab content and screen.
- **Reach / do:**
  - Overview section: a money `FigureRow` (Profit, Revenue, this month), then a two-column `LazyVGrid` of label/value facts (Open, Franchised out, Employees, Brand, …).
  - Then `GroupEntityManagement`.
  - Then two compact buttons, "Grow" and "Open company". "Grow" pushes `GroupGrowScreen`, a `SettingsPage` wrapping `EntityExpansionView`.
- **Looks:** a spec sheet. "Grow" sits at the very bottom after the management block, and it opens a SettingsPage.
- **Motion:** `Haptics.tap`. None else.
- **States:** "Closed" text and "None" values. Nothing reflects a struggling company.
- **Why it reads as a web page:** label/value grid with two buttons at the bottom.
- **Signature moment:** the facts become an instrument cluster of dials (staff, brand, stores open) that settle into place on appear. "Grow" is a lit lever.
- **Perf:**
  - `financeOverview` and `franchiseSystem` (a JSON array read) per company per body (:153-157).
  - `navigationDestination(isPresented:)` sits inside a TabView page and ScrollView (:192). SwiftUI warns about destinations inside lazy containers; verify it fires reliably.
- **Effort:** M.

### GroupEntityManagement
- **File:** GroupEntityManagement.swift:6. **Kind:** tab content.
- **Reach / do:** Overview section, under the stats.
  - For chains, a `WrapRow` of capsule company chips (:30-50).
  - "PEOPLE" caps label.
  - The delegation sentence "Complaints go to X. Hiring is approved by Y."
  - `CompanyManagement` and `CompanyTeamRoster`.
  - A "Hire" `LedgerRow` and an open posts card.
- **Looks:** chips plus rows. It is the third people list on the same page family (People tab, this one, ExecutivePosts).
- **Motion:** `Haptics.choose` on chips. No animated selection change.
- **States:** "This company no longer exists." text.
- **Why it reads as a web page:** a filter chip bar over a roster.
- **Signature moment:** the delegation sentence becomes a small chain-of-command diagram: complaint and hire arrows flow to faces.
- **Perf:** `engine.groupManagement()` is called un-memoised inside `delegationSentence` per body (:53). Elsewhere it is memoised as "groupMgmt" (GroupStructureTab.swift:22). `delegationLines()` also runs per body.
- **Effort:** S.

### GroupBoardroom / BoardroomContent / BoardView
- **Files:** GroupBoardroom.swift:7, :29; GroupBoards.swift:20. **Kind:** tab and screen.
- **Reach / do:** the entity Boardroom tab, or `BoardView` pushed from `ChainView` via `BoardLinkRow` (GroupBoards.swift:7; ChainView.swift:99, 178). Shows the table, decisions and the quarterly review.
- **Looks:** three stacked sections. `BoardView` adds a ScrollView, `appScreen` and an optional cosmetic backdrop (GroupBoards.swift:36).
- **Motion:** none of its own.
- **States:** `BoardView` "This board no longer meets." is plain `Text` with ivoryMuted (:38), not an `EmptyState`, unlike every sibling.
- **Why it reads as a web page:** sections of rows.
- **Signature moment:** see BoardTable.
- **Perf:** `ManagerModel.boardCompanies` is computed twice (GroupBoards.swift:25-26).
- **Effort:** M.

### BoardTable ("At the table")
- **File:** GroupEntityBoard.swift:7. **Kind:** component.
- **Reach / do:** Boardroom. Lists members (avatar, name, title · %, a "Chair" chip), dashed "Open seat" placeholders, the rule caption, and invitees with initials avatars.
- **Looks:** a list. The only "table" is the word.
- **Motion:** none.
- **States:** empty seats are handled. With no members the list may be all open seats.
- **Why it reads as a web page:** a list for something that should be a table.
- **Signature moment:** a top-down oval boardroom table. Seats are arranged by share and sized by percent, the Chair sits at the head, open seats are empty chairs, and invitees wait at the door. Tapping a seat lifts its nameplate.
- **Perf:** `CoOwnership.room` runs per body (fine).
- **Effort:** L (it is also the base for the meeting).

### BoardDecisions
- **File:** GroupBoards.swift:43. **Kind:** component.
- **Reach / do:** Boardroom.
  - "To decide" plus a display "N points".
  - Emergency cards: warning icon, date, why, choices → destructive confirm → outcome.
  - Read-only decision cards ("If it passes / Cost now / Risk"; :98-114).
  - "Call a board meeting" button.
  - "Follow-up jobs" cards with "Mark done" `GreyOutlineButtonStyle` (:161-165).
- **Looks:** `Card(radius: .hero)` blocks of caption text. The decision cards cannot be acted on, which is confusing next to the emergency cards that can.
- **Motion:** `Haptics.tap` and `success`. "Mark done" has no haptic, no feedback and no removal animation (:161-165).
- **States:** "Nothing waits" shown at display size in inkSoft (:67): a giant "Nothing waits".
- **Why it reads as a web page:** text cards plus a full-width CTA.
- **Signature moment:** agenda papers stacked on the table, each a folded memo. "Call the meeting" gathers them into a folder and walks into the meeting.
- **Perf:**
  - `keyOf` re-reads `boardMeetings(key:)` for each key per emergency (:94-96).
  - `boardMeetingAgenda` is computed in body (:81) and again in the meeting.
  - `navigationDestination(isPresented:)` sits inside the pager or ScrollView (:77).
- **Effort:** M.

### BoardMeetingScreen
- **File:** GroupBoardroom.swift:230. **Kind:** screen (flow: join → questions → summary).
- **Reach / do:** "Call the meeting". See beat B.
- **Looks:** headline text, a system `ProgressView`, name/percent text rows, `DecisionChoices`, and a summary with dots. Max width 760.
- **Motion:** linear progress animation (:345). Vote haptics (:358). No transitions between phases or questions. No sound.
- **States:**
  - "You hold every share. Your vote decides." (:285).
  - "Nothing was left on the table." (:311).
  - A nil ruling silently skips the question (:357).
  - No error state if `beginBoardMeeting` fails.
- **Why it reads as a web page:** a quiz form with a progress bar. The game's most theatrical scene is three text pages.
- **Signature moment:**
  - Shareholders' faces take their seats round the table as the bar fills.
  - On "Vote yes", each attendee raises a YES or NO paddle in turn, weighted by share.
  - A share tally bar sweeps toward the 50% line.
  - A gavel strike with a heavy haptic and sound stamps CARRIED or FAILED.
  - The summary is the minutes sheet, with stamps.
- **Perf:** `boardMeetingGuests([d])` is called in body when there is no ruling (:277). The 20-step sleep loop is fine.
- **Effort:** L.

### BoardReviews / OwnerReviewSheet / ReviewForm / DialogueQuote
- **File:** GroupBoardroom.swift:44, :192, :125, :392. **Kind:** component and popup.
- **Reach / do:**
  - "Quarterly review" rows: CEO face, name, "Direction: …", and "Review" or "Again in N weeks" (disabled).
  - The center sheet shows a quote block with an accent rule, two radio groups (Direction, Budget) and "Settle the review" (Secondary).
  - Settling → per-pick `ownerChoose` → success or warning haptic → `store.outcome`.
- **Looks:** an SF Symbols `checkmark.circle.fill` radio list (:174), unlike the custom glyph set used elsewhere.
- **Motion:** `Haptics.tap` on options and outcome haptics. None else.
- **States:** "Nobody runs it but you" empty state. "They are not here any more."
- **Why it reads as a web page:** a radio-button form under a quote.
- **Signature moment:** a one-to-one across the desk. The CEO's lines type in, and choosing a direction slides a memo across to them, whose face reacts.
- **Perf:** `rows` calls `ownerCounterparts` and `ownerTopics` per company in body (:63-71).
- **Effort:** M.

### GroupEntityMoney (P&L + dividends) / DividendPolicySheet
- **File:** GroupEntityMoney.swift:8, :72. **Kind:** tab content and popup.
- **Reach / do:** Money section top. A "Profit and loss" three-cell `FigureRow` plus the caption "Every cost and every sale goes through your own account…" (:51). Per company, `PublicCompanyCard` if listed, or the dividend box. The policy sheet: see beat C.
- **Looks:** a figure strip and a settings row.
- **Motion:** none. The policy change gives no visible confirmation (dropped `show`).
- **States:**
  - "No dividend decided yet".
  - No dividend box for a 100% owner, yet `CompanyOwnershipSection` below still shows a policy row (duplicate and inconsistent).
- **Why it reads as a web page:** a settings table for the moment money leaves the company.
- **Signature moment:** the policy sheet is a profit jar split by a draggable line (kept vs paid out), with the coin pile re-dividing live. On quarter day, coins pour from the jar into each owner's avatar by share, and yours lands in the account figure.
- **Perf:** `financeOverview` per company per body (:39).
- **Effort:** M. The payout moment itself is L because it needs an event hook outside this slice.

### GroupEntityOwnership (Owners / Sell / Offers)
- **File:** GroupEntityDeals.swift:8. **Kind:** tab content with sub-tabs.
- **Reach / do:** Money → "Owners and sales".
  - Owners shows `CompanyOwnershipSection` per non-branch company.
  - Sell shows `CompanySaleSection`.
  - Offers shows inbox bids with `DecisionChoices` (confirm if needed) and franchising applicants, plus `HostingSection`.
- **Looks:**
  - A third tab level: GroupSectionBar → SegmentedPill → content.
  - Caps labels "BIDS AND DEMANDS" and "FRANCHISING" (:86, :117) differ from the sentence-case labels used elsewhere on the same page.
- **Motion:** pill swap with no transition. Success and warning haptics on answers (:108).
- **States:**
  - "You own this outright" empty state (:43).
  - "No offers right now" (:69). It renders above `HostingSection`, so with hosting content the empty state and content appear together.
  - The branch note.
- **Why it reads as a web page:** nested tabs over forms.
- **Signature moment:** see the CompanySaleSection and CompanyOwnershipSection entries.
- **Perf:** `engine.state.inbox.filter` per body (:66).
- **Effort:** M.

### CompanyOwnershipSection
- **File:** CompanyOwnership.swift:8. **Kind:** component.
- **Reach / do:** Owners pill (and wherever else it is used).
  - The "You own" card: a display "%" figure, a Swift Charts single stacked `BarMark` ownership bar 22pt tall (:67-83), the power text, a `StatStrip` (Your votes / Other owners / Board seats), and the share count.
  - Holder cards: tinted `IconCircle(person)`, name, profile · mood · shares, %, a "Board seat" chip, and "Buy back for X…" → destructive confirm → toast.
  - The dividend policy row.
- **Looks:**
  - Generic person icons for named shareholders (no faces).
  - The colour palette reuses gain and loss red for holders (:21), so a shareholder painted `Theme.loss` reads as bad.
- **Motion:** none. The buy-back success message is captured (inside the confirm) and becomes the outcome popup. The bar does not animate.
- **States:** "You are the only owner." card.
- **Why it reads as a web page:** a chart-library bar and a card list.
- **Signature moment:** the bar is a row of share certificates in owner colours. On buy-back, the holder's segment slides into your gold block and their card folds into your stack.
- **Perf:**
  - `engine.owners` is called twice per body (:40, :86).
  - `capTable` is called per holder card plus once (:60, :106), which is O(n²).
  - A Swift Charts view for one bar is heavy for what it draws.
- **Effort:** M.

### CompanySaleSection / BuyerTalkSheet
- **File:** CompanySaleSection.swift:7, :165. **Kind:** component and popup.
- **Reach / do:** Sell pill. See beat A. Covers listing, auction, offers, talk, hammer and withdraw.
- **Looks:**
  - Text-heavy: the listing header is one long sentence (:108-116).
  - The auction is a `KeyFigures` triple plus a caption.
  - Offers are hairline rows with three compact buttons.
  - The talk sheet stacks four sections of figures, text lines, quiet buttons and a field.
- **Motion:** haptics only. No offer arrival, no bid rise, no hammer.
- **States:**
  - "No bid has reached your reserve yet." / "No offers yet…" (:137).
  - Withdraw failure toast.
  - The withdraw success is dropped.
  - The online sale's success is dropped.
  - `BuyerTalkSheet` counters `.agreed` / `.stretched` are dropped, so the player cannot tell the buyer moved unless the transcript updates.
  - "This buyer has left." is plain foregroundStyle text (:229).
  - `BuyerTalkSheet` wraps its content in two nested `Group`s (:176-177) and has no `centerSheetTitle`.
- **Why it reads as a web page:** a classifieds listing with a form.
- **Signature moment:**
  - A "FOR SALE" board planted over the company nameplate.
  - Offers arrive as envelopes that slide in and unfold to the price.
  - At auction, a bid ladder climbs each weekly round, and "Hammer now" swings a gavel.
  - On sale, a SOLD stamp lands and cash streams to the account figure.
- **Perf:**
  - `CompanySale.listing` is read at :19, again in `stake` (:50, per call) and again after accept.
  - `estimatedValue` runs in body.
  - Offers are sorted in body (:139).
- **Effort:** L.

### CompanySellSheet
- **File:** CompanySellSheet.swift:8. **Kind:** popup (flow step).
- **Reach / do:** "Sell or go public…". Percent slider, method segmented control, quote rows, CTA → confirm.
- **Looks:**
  - A compact form.
  - The method order Auction / Go public / Offers vs the default Offers (:55) puts the selected segment last.
  - The blurb is forced to one line with `minimumScaleFactor(0.8)` (:57), so long text shrinks.
- **Motion:** slider haptics, if any, come from `LedgerSlider`. `PopupRow` values change with no numericText. Success: dismiss plus outcome.
- **States:** `InlineMessage` for `q.problem` and a disabled CTA. "This company is no longer yours."
- **Why it reads as a web page:** a checkout form.
- **Signature moment:** the slider cuts a slice from a share disc of the company's logo. "You get" rolls with numericText. Choosing "Go public" turns the figures into a ticker tape.
- **Perf:** `saleQuote` runs on every slider tick in body (:50). That is acceptable but should be measured.
- **Effort:** M.

### PublicCompanyCard (used here)
- Referenced at GroupEntityMoney.swift:25 and CompanySaleSection.swift:30. Defined outside the slice. On the Money tab a listed company can show it twice: once in `GroupEntityMoney` and once under the Sell pill.

### EntityExpansionView (Grow)
- **File:** EntityExpansion.swift:8. **Kind:** screen content.
- **Reach / do:** Grow → `GroupGrowScreen`, or `CompanySectionScreen` .chain (CompanySectionScreen.swift:40).
  - "Stage" label plus a `.figure` title such as "One company, not a chain yet" or "Chain of 3 stores · franchisor with 2 franchisees".
  - Stage cards (`StoreInChainCard` / `FranchiseeCard` / `GrowIntoChain` plus `FranchisingEntry`).
  - A "Suppliers and own-company supply" `CardRow`.
  - `EntityAbroadSection`.
- **Looks:** title text plus cards.
- **Motion:** none.
- **States:** "Not available for this company yet." / "This company no longer exists."
- **Why it reads as a web page:** a stage label written as a sentence.
- **Signature moment:** a growth ladder (one shop → chain → franchisor → abroad) with the current rung lit and the next one glowing when affordable.
- **Perf:** `franchiseSystem` is parsed in `statusHeader` (:57, :63).
- **Effort:** M.

### EntityAbroadSection
- **File:** EntityAbroad.swift:8. **Kind:** component.
- **Reach / do:** Grow. "EXPAND ABROAD", a caption, and a `SharpTable` (Country / Start-up / Weeks) of 8 rows or all. A row tap pushes `AbroadOptionsView`. Locked behind `LevelLockCard(.abroad)`.
- **Looks:**
  - A spreadsheet table with the palette forced to `.game` (:58).
  - `countryName` is declared and unused (:65).
- **Motion:** `Motion.quickAnimation` on "Show all" (:39), `Haptics.tap`.
- **States:** locked card. "This trade cannot be opened in any other country."
- **Why it reads as a web page:** a data table of countries.
- **Signature moment:** a small world map with pins per country, sized by start-up cost. Pins where you already operate glow, and tapping one flies to it.
- **Perf:** `abroadOptions` runs in body. The table is non-lazy but capped at 8 rows.
- **Effort:** M.

### JointVenturePartnersCard
- **File:** JointVenturePartners.swift:8. **Kind:** component (CompanyDetailView.swift:132).
- **Reach / do:** the company page. A "Partners" card holds:
  - explainer text or stake `ListRow`s (SF Symbol person icons)
  - sent invites
  - a "Meetings" row
  - a long rules paragraph
  - "Invite a friend"
  It opens `JVInviteSheet`, `JointVentureMeetingsView`, `FriendsScreen` and `JVBuybackSheet`.
- **Looks:** dense text. The rules paragraph runs four sentences (:47).
- **Motion:** `Haptics.tap`. None else.
- **States:** the solo explainer. Withdraw toasts.
- **Why it reads as a web page:** a card of list rows plus a terms-of-service paragraph.
- **Signature moment:** a pie of the company with friends' faces in their slices. Invites show as dashed slices with a paper plane.
- **Perf:** `jvStakes`, `jvBuyBackOffers` and meeting filters run in body. `.task` syncs with the network on every appear (:62).
- **Effort:** M.

### JVInviteSheet / JVBuybackSheet
- **File:** JointVenturePartners.swift:126, :368. **Kind:** popup.
- **Reach / do:**
  - Invite: friend avatar chips (horizontal scroll), Share slider plus `TapToTypeValue`, Price slider with `FairTick`, Role pill, a summary line and the footer "Send offer".
  - Buyback: terms lines, an offer slider, "Send offer of X".
- **Looks:** inset rounded sections (`JVSheetSection`). This is the most designed form in the slice.
- **Motion:** `Haptics.tap` on chips and values. The selected friend ring appears with no animation (:273). Success haptic plus toast.
- **States:** loading `ProgressView`. "Add a friend first…" with the footer switching to "Find friends". "This company no longer exists."
- **Why it reads as a web page:** sliders and fields.
- **Signature moment:** the chosen friend's avatar drops into a slice of the company pie that grows with the Share slider. The price tick shows a "fair" notch that pulses when you match it.
- **Perf:** `FairTick` uses a GeometryReader (one per sheet; fine). `jvFairPrice` runs in body and `summaryLine`.
- **Effort:** M.

### JointVentureMeetingsView / JVVoteSheet / JVCallSheet / BoardProposalSheet / BoardChoiceFooter
- **File:** JointVentureMeetings.swift:7, :158, :224, :349, :314. **Kind:** screen and popups.
- **Reach / do:**
  - Meetings: an Upcoming / Urgent / History `SegmentedPill` with badges, paged. Meeting cards show items, `FlowVotes` lines with `StockArrow`, tallies, and "Vote" or "Change my vote". "Put something to the board" opens `JVCallSheet`.
  - Vote sheet: per-item Against/For/Abstain pills, standing text, the footer "Cast my votes".
  - Call sheet: five `ChoiceCard` kinds, Down/Up pill, a dividend slider, a "Why" field with `.roundedBorder` (a system text field, JointVentureMeetings.swift:255), and `BoardChoiceFooter`.
- **Looks:** cards of caption text. The two-primary-button footer has "Decide now" in loss red.
- **Motion:** haptics plus toasts. `SegmentPager` slide.
- **States:** "No board yet" empty state. "Nothing is on the agenda yet" card. "No emergency meeting" / "No meetings yet". "This meeting is over."
- **Why it reads as a web page:** a forum thread of motions, and `.roundedBorder` is the default UIKit field look.
- **Signature moment:** each item has a live share-weighted tally bar with a 50% notch. Your vote drops your share block onto it, and "sealed" votes of real players show as face-down cards until close.
- **Perf:**
  - `meetingCard` builds the names Dictionary from `jvStakes` per card (:89).
  - `jvTally` runs per item in body.
  - The `.task` network sync runs on every appear (:56).
- **Effort:** M.

### PartnerSharesSection + Partner*Sheet
- **File:** JointVenturePartnerShares.swift:194 (Offer :297, Buyback :358, Meeting :412, Holding :481). **Kind:** component and popups.
- **Reach / do:**
  - Group Overview (`.decisions`): buyback asks and meetings of other players' companies.
  - Market Invest (`.holdings`): offers and holdings.
  - Rows are `LedgerRow`s with SF Symbols (envelope, person.2, arrow.left.arrow.right, calendar) and pills. Sheets use `FigureCard` plus bullet lines, then a footer.
- **Looks:** bullet-point terms (:317-322). `TimelineView` countdown in the meeting sheet (:433).
- **Motion:** haptics plus toasts. The countdown ticks every 30s (text change only).
- **States:** a load-failed caption. A "could not be loaded" `EmptyState` with retry (holdings only). "This offer is no longer open." / "This meeting is over…"
- **Why it reads as a web page:** email-style rows and a terms sheet.
- **Signature moment:** the offer sheet shows a share certificate with the company name, your percent and a wax seal. Accepting presses the seal and the certificate files into your portfolio.
- **Perf:** `PartnerSharesModel.refresh` awaits `ventureMeeting(id:)` sequentially for every open meeting (:41-45), an N+1 network fetch. `rows` is rebuilt per body.
- **Effort:** M.

### PlayerFranchiseShelf
- **File:** PlayerDealsViews.swift:10. **Kind:** component (FranchiseBrandsView.swift:22).
- **Reach / do:** Franchises. "Open offers from players" `MoreBlock`, then `EntityCard`s: person icon, brand, trade · owner, Friend chip, `FigureStrip` (Entry fee / Royalty / Units), brand word, "Apply" → confirm → network → local apply.
- **Looks:** cards with a generic person icon for a brand.
- **Motion:** haptics. Success on the server path is dropped.
- **States:** "No player is taking franchisees right now…" and "Not available: linked account".
- **Why it reads as a web page:** product cards with an Apply button.
- **Signature moment:** each brand shows as a shopfront sign in its logo colours. Applying hangs your nameplate under it with a "pending" ribbon.
- **Perf:** `deals.franchiseOffers(e)` is filtered in body. `.task` syncs on appear.
- **Effort:** M.

### SaleToPlayersCard
- **File:** PlayerDealsViews.swift:100. **Kind:** component.
- **Reach / do:** Sell pill, under the sale block. "Other players" glass card: days pill, "Offer it to players" / "Stop showing it to players".
- **Looks:** `glassSurface()` card. Glass is unique to this card and the player-group cards, so it does not match its `Card` siblings on the same page.
- **Motion:** success and warning haptics. The success message is dropped. Stop has no feedback.
- **States:** "Only a sale of the whole company can be shown to players."
- **Why it reads as a web page:** a settings card.
- **Signature moment:** a marketplace board with your company pinned and a day counter ticking down.
- **Perf:** `PlayerDealsStore.asking` runs in body.
- **Effort:** S.

### PlayerCompanyOffers / PlayerCompanyOfferSheet (dead)
- **File:** PlayerDealsViews.swift:149, :189. **Kind:** component and popup.
- No reference in the app. It contains a full haggle flow (slider, counter, purchase breakdown). Either wire it to Market or delete it. Do not polish it as is.
- **Effort:** S to remove or decide.

### PlayerGroupsScreen / PlayerGroupEditor
- **File:** PlayerGroupsScreen.swift:8, :117. **Kind:** screen.
- **Reach / do:**
  - Profile → "Player groups" (ProfileView.swift:133). A search field, "Create a player group", a server notice, then "My groups" and "Find a group" `OnlineGroup` lists of `LedgerRow` (people glyph, pill "Ask to join"/"Open").
  - The editor is a form of `TextField`, `Toggle`, system `Picker`, `Stepper` and toggles.
- **Looks:** an iOS Settings form, literally: Steppers and Pickers.
- **Motion:** none beyond navigation. No haptics on create or save.
- **States:** loading spinner, signed out, failed with retry, and empty words. The editor shows a name-length problem.
- **Why it reads as a web page:** a forum directory and a settings form.
- **Signature moment:** groups show as guild banners or crests. The editor previews a live crest with name, trade icon and dues seal as you edit.
- **Perf:** `hub.myGroups(e)` is recomputed inside the filter closure for every group (:34), which is O(n²).
- **Effort:** M.

### PlayerGroupPage
- **File:** PlayerGroupPage.swift:8. **Kind:** screen.
- **Reach / do:** a group row. `GroupSectionBar` Rules / Members / (Applications) / Join, but **not paged**: a plain ScrollView switch (:31-41), unlike every other `GroupSectionBar` use. Glass cards of rule text, member `LedgerRow`s, application cards with Decline/Accept, and per-company join cards.
- **Looks:** glass text cards.
- **Motion:**
  - Tab switch is instant, with no haptics on join, apply or accept.
  - `.task(id: tab)` reloads from the network on every tab switch (:42).
  - Pull to refresh.
- **States:** a server state of loading, failed or signed out. "No members yet." / "No applications waiting."
- **Why it reads as a web page:** a forum group page.
- **Signature moment:** the members tab is a membership roll. Your company's badge stitches onto the group banner on join.
- **Perf:** network reload per tab switch. The members filter runs over all companies.
- **Effort:** M.

### AssociationConsequencePopup
- **File:** PlayerGroupJoin.swift:15. **Kind:** popup.
- **Reach / do:** Join or Leave on `PlayerGroupPage`. Bullet consequence lines, a progress spinner while working, and a footer Join/Leave (destructive).
- **Motion:** `ProgressView` only. No haptics at all.
- **States:** an error is passed back as `problem`.
- **Why it reads as a web page:** a confirmation dialog of bullets.
- **Signature moment:** a membership badge is pinned onto the company card (join) or unpinned and fades (leave).
- **Perf:** none.
- **Effort:** S.

### GroupLinkRow
- **File:** Design/GroupComponents.swift:4. **Kind:** component.
- Used by ChainSuppliers (ChainSuppliers.swift:69, 84, 109). A text row with a trailing value and chevron. Its tints are hard-coded to the `Theme.ivory`/`inkFaint` statics rather than the `outsidePalette` that siblings read (`P`). The file's name says "Group" but nothing in Group uses it.
- **Effort:** S.

### Dead or unused in this slice
- `BoardVoteLines` (GroupBoardroom.swift:364)
- `PopupChoiceRow` (GroupBoardroom.swift:411)
- `PlayerCompanyOffers` and `PlayerCompanyOfferSheet` (PlayerDealsViews.swift:149-383)
- `GroupAddDestination.club` (GroupAddMenu.swift:8)

---

## Cross-cutting

1. **Silent success.** `store.show` with a non-warn tone outside `confirmAction` is discarded (Core/GameStore.swift:666-673). About ten call sites here rely on it (listed in the overview). Fix this before any polish, because it hides the result of haggling, setting dividend policy, withdrawing a sale and online sales.
2. **One feedback vocabulary for everything.** `Haptics.tap/choose/success/warning` plus a generic outcome popup or toast. Selling a company, voting at the board, and ticking "Mark done" feel identical. No sound call site exists in the slice. The only sound is `runConfirmed`'s `.paymentOut`, and sounds default to off.
3. **No transitions anywhere.** `SegmentedPill` sub-tab swaps (GroupEntityDeals.swift:20, GroupSupplierDirectory.swift:46), meeting phases (GroupBoardroom.swift:247-253), policy → proposal swap (GroupEntityMoney.swift:83) and tree rows all hard-cut. `GroupSectionBar`'s underline has no `matchedGeometryEffect`.
4. **Three levels of tabs.** Group tab bar → `GroupSectionBar` (Overview/Boardroom/Money) → `SegmentedPill` (Owners/Sell/Offers) → JV pills. This is web navigation depth for core actions: selling is four taps in before the sell button.
5. **Duplicate surfaces.**
   - The dividend policy row appears twice on Money (GroupEntityMoney.swift:65 and CompanyOwnership.swift:139).
   - `PublicCompanyCard` can appear twice.
   - People appear in three places (People tab, `GroupEntityManagement`, `ExecutivePosts`).
   - The back button plus the breadcrumb both point to Group.
6. **Inconsistent chrome between siblings.**
   - `Card` vs `glassSurface()` (SaleToPlayersCard, PlayerGroupPage) vs `SharpTable` vs `OnlineGroup`.
   - Caps labels ("BIDS AND DEMANDS", "PEOPLE", "EXPAND ABROAD") vs sentence-case `.label` ("Profit and loss", "To decide").
   - Empty states as `EmptyState` vs plain `Text` (GroupBoards.swift:38, CompanySaleSection.swift:229).
   - SF Symbols (ReviewForm radios, JV `ListRow`s, PartnerShares rows) vs the custom `Glyph` set.
   - Some views read `outsidePalette` `P`; others hard-code `Theme.ink*`.
7. **No art for the fiction.** Shareholders are `IconCircle(Glyph.person)` despite named people. The boardroom has no table. The sale has no sign. Brands have person icons. Faces exist (`ThumbnailView`, `PlayerAvatar`) but are used only in people rows. Company logos and backdrops exist (`companyLogoID`, `companyBackdrop`) but appear only in supplier and structure rows.
8. **Performance patterns.**
   - Heavy engine reads in `body`: `financeOverview` per company, `groupManagement()` un-memoised, `owners` and `capTable` repeated, `CompanySale.listing` repeated.
   - O(n²) scans: structure `hasKids`, `capTable` per holder, `myGroups` in a filter, people-by-name lookup.
   - The `GroupEntities.cached(store) ?? build(e)` fallback appears in six places.
   - `SegmentPager` (TabView pages) builds neighbouring tabs.
   - `navigationDestination` modifiers live inside pager or ScrollView content (GroupBoards.swift:77, GroupEntityPage.swift:192, EntityAbroad.swift:46, JointVenturePartners.swift:60-61). That needs a check on device for the lazy-container warning.
   - Network syncs run in `.task` on every appear (JV card, JV meetings, the PlayerDeals views, PlayerGroupPage per tab).
   - Sequential N+1 meeting fetches (JointVenturePartnerShares.swift:41-45).
