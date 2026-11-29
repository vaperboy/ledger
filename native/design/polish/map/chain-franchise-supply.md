# Slice map: chain-franchise-supply

Files (under `native/App/Ledger/Features/Companies/`): ChainLocationViews, ChainSuppliers, ChainView, CompanyChain, CompanyFranchise, FranchiseBrandsView, CompanySupplierRecords, CompanySupply, SupplierKit, SupplierProfileScreen, SupplyLandedViews, SupplyLineViews, SupplyMarketViews. All 13 read in full (3,362 lines).

## Overview

This slice covers the "empire" layer: turning a company into a chain, running the chain (locations, rules, suppliers, growth), franchising out (applicants, a chat-style talk, units), franchising in (brand shelf, brand meeting, start under a brand), and the supply side (supplier list, supplier profile, negotiation, one-off stock orders, in-transit shipments, supplier records).

What is on screen today is almost entirely stacked `MoreBlock` / `EntityCard` / `FlatRow` / `FigureStrip` / `SegmentedPill` / `TinyButtonStyle` blocks: label-value rows and button rows in dark cards. These are the game's most "managerial power" moments: opening a new store, signing a franchisee, setting one supplier for 40 stores, a truck arriving. Each one ends in a `Haptics.success()` plus a `store.show(...)` toast. The only bespoke motion in the whole slice is the org-arrival flourish on new chain location rows (gold edge, connector stroke, map pin; `ChainView.swift:253,314-317`, defined in `Design/OrgMotion.swift`), and the paging animation of the chain's three sub-tabs. There are no sounds anywhere in the slice. Two visual dialects sit side by side: chain and franchise screens use `Theme.*` colours directly, while supply screens use the `outsidePalette` (`P.*`) and the bank-style `Acct*` kit. The game's own fiction (stores, signs, trucks, handshakes, contracts) never shows up as art, apart from trade thumbnails and supplier logos and banners.

Shared motion primitives the slice relies on (outside the slice):
- `PressableStyle` (`Design/Motion.swift:44`): opacity 0.6 on press. No scale and no haptic.
- `AcctPressStyle` (`Design/FinanceKit.swift:15`): inset background and opacity 0.88 on press.
- `SegmentPager` (`Design/SegmentPager.swift:5`): a page-style `TabView` with a quick animation.
- `.confirmAction`, `.centerSheet`, `store.show` toasts, `store.outcome` popups: shared popup chrome, out of this slice.

---

## Surfaces

### 1. ChainView — chain home screen
- File: `ChainView.swift:9`. Kind: screen.
- Reached from: `StoreInChainCard` "Open the chain" `NavigationLink` (`CompanyChain.swift:58`). That is the only entry point found by grep. There is no route case for it and no direct link from the Group tab or the structure tree in this slice.
- What the player does: reads chain profit, switches between three sub-pages (Locations / Managers and rules / Growth), renames the chain.
- Looks like: `SegmentedPill` at the top, then a `SegmentPager` of three `ScrollView`s with VStacks of blocks (`:44-59`). The title is the chain name. The subtitle is "Trade · N stores in M cities" (`:87-93`). A trailing `SmallOutlineButton("Rename")` sits in the header (`:63`). The background is the plain `ledgerBackground()`.
- Motion: page swipe and tap through `SegmentPager` (quick animation). `Haptics.success()` and `Haptics.warning()` on rename (`:112,115`). Nothing else.
- States: if the chain is gone, a bare grey sentence fills the screen: "This chain no longer exists." (`:70`). There is no loading state (none needed). There is no first-time or "you just founded a chain" state.
- Why it reads as a web page: three tabs of stacked cards with captions. The chain's scale (store count, cities, reach tier) is only text in the subtitle and in `ChainFigures`. There is no map, skyline or brand mark, and the chain has no logo or sign of its own on its home screen.
- Rename popup (`:74-85`): a `PopupBody` with a caption, a `TextField` and a `PopupFooter`. Plain form. Renaming costs money per store ("new signs"), but nothing shows signs changing.
- Signature moment: a chain "signboard" hero: the chain name on a lit fascia over a row of tiny storefront silhouettes, one per store, with losing stores dimmed. On rename, the letters flip like a split-flap board across every storefront in sequence.
- Perf: `store.engine` and `e.chainSummary(id:)` are read at the top of body. `partBody` builds all children for each page, and the page `TabView` keeps neighbouring pages alive. That is fine for small chains. See the Locations list (surface 4).
- Effort: L.

### 2. ChainFigures — profit hero and figures
- File: `ChainView.swift:121`. Kind: component (Locations page).
- Looks like: a "Profit a month" label, a `.display` number (red if negative), a revenue caption, a 2-column `FigureRow` (Staff / Reach / Buying discount / Franchise units), then a `RateBar` "Name known by" and a reach note.
- Motion: none. The profit number does not count or roll when the week advances, and the RateBar does not animate.
- States: no empty state needed. Reach "next tier" is plain text: "At N outlets: wider name, more demand, cheaper goods." (`:138`).
- Why web: a KPI tile grid. Reach tiers are a game progression ladder (outlets to tier), shown only as a label and a caption.
- Signature: a reach "ladder" meter with notches at each outlet tier and the current outlet count as a marker. Crossing a tier fires a stamp ("Regional name") and a gold sweep.
- Effort: S-M.

### 3. ChainAttention — "Things to check"
- File: `ChainView.swift:156`. Kind: component.
- Looks like: a `MoreBlock` with a red count bubble, holding up to four `EntityCard`s with an IconCircle, a tinted title and a caption. The board item is a `CardRow` link.
- Motion: none. Items appear and disappear without any transition.
- Copy issue: the applicants line says "Talk to them under Franchise your concept below." (`:183`). That label does not exist. The entry is `FranchisingEntry` with the title "Franchise this company" or "Franchising", and it sits on the Growth page, not "below".
- Why web: a list of notification cards. The losing and unmanaged lines are not tappable (`line(...)` is not a link), so the player has to hunt manually.
- Signature: each issue as a pinned memo or ticket that taps through and "tears off" when resolved.
- Effort: S.

### 4. ChainStoreComparison — Locations list
- File: `ChainView.swift:203`. Kind: component (main list).
- What the player does: sorts (Profit / Revenue / City / Name), searches (shown when there are more than 12 stores), expands "Show all", opens a store, toggles per-store rules inline, and sells or closes a branch from the `…` menu.
- Looks like: a `SegmentedPill`, an inset search card, then an `EntityCard` per store wrapping `ChainLocationCard`. City sort adds caps-label city headers with a count and profit (`:235-245`).
- Motion: `.orgArrivals` (`:253`) animates the id list. New store ids get `.orgEdge` gold stroke, `.orgConnector` drawn line and `.orgPin` map pin (`:314-316`), with the `.orgRow` transition (`:317`). This is the one bespoke flourish in the slice. Re-sorting animates through the same `.animation(value: ids)`. Opening inline `StoreRules` (`:311`) pops in with no transition. Close and sell show `Haptics.success/warning` (`:267-281`).
- States: "No location matches." `NoteCard` (`:234`). There is no state for a single-store chain beyond hiding the sort pill.
- Bug/smell: `ChainStoreComparison` declares its own `@State pending` and `.confirmAction($pending)` (`:206,255`). The parent `ChainView` also has a `pending` it passes to `ChainAttention`, so two confirm hosts are stacked.
- Perf: `row(_:)` calls `store.memo("structureTree")` and then a linear `nodes.first(where:)` per row (`:297-298`). That is O(stores × nodes) on every body pass. `engine.state.people[id]` and `engine.isBranch` are called per row. "Show all" renders every store eagerly inside a non-lazy `VStack` in a `ScrollView`, so a 100-store chain builds 100 cards with thumbnails, avatars and menus at once. Filtering and sorting run in body on every keystroke.
- Why web: a sortable, filterable table rendered as cards.
- Signature: when sorted by profit, rows physically re-rank with a matched-geometry slide and a brief rank number flash; losing stores sink with a red ink bleed. Closing a branch plays the card's shutters coming down before it collapses out.
- Effort: M.

### 5. ChainLocationCard — one store in the chain
- File: `ChainLocationViews.swift:81`. Kind: component.
- Looks like: a trade `ThumbnailView` (40pt), the place name and a "Head office" `AcctPill`, a detail caption (city · staff · own rules), a `StructureHealthPill`, then a runner avatar or "You run it", profit and revenue on the right, then an action capsule `NavigationLink` (tinted 14% fill) and a `…` Menu (rules / sell / close).
- Motion: `PressableStyle` opacity only (`:171`). Nothing for health changes.
- States: "setting up" appears only as caption text (`:130`). A store under construction looks identical to a running one apart from that word.
- Why web: an info row with a pill button and a kebab menu.
- Signature: a "setting up" store shows scaffolding and a weekly progress ring on its thumbnail that completes with a ribbon-cut when it opens.
- Effort: S-M.

### 6. ChainHeadOffice — head-office block
- File: `ChainLocationViews.swift:29`. Kind: component (top of Locations page).
- Looks like: a `MoreBlock` card with a health pill, the owner line, the head-office store name, a "Value of the name" RateBar, CEO / Chain manager / Locations label-value lines, and a list of services using SF Symbol `checkmark.circle.fill` or `circle` (`:56`). That is a raw system symbol, while the rest of the app uses `Glyph` and `LedgerGlyph`.
- Motion: none.
- States: "None yet" for empty posts. No call to action to fill them (the ExecutivePosts block is on another page).
- Perf: re-reads `engine.chainSummary(id:)` (`:38`) although the parent already has it, and calls `store.memo("structureTree")` again.
- Why web: a settings-style summary panel with checkboxes.
- Signature: a head-office "building plaque" with the executive portraits slotted in. Empty frames show a dashed outline and "Hire" on them.
- Effort: S.

### 7. ChainRulesScreen / ChainRulesSection — chain-wide rules
- File: `ChainView.swift:322` (screen), `:337` (section). Kind: screen.
- Reached from: the "Chain rules" `CardRow` on the Managers and rules page (`:29-31`).
- What the player does: sets price (Cheaper / Market / Premium), ordering (Lean / Balanced / Generous), pay (Market / +5%), marketing (Each store / Chain-wide / Heavy) and per-trade knob standards. With co-owners, each change opens a `BoardProposalSheet` instead.
- Looks like: a `SettingsPage` containing one `MoreBlock` "Rules for every store". Each rule is a caption followed by a `SegmentedPill`. Knobs use `WrapRow` with TinyButtons whose gold tint marks the current choice; multi-select options are prefixed "In: ". Exceptions show in a hard-coded `.font(.system(size: 11.5))` caution line (`:465`).
- Motion: none. Tapping a pill applies the rule instantly and fires a toast through `store.settle`. There are no haptics in this file's pill handlers.
- States: the co-owner note (`:358-360`). No "unchanged" preview: the player cannot see the effect across stores before setting it, except for the knob confirm.
- Why web: a literal settings form, and it is built on `SettingsPage`.
- Signature: changing a chain rule sends a ripple across a strip of store chips, each flipping to the new setting in turn. Stores that cannot follow stay grey with a small lock.
- Effort: M.

### 8. ChainJoin — add your other companies
- File: `ChainView.swift:499`. Kind: component (Growth page).
- Looks like: an `EntityCard` per eligible company with a thumbnail, name, city and two TinyButtons, "Add" and "Add, rename". The "Add, rename" label is unclear.
- Motion: haptic plus toast (`:530-531`). The joined company just vanishes from this list. Nothing shows it moving into the chain.
- Logic smell: success is judged by re-reading `chainSummary(containing:)` after `act` (`:530`) instead of using the action's result.
- Signature: the company card slides up into the chain's storefront row and its sign repaints to the chain name.
- Effort: S.

### 9. ChainAddLocation — open a new store
- File: `ChainLocationViews.swift:195`. Kind: component / flow step (Growth page).
- What the player does: picks a city (`Picker .menu` listing home-country cities only), reads a 6-figure `FigureStrip` (fit-out, rent, deposit, licences, total, available), and taps `QuietButton("Add <name>")`, which opens a confirm.
- Looks like: a form block. The single most expensive growth action sits behind a quiet secondary-style button.
- Motion: `Haptics.success/warning` (`:242-249`). The success toast is "<name> is being set up."
- States: "A location is not possible in that city." Neither "can't afford" nor "a board vote is needed" is surfaced before tapping. The board veto is only found after confirming (`:241-244`).
- Perf: `engine.locationQuote` is computed in body on every render (`:206`).
- Why web: picker, number grid, button.
- Signature: a city board or map where tapping a city drops a pin with the fit-out cost on a tag. Confirming plays a "construction start" moment: hoarding goes up on a blank shopfront with the chain logo.
- Effort: M-L.

### 10. ChainSupplyOverview — chain suppliers
- File: `ChainSuppliers.swift:8`. Kind: component (Growth page).
- What the player does: sees the usual provider per input and the stores that differ, reads mandatory chain supplier rules, sets a chain-wide provider (nested `Menu` → `Menu` → Button, `:129-143`), releases a rule, retries the stores that differ, and follows intercompany supply links.
- Looks like: an InfoLine, rule blocks with a "Mandatory" gold `Chip`, `SupplierRow`s, exception `GroupLinkRow`s (up to 8 each, then "and N more"), then a list of supply links "Supplier → Buyer" with a delivered % and a yearly figure.
- Motion: `Haptics.success/warning` in `report` (`:161-162`). No transitions when a rule is set or exceptions clear.
- Dead/odd code: `let active = all` (`:47`) is a pointless alias. `.confirmAction($pending)` is attached inside the `if !all.isEmpty` (`:75`).
- States: the whole block is hidden when no live store has providers. That is the empty state.
- Perf: `rows()` loops every live store × `supplierCurrentProviders` in body (`:29-30`). `engine.supplyLinks()` reads the whole game and filters in body (`:46`). `engine.state.company` is looked up twice per link. Building the `Menu` content calls `chainSupplierChoices` per input.
- Why web: a nested dropdown menu to set policy, and text lists of exceptions.
- Signature: a supply "wiring" view: one provider logo on the left with lines fanning out to store chips. Setting a rule re-routes the lines with an animated draw, and stores that cannot switch keep a short red stub.
- Effort: M-L.

### 11. GrowIntoChain — start a chain
- File: `CompanyChain.swift:14`. Kind: component / flow step (company page Expansion, `EntityExpansion.swift:43`).
- Looks like: a `MoreBlock` "Start a chain" with one caption, an inset `TextField` (pre-filled with the company name) and `PrimaryAction`. `LevelLockCard` shows when the level is not reached.
- Motion: haptic plus toast only (`:40-41`). Founding a chain is a milestone, and today it is a toast saying "It is now a chain."
- Signature: a founding ceremony. The single store's sign lifts and becomes a brand crest, and a "Store No. 1" plaque appears. It then hands straight into ChainView.
- Effort: M.

### 12. StoreInChainCard — this store's place in the chain
- File: `CompanyChain.swift:45`. Kind: component (company page).
- Looks like: a place caption ("Branch 3 of 8 of X, run by Y, owned by you"), a `CardRow` link to the chain with monthly profit, a rank `FigureStrip` in a hero Card ("No. 3 of 8", profit), and `StoreRules` inside an `EntityCard`.
- Motion: none.
- Smell: `standing()` re-checks `summary.stores.count > 1` although its caller already did (`:62,85`). The rank sorts every store in body. `store.memo("groupMgmt")` is called in `placeLine`.
- Signature: a small league-table podium showing this store's rank among siblings, with an up or down arrow against last week.
- Effort: S.

### 13. StoreRules — per-store overrides
- File: `CompanyChain.swift:98`. Kind: component (used inline in the chain list and in StoreInChainCard).
- Looks like: caps label "Own rules for this store", then three rows of a caption and 3 TinyButtons (price step, local marketing, pay). The gold tint marks the current value.
- Motion: none. No haptic. Each tap acts immediately with a toast.
- Layout risk: an `HStack` holding a label, a Spacer and three buttons per row (`:107-130`). On a narrow phone with large Dynamic Type this will truncate or overflow, because there is no `WrapRow`.
- Signature: none needed. Make it a compact dial set that matches ChainRules.
- Effort: S.

### 14. FranchiseeCard — you are a franchisee
- File: `CompanyFranchise.swift:9`. Kind: component (company page Expansion, `EntityExpansion.swift:41`).
- Looks like: a `MoreBlock` "Franchise" with the brand name trailing, `FlatRow`s (royalty, marketing fund, brand word, quality vs standard, contract end, royalties owed), and a TinyButton in red tint "Leave the franchise · buyout X".
- Motion: haptics on leave (`:42-43`). The quality-below-standard warning is red text only.
- Why web: a terms sheet. Being under someone else's brand has no brand presence: no logo, no franchisor colours.
- Signature: the franchisor's brand plate framing the card. When quality drops below standard, a "warning letter" envelope slides in with a strike counter.
- Effort: S-M.

### 15. FranchisingEntry — entry row
- File: `CompanyFranchise.swift:49`. Kind: component (Growth page of ChainView).
- Looks like: a `CardRow` with a group glyph, title, subtitle, units value and a red badge for waiting applicants.
- Smell: `ChainView.swift:34` passes `sum.franchisingCompanyID ?? sum.stores.first?.id ?? 0`, so company id 0 is used as a fallback.
- Effort: S.

### 16. FranchisingScreen / FranchisingBody — franchising out
- File: `CompanyFranchise.swift:68` (screen), `:109` (body). Kind: screen.
- What the player does: launches franchising (pre-launch card with `PrimaryAction`), toggles applications, sets the starting royalty (4/6/8/10%) and set-up help, reviews applicants, views the unit network and master franchises.
- Looks like: a `SettingsPage`. A hero `Card` shows "N franchisees", brand word, applicants waiting, income last week in accent colour, and a 3-item FigureStrip (`:201-225`). Then the Settings block (toggle, two SegmentedPills), the Applicants list (`EntityCard` with IconCircle person glyph, a "Talk ›" label and an "Own money" RateBar), "Sales by unit" as a Swift Charts horizontal `BarMark` (gold, or loss red if the unit loses money; `:244-261`), city groups of unit cards with a red "End contract…" TinyButton, and Master franchise `EntityCard`s with a flag emoji.
- Motion: `Haptics.tap()` on toggle and terms (`:148,154`). Haptics on launch and terminate. The Chart does not animate in (and the slice does not use `OrgMotion.chart`, `OrgMotion.swift:7`). New applicants and new units appear with no transition.
- States: "No applicants right now. Brand strength attracts more." and "No unit has opened yet…" are plain caption cards. `LevelLockCard` covers the locked state. The pre-launch pitch is one caption plus a button.
- Dead-end copy: the Master section tells the player "Sell the master rights of a country from Group › Ownership › Sell." (`:366`). That is a navigation instruction in text, not a link.
- Perf: the chart frame height is `units × 26 + 8` (`:259`) with no cap, so 60 units gives a 1,568pt chart. All unit cards sit in non-lazy stacks. `coverage(a)` calls `standardTalkTerms` and `talkSums` per applicant per render (`:312-316`). `cityGroups` re-groups in body. `franchiseSystem` JSON is parsed in body.
- Why web: settings toggles plus a bar chart plus card lists, inside a page literally named SettingsPage.
- Signature: a "franchise map" with your brand pin glowing at home and a constellation of unit pins that pop on as units sign. Weekly royalty income flows back to the centre as small coin streaks along the lines.
- Effort: L.

### 17. FranchiseTalkView — negotiate with an applicant
- File: `CompanyFranchise.swift:371`. Kind: screen (pushed from an applicant card).
- What the player does: reads the applicant's opening line, sets the offer (entry fee, royalty, help, profit share, contract length), sees "They need / Their profit / Yours" figures, and taps "Send offer". The reply is appended to a log.
- Looks like: a chat built from plain `Text` blocks with a 1.5pt left or right rule (gold for the player, hairline for them) (`:441-449`). There is no avatar, no bubble shape and no typing beat. Below it sits a `MoreBlock` "Your offer" with 4-5 `SegmentedPill`s and FlatRows. Patience shows as the caption "Seems <feeling>." (`:416`).
- Motion: `Haptics.tap()` on send (`:418`) and success or warning at the end (`:472,476`). Log entries appear instantly with no scroll-to-bottom. That means after "Send offer" the reply lands above the offer form, possibly off-screen, in a long `ScrollView`.
- States: "This applicant has moved on." (`:437`). When `finished` is set, the form is replaced by a "Back to the franchise" button. A walk-away gives no headline beyond the log line. The applicant is not visible as a person at all, so the face is missing.
- Why web: a form with a transcript above it.
- Signature: a sit-down meeting. The applicant's face across the table and a patience meter of three coffee cups that empty one per rejected offer. Signing ends in a handshake and a contract stamp that drops onto the screen.
- Perf: `e.franchiseApplicants(companyID:)` is searched and `talkSums` computed on every body pass, including every pill change. That is acceptable but repeated.
- Effort: L.

### 18. FranchisesView — "Apply to franchises" shelf
- File: `FranchiseBrandsView.swift:8`. Kind: screen (Group tab, `GroupView.swift:49`).
- Looks like: an "Entry from <cheapest fee>" display figure and two captions (`:35-47`), then `PlayerFranchiseShelf` (other file), then one `MoreBlock` per trade with hairline-separated `FranchiseBrandRow`s.
- Motion: none.
- States: an `EmptyState` with a clock glyph, "No brand takes franchisees right now". The player shelf still renders below it.
- Inconsistency: horizontal padding is `Theme.Space.page` (`:26`). ChainView uses `Theme.Space.margin`, and BrandMeetingView and StartFranchisedView use `Theme.Space.l`.
- Perf: every `FranchiseBrandRow` calls `franchiseApplication`, `franchiseStatus`, `franchiseeSteps` and `franchiseEntryFee` in body, all in a non-lazy VStack. `e.franchiseBrands()` runs in body.
- Why web: a catalogue list with a headline price.
- Signature: brands as a wall of storefront "cards" with their own colours, like a trade-fair stand. Applying slips an envelope into the brand's mailbox, and the step tracker advances with a postmark.
- Effort: M-L.

### 19. FranchiseBrandRow — one brand
- File: `FranchiseBrandsView.swift:90`. Kind: component.
- Looks like: an `EntityCard` with an IconCircle group glyph (the same generic glyph for every brand; there is no brand logo), name, tier, a 3-figure strip, `FranchiseStepsList`, and the next action (status line, Meet / Talk again / Start buttons, or a "Apply" QuietButton that opens `SignPopup` in a centerSheet).
- Motion: haptics on apply (`:130-131`). The `SignPopup` (defined elsewhere) is the only ceremonial moment.
- Smell: the `.centerSheet` is attached to a Button inside every row (`:125`), which means many sheet hosts in one list.
- Effort: S-M.

### 20. FranchiseStepsList — progress steps
- File: `FranchiseBrandsView.swift:60`. Kind: component.
- Looks like: a text list with Unicode marks (✓ ▶ … ✕ ○) as the status icons (`:63-71`).
- Motion: none. Step changes are not animated.
- Why web: an HTML ordered list with glyph bullets.
- Signature: a vertical track with nodes. The current node pulses, and completing one fills the track segment.
- Effort: S.

### 21. BrandMeetingView — negotiate with a brand
- File: `FranchiseBrandsView.swift:165`. Kind: screen.
- What the player does: steps through terms (entry fee, royalty, fit-out cover, rent cover, vehicles) with left and right arrow buttons, taps "Propose these terms", reads the reply in a `NoteCard` (green, ivory or red tint), then "Sign this deal". Facts sit in an expandable `MoreBlock`.
- Looks like: a NoteCard as the brand contact's voice, a terms block of rows (title, ← value →), two equal `QuietButton`s side by side (Propose / Sign), and a facts strip.
- Bug: the stepper wraps around (`:318,321` use modulo). Pressing → at "30% off" jumps to "Pay 30% more". Royalty wraps the same way. A negotiation dial must clamp.
- Weak hierarchy: "Sign this deal" uses the same `QuietButton` as "Propose" (`:220-227`). The commit action is not primary.
- Motion: none. No haptic on propose. On sign: haptic, toast and dismiss (`:238-239`). The reply swaps text instantly.
- States: a NoteCard for not eligible / apply first. No loading state is needed.
- Why web: a form with steppers.
- Signature: the brand's contact across the table, with each counter-offer slid over as a paper term sheet with struck-through numbers and the new ones handwritten. An accept is a pen signature drawn on the sheet.
- Effort: M-L.

### 22. StartFranchisedView — start under a brand
- File: `FranchiseBrandsView.swift:326`. Kind: screen / flow step.
- What the player does: picks a city and name, picks premises (`PremisesPicker`, other file), reads `HeroFigure` "Total to find", a start-up cost block and four risk NoteCards, then "Review and start" (QuietButton) opens a confirm, after which the app opens the new company.
- Looks like: a long form ending in a disclaimer list.
- Crash risk: `country.cities[0].id` (`:352`) traps if a country has no cities.
- Motion: haptics on the outcome (`:442-447`). The new company opens with `store.openCompany` and no ceremony.
- States: "These terms have expired. Meet the brand again." (`:368`), bare text. The `if let fp` (`:358`) shows nothing when the plan is nil, and the screen just ends after the city field.
- Why web: a checkout page.
- Signature: a grand opening. The brand's sign is hoisted over the chosen premises photo or illustration, then a ribbon-cut transition into the new company's page.
- Effort: M.

### 23. CompanySupply — Suppliers page
- File: `CompanySupply.swift:8`. Kind: screen content (pushed as `SettingsPage("Suppliers")` from `CompanyOperationsSheets.swift:26`).
- What the player does: sees "You supply" listing cards (if the company sells on the supply market), Items and each supply group (Stock / Upkeep / Transport / Services) as `SupplySection` card lists of `SupplierListRow`, then "On the way" shipments, and a "More → Order stock once" row that pushes `StockOrderPopup`.
- Looks like: headline-titled sections with rounded `P.card` panels of rows (logo 40pt, item name, supplier name, price, and a pill: Pick one / Late / fit). This is the most "game-like" supply list thanks to the supplier logos.
- Motion: `Haptics.tap()` on row tap (`SupplierProfileScreen.swift:172`). `AcctPressStyle`. The list does not animate when a week ticks (`market.sync` on week change, `:54`).
- States: `EmptyState` "Nothing to supply yet" (`:44-46`).
- Perf: body calls `supplyLines`, `supplierInputs`, `salesItems` and `SupplierFacts.make` for every item and line. `make(.item)` calls `itemPage`, `itemRepickWeeksLeft` and `itemCancelFee` per item. `yourSupply` filters market listings per line. All in non-lazy stacks.
- Oddity: `StockOrderPopup` is pushed inside a `SettingsPage` (`:51`) yet sets `.centerSheetTitle("Order stock")` (`SupplyLandedViews.swift:99`) and uses `.popupText` styles. It is a popup-styled view living in a pushed page, so typography and title handling do not match the page.
- Signature: a goods-in "loading dock": each supply line as a bay, with a reliability light (green / amber / red) and the next delivery's truck parked or en route.
- Effort: M.

### 24. SupplierListRow — one supplier line
- File: `SupplierProfileScreen.swift:164`. Kind: component.
- Looks like: logo, title, supplier and a "Yours" mark, price, pill, chevron. Clean, but a list cell.
- Motion: tap haptic, `AcctPressStyle`.
- Effort: S.

### 25. SupplierProfileScreen — one supplier
- File: `SupplierProfileScreen.swift:205`. Kind: screen (route `.supplier`, `CompanyRouteDestinations.swift:39`).
- What the player does: sees the supplier company card (logo, banner, owner, friend button, facts), a `ListingStats` price plus reliability meter, "What they deliver to you" and "Terms" FlatRow groups, then Change supplier (primary), Negotiate (secondary) and End this supply (secondary, loss tint).
- Looks like: the seller's banner as the page backdrop (`.screenBackdrop`, `:274`) and a banner behind the header (`SupplierKit.swift:196-201`). This is the most "owned" page in the slice. The body is still label-value rows.
- Motion: `Haptics.success/warning` on end (`:342-343`). The `ReliabilityMeter` capsule is static. Sheets open with shared centerSheet chrome.
- States: `EmptyState` "This supplier is gone" with a Back button (`:222`). It deliberately does not pop itself, which is good. Cooling shows as the caption "They will talk again in week N."
- Why web: a profile page with spec rows.
- Signature: a reliability meter built as a delivery log strip: the last N deliveries as little crates, on time in gold and late in red, filling in left to right on appear.
- Effort: M.

### 26. SupplierNegotiateSheet — ask for a discount
- File: `SupplierProfileScreen.swift:357`. Kind: popup.
- Looks like: a subtitle, an "Extra discount" row with a % and `StepperPill` (0.5-6%), a counter line and a risk message. The footer reads Close and Ask, or Take it.
- Motion: haptics on agreed, refused and walked away (`:398,405,407`). The counter-offer replaces the stepper with no transition. Refusal is red text.
- Why web: a dialog with a stepper.
- Signature: a haggle dial where your ask needle and their limit needle converge. A walk-away slams a "closed" sign with the reopening week.
- Effort: M.

### 27. SupplierCompanyCard / SupplierTile / SupplierLogo / SupplierOwnerLine / SupplierFact / YoursMark / FitMark — supplier kit
- File: `SupplierKit.swift:180`, `:239`, `:259`, `:273`, `:305`, `:82`, `:7`. Kind: component.
- Looks like: a banner header with a 0.5 scrim and white text, an owner line with avatar and chevron, an "Add friend" secondary button, and fact rows.
- Motion: `Haptics.tap()` on owner open (`:281`) and `Haptics.success()` on friend sent (`:349,358`). Banner `BackdropFill` may animate (defined elsewhere).
- Design smell: `FillInFriends` (`:164-177`) lets the player "friend" generated fill-in owners. The request is stored on the device and "shown as sent and never answered". It is a fake social loop that can never resolve.
- Perf: `SupplierCompanyCard.owner` (`:187-190`) calls `SupplierOwnerProfile.profile(...)` on every body pass for fill-in sellers. That function hashes, filters `SeasonRewards.all`, encodes an avatar look and calls `Date()`. Because of the `Date()` call, `lastSeen` drifts each render. `SupplierCompany.fillBackdrop` filters `SeasonRewards.all` per call (`:46-50`).
- Effort: S-M.

### 28. SupplierOwnerProfile — the supplier owner's player card
- File: `SupplierKit.swift:121`. Kind: screen (route `.supplierOwner`).
- Looks like: reuses `PlayerProfileView`. For fill-in owners it builds a seeded fake profile (badges, level, companies, privacy).
- Motion: whatever PlayerProfileView has (out of slice).
- Effort: S (owned by the profile slice).

### 29. CompanySupplierRecords — supplier records list
- File: `CompanySupplierRecords.swift:6`. Kind: component (Money section, `CompanyMoney.swift:66`).
- Looks like: a bank-app `CardSection` "Supplier records" with an `AcctSearchField`, `SupplierRow`s (glyph, name, relationship · discount, open bills in caution colour), and "Show all N" / "Show fewer".
- Motion: `Haptics.tap()` on show-all (`:38`). `AcctPressStyle`. The expansion is not animated.
- States: "No supplier matches." The section is hidden when there are no records.
- Perf: calls `e.supplierRecords` twice when search is empty (`:16-17`). Both calls return the same list. A `BankFmt` is constructed per row (`:33`).
- Effort: S.

### 30. CompanySupplierRecordPage — one supplier record
- File: `CompanySupplierRecords.swift:59`. Kind: screen.
- Looks like: bank-statement styling (`AcctPanel`, `AcctLabel`, `AcctRow`) with an initials circle, an "Agreement and terms" FlatRow panel, and "Purchases and deliveries" transactions linking to `BankTransactionDetailScreen`. Hard-coded spacings 14/18/8/16/12/3 (`:69,78,87-91,106,121`) instead of `Theme.Space`. It is the only screen here with no `ledgerBackground()`; it uses `backdrop:` on `appScreen` (`:82`).
- Motion: press style only.
- States: `AcctNotice` "This supplier is no longer on record" and "No purchases booked yet".
- Why web: it is literally a bank statement.
- Signature: none needed. This is the ledger fiction, so keeping the accountancy look is right. Add a small "paid" stamp animation on settled bills.
- Effort: S.

### 31. StockOrderPopup — one-off stock order
- File: `SupplyLandedViews.swift:56`. Kind: flow step (pushed page with popup typography).
- What the player does: reads a shelf status line, sees up to 6 `SupplyListingCard`s ranked by landed cost, taps one to expand an "About X with freight and customs, paid now." line and a `PopupOptionButton("Order from …")`.
- Looks like: text-heavy cards (5-7 caption lines each: owner, company · trade · place, line · price · quality, capacity · lead · minimum, landed cost lines, limits, availability). `FitMark` floats under each card unaligned (`:110`).
- Motion: tap haptic on card (`SupplyMarketViews.swift:47`). Expansion has no animation. Order: haptic plus `store.outcome` popup (`:123-125`).
- States: "No player offers stock your trade uses right now." / "This company holds no stock to order." Both plain captions. No "already ordered this week" state.
- Why web: a comparison-shopping result page.
- Signature: a shelf gauge (held vs target) that fills to the target line as you hover an offer. Ordering sends a crate down onto a truck that drives off into "On the way".
- Effort: M.

### 32. SupplyListingCard — market listing
- File: `SupplyMarketViews.swift:25`. Kind: component.
- Looks like: `Button(.plain)` containing up to seven text lines and chips ("Known supplier", friend tag, delivery word). There is no logo, although `SupplierLogo` exists and `CompanySupply` uses it.
- Motion: tap haptic only. No selected state is drawn when `pickedID` matches (the selection is invisible except for the expanded text below).
- Effort: S.

### 33. LandedCostLines — price breakdown
- File: `SupplyLandedViews.swift:23`. Kind: component.
- Looks like: one or two caption sentences: "Landed cost X a unit: price + freight + customs".
- Signature: a stacked mini bar (price / freight / customs) so the breakdown is seen, not read.
- Effort: S.

### 34. InTransitSection — "On the way"
- File: `SupplyLandedViews.swift:130`. Kind: component.
- Looks like: a caps label and a `glassSurface()` panel of rows: supplier, goods value, "Arrives in N weeks · from X", a caution line when held at the border, and a perishable warning.
- Motion: none. Arrivals simply disappear from the list.
- Signature: each shipment as a route line with a moving vehicle icon at its progress fraction. A border hold shows a barrier with a timer, and an arrival bounces the crate into the shelf count.
- Effort: S-M.

### 35. SupplyCost / SupplyWords — dead components
- File: `SupplyLineViews.swift:8`, `:27`. Kind: component.
- No call sites in the app (grep for `SupplyCost(` and `SupplyWords(` returns nothing). Dead code: delete it, or adopt it in the redesign.
- Effort: S.

---

## Cross-cutting

1. **Motion is close to zero.** The only bespoke animation is the org-arrival set (`.orgArrivals`, `.orgEdge`, `.orgConnector`, `.orgPin`, `.orgRow`) on chain location rows (`ChainView.swift:253,314-317`). Every other state change in 13 files (rule set, applicant signs, unit opens, supplier changed, order placed, shipment arrives, chain founded) is an instant swap plus `Haptics.*` plus a toast or outcome popup. There are no sounds anywhere in the slice. There are no `matchedGeometryEffect`, `contentTransition(.numericText)`, `phaseAnimator` or `keyframeAnimator` calls.
2. **Feedback pattern is uniform but flat:** `store.act` → switch → `Haptics.success/warning` → `store.show(text, tone:)`. Some pill-driven settings (ChainRulesSection, StoreRules, FranchisingBody pills) fire `store.settle` toasts with no haptic, or only `Haptics.tap()`. The pattern is inconsistent across sibling settings.
3. **Two visual dialects.** Chain and franchise views use `Theme.ink/inkSoft/gold` with `MoreBlock`, `EntityCard` and `TinyButtonStyle`. Supply views use the `outsidePalette` `P.*` with `PageGroup`, `SupplySection`, `LedgerRow` and `AcctPressStyle`. Supplier records use the bank `Acct*` kit with hard-coded spacings. The same `SupplierRow` is rendered in a Theme context (ChainSuppliers) and a P context (records).
4. **Settings-page framing for game moments.** `ChainRulesScreen`, `FranchisingScreen`, `CompanySupply` (from its caller) and `StockOrderPopup` (in `CompanyOperationsSheets`/`CompanySupply`) all sit inside `SettingsPage`. That is the strongest "web form" signal here.
5. **Primary actions undersold.** Big commitments use `QuietButton`: Add location (`ChainLocationViews.swift:227`), Sign this deal (`FranchiseBrandsView.swift:226`), Review and start (`:402`). Destructive actions use small red `TinyButtonStyle`: Leave franchise, End contract. The size and weight of a button does not match the size of the decision.
6. **No art for the fiction.** Brands, franchise units, applicants, chain stores and shipments use generic `IconCircle` glyphs (`Glyph.group`, `Glyph.home`, `Glyph.person`, `Glyph.world`). Only supplier logos and banners (`SupplierKit`) and trade thumbnails give identity. The Unicode marks in `FranchiseStepsList` and SF Symbols in `ChainHeadOffice` break the glyph system.
7. **Performance pattern:** heavy engine reads in `body` with non-lazy stacks: per-row `structureTree` linear search (ChainStoreComparison), the whole-game `supplyLinks()` (ChainSupplyOverview), per-applicant `talkSums`, per-brand status and step calls, an uncapped chart height, a fill-in profile rebuilt per render with `Date()`, and a doubled `supplierRecords` call. Nothing here uses `LazyVStack`.
8. **Bugs and dead ends to fix in the pass:**
   - BrandMeeting steppers wrap around instead of clamping (`FranchiseBrandsView.swift:318,321`).
   - `country.cities[0]` can crash (`FranchiseBrandsView.swift:352`).
   - The ChainAttention copy points to a section that does not exist (`ChainView.swift:183`).
   - The Master franchise text gives directions instead of a link (`CompanyFranchise.swift:366`).
   - `SupplyCost` and `SupplyWords` are unused (`SupplyLineViews.swift`).
   - `let active = all` is a dead alias (`ChainSuppliers.swift:47`).
   - Two confirm hosts are stacked in ChainView and ChainStoreComparison.
   - The FranchiseTalk reply lands above the form with no scroll-to-bottom.
   - Fill-in friend requests never resolve (`SupplierKit.swift:164`).
   - ChainView is reachable only from a store's page (`CompanyChain.swift:58`).
   - Padding is inconsistent across sibling screens: `page` vs `margin` vs `l`, and `maxWidth` 1100 vs 760 vs 560.
