# Map: company-assets-items

Slice: 24 files under `native/App/Ledger/Features/Companies/` (about 5,000 lines). All paths below are relative to `native/App/Ledger`.

## Overview

This slice is the "stuff a company owns and sells" layer: power plants and oil fields, salmon pens, equipment and vehicles, inventory, property, IT security, a football club, the stock-exchange card, software products, labour rules, the sales item list with its price sheet, supplier picker, new-item and marketing sheets, staff growth, research, the personal giving screen, promise chips, and three car-trade surfaces (new-car dealer, brand contract, used-car yard).

Today almost every surface is built from the same four bricks: `PageGroup` / `LedgerSection` headings, `FigureStrip` / `FigureCard` stat rows, `FlatRow` label-value rows, and `EntityCard` + `IconCircle` + `TinyButtonStyle` "Buy…" rows. Actions go through `PendingAction` confirm dialogs (`confirmAction`) and finish with a `store.show` toast and a `Haptics.success/warning`. That is the whole feedback vocabulary.

Motion in the entire slice is four call sites:
- `CompanyProperties.swift:127` `Motion.animate(Motion.quickAnimation)` toggling the tenants list
- `CompanyProperties.swift:212` `MoneyBurst` on a property sale of 50k or more (the only bespoke money moment in the slice)
- `ItemPriceSheet.swift:279` `Motion.animate(Motion.quickAnimation)` for the "More" fold
- `GrowthBrandResearch.swift:58` `Motion.revealAnimation` filling the readiness bar (reduce-motion aware)

There are no `.transition`s (every `if open { … }` pops in), no `contentTransition(.numericText)` on any figure, no `matchedGeometryEffect`, no `PhaseAnimator`/`KeyframeAnimator`, and no sound anywhere in the slice. The only real art is `ShopPhoto` on the equipment detail hero, `SlotImage` thumbs in equipment rows, and `UsedCarPhoto` (four generic stock car photos chosen by keyword). Everything else is glyph-in-a-circle.

The result reads as a well-organised admin console. The fiction (turbines spinning, oil gushing, fish growing, a stadium filling, a showroom of cars, a lease being signed) never shows up visually; it lives only in caption text.

---

## Surfaces

### 1. CompanyEnergy (power branch): `Features/Companies/CompanyEnergy.swift:30`
- **Kind**: tab/section inside the company section screen (`CompanySectionScreen.swift`), shown for `company.type == "power"`.
- **Reach / do**: company > section "Plant". Read output, pick MW with `StepperPill` (1...100, step 5), order turbines via confirm.
- **Looks**: `MoreHeader` (glyph `Glyph.invest`, generic), `PageGroup("Power plant")` with a 3-cell `FigureStrip` (Producing MW, Being built MW, Output MWh), two `FlatRow`s (average price, market index tinted by 0.85/1.15 thresholds :64). "Build more" group: big "N MW" headline, stepper, `InfoLine`, `TinyButtonStyle` "Order N MW…" (:76). No plant art, no capacity visual, no build-progress bar even though `weeksToReady` exists (:59 only as sub-text).
- **Motion / feedback**: `Haptics.success/warning` :79-80, toast. No animation.
- **States**: no plant (`p == nil`) silently shows zeros everywhere; no first-time explanation. No in-construction visual.
- **Why it reads as a form**: a stepper and a small text button ordering power stations; the biggest number on screen is the stepper value, not the plant.
- **Signature moment**: a turbine silhouette row, one per built MW block, blades spinning at a speed tied to last week's output; ordered blocks appear as scaffold ghosts that fill in week by week.
- **Perf**: fine; `engine.powerPlant` / `turbinePrice` per body.
- **Effort**: M

### 2. CompanyEnergy (oil branch): `CompanyEnergy.swift:135`
- **Reach / do**: same section for oil companies. View fields, buy stakes (three fixed sizes 2/5/10 M bbl, :165), drill exploration well.
- **Looks**: `FigureStrip` (fields, last week kbbl, oil price), market-index `FlatRow`; fields as `EntityCard` rows with `IconCircle(Glyph.invest)` :98 and "x.x M bbl left" caption; stakes as `EntityCard` with `Glyph.market`; drill card uses `Glyph.hire` :168 (a hiring glyph for a drill: wrong icon).
- **Motion / feedback**: `askToDrill` :186-190 haptic + toast. A discovery, the most dramatic gamble in the slice, resolves to the toast "Discovery. Check your inbox." A dry well is "A dry well." in a toast.
- **States**: empty fields has a caption card :156. Depleted fields only differ by sub-text. No "drilling in progress" state.
- **Why form-like**: three identical "Buy…" rows that differ only by a number; the drill gamble has no tension.
- **Signature moment**: the drill sequence: a short cross-section animation of a bit descending through strata (0.8-1.2 s), then either a black gusher burst with heavy haptic, or dust and a soft thud. Fields as a depletion gauge (oil column draining) instead of text.
- **Perf**: fine.
- **Effort**: M (drill moment L if fully illustrated)

### 3. CompanySalmon: `CompanyEnergy.swift:195`
- **Kind**: section (fish farm). Lives in the energy file, unrelated.
- **Reach / do**: company section "Fish". See cohorts, toggle auto-stock and harvest.
- **Looks**: `FigureStrip` (fish k, biomass t, price/kg), each cohort an `EntityCard` with a `RateBar` "Ready to harvest" :226. Two system `Toggle`s tinted gold :235-236.
- **Motion / feedback**: none; toggles call `store.act` and `store.saved` without checking the result. No haptic.
- **States**: empty-pens caption :216. Static "About 18 months to harvest." line always shown :230.
- **Why form-like**: settings toggles and bars; no fish.
- **Signature moment**: each cohort as a pen ring seen from above with fish dots that grow in size with `kilosEach`; harvest flips a pen to empty with a silver ripple.
- **Perf**: reads `company.value("flags")` JSON twice per body; fine.
- **Effort**: M

### 4. CompanyEquipmentScreen: `Features/Companies/CompanyEquipment.swift:8`
- **Kind**: screen (pushed from `CompanyOperationsSheets.swift`).
- **Reach / do**: company > Equipment. See missing items (open TechPro), machines per unit, vehicles, software plans; tap any row to open the detail.
- **Looks**: header line "N machines · M vehicles" + `AcctPill` "N need attention"/"All in order" :73-77. Sections are `PageGroup`s of `EquipmentListRow` (52pt photo thumb, name, detail, wear bar, pill, chevron). "Missing but needed" group with "Opens TechPro" trailing caption :95. Running costs `LedgerRow` :201. Max width 760, leading aligned.
- **Motion / feedback**: row tap `Haptics.tap()` (EquipmentKit :55); `AcctPressStyle`. Push uses default `navigationDestination` :37. No animation of wear, no attention pulse.
- **States**: no-equipment `EmptyState` :22; company gone :42; per-section "None owned" caption :134/:175. No loading. Attention state is only a pill count.
- **Why form-like**: a settings list. A fleet of machines with wear is a natural "garage/workshop floor" but it is rows with chevrons; the attention count is a pill, not a call to act.
- **Signature moment**: a workshop strip at the top: unit thumbnails standing side by side, worn ones tilted with a warning glint, in-repair ones on a lift; tapping zooms the thumbnail into the detail hero (matched geometry into `ListingHero`).
- **Perf**: `ScrollView { VStack }` not lazy; fine for tens of rows, poor for big fleets (each vehicle is a row). `header` recomputes `shortNeeds` and flatMaps all units each body (:64-69). Each row has `EquipmentWearBar` = `GeometryReader` in a row, plus `SlotImage` decode per row.
- **Effort**: M

### 5. EquipmentDetailScreen: `Features/Companies/EquipmentDetailScreen.swift:30`
- **Kind**: screen pushed from #4.
- **Reach / do**: tap any equipment row. Service, repair (vehicle via garage `Menu`), replace in TechPro, sell on Marketplace, sell now, sell all, return lease, cancel plan, end lease.
- **Looks**: the richest screen in the slice: 240pt `ListingHero` with `ShopPhoto` and status `ListingPill` :164-168, title, `.display` value figure "value now", `ListingPanel` with wear label and 8pt `EquipmentWearBar`, `PageGroup("Details")` of `FlatRow`s, then a stack of up to five full-width buttons (Primary, Secondary x3, Tertiary) :208-254. The vehicle "Repair" button is a hand-rolled capsule `Menu` label :227 that does not match `PrimaryButtonStyle`.
- **Motion / feedback**: haptics only on end-lease :332 and move-to-inventory :366/368. Service success :286 has no haptic. Sell actions toast then `dismiss()` immediately (:296, :305, :315), so the player sees the screen vanish under the toast. No hero animation on wear change.
- **States**: "This item is gone" with auto-dismiss on appear :72-73. Bugs: `askSellVehicle` :314 says "Vehicle returned." with tone "good" whenever `v == 0`, including a failed sale. `askSellUnit` uses `destructive: false` with `tone: .danger` (:293), same for others; inconsistent.
- **Why form-like**: a hero photo then a wall of five equal-weight buttons; servicing a machine gives a toast "Serviced.".
- **Signature moment**: service: a wrench sweep across the hero and the wear bar refilling from current to full with a ratchet haptic per tick; sell: the hero card slides off to the right with a price tag stamping on it before dismiss.
- **Perf**: `facts()` calls `ownedEquipment`, `equipmentNeeds`, `tradeInfo` on every body (:89-92); `carRepairGarages` in body :223. Hero `ShopPhoto` decode at 240pt.
- **Effort**: M

### 6. EquipmentListRow / EquipmentWearBar: `Features/Companies/EquipmentKit.swift:40` / `:20`
- **Kind**: component (shared by #4).
- **Looks**: 52pt `SlotImage`, two-line name, one-line detail, wear capsule (gain >= 0.8, inkSoft >= 0.48, loss below :30), `AcctPill`, chevron.
- **Motion**: `Haptics.tap()` :55; `AcctPressStyle`. Wear bar has no animation.
- **Gaps**: wear bar middle band is `inkSoft` grey, so "fine but not new" reads as disabled; `GeometryReader` per row.
- **Signature moment**: wear bar animates down from 100% to the current value once when the list first appears, so worn machines "settle" visibly.
- **Effort**: S

### 7. CompanyInventorySection: `Features/Companies/CompanyInventorySection.swift:7`
- **Kind**: section embedded in `CompanySales.swift`.
- **Reach / do**: on a used-car dealer, stock personal inventory into the showroom; on a repair shop, repair personal inventory items.
- **Looks**: `PageGroup` "From your inventory" / "Your inventory to repair", rows of title + "condition · worth X" caption and a compact secondary button. No thumbnail, though inventory items have art elsewhere (Marketplace).
- **Motion / feedback**: none at all. No haptics; repair success shows nothing (:55 only handles failure).
- **States**: hidden when empty (fine). No in-repair state shown.
- **Why form-like**: plain text rows with a button; moving your own item into your own shop has no sense of transfer.
- **Signature moment**: "Stock it" flies the item thumbnail from the row into a showroom slot counter.
- **Perf**: filters the whole `e.inventoryItems` calling `inventoryStockProblem` / `inventoryRepairOffers` per item (:18-22), then calls `inventoryRepairOffers` again per row (:36). Double engine scans each body.
- **Effort**: S

### 8. CompanyProperties: `Features/Companies/CompanyProperties.swift:7`
- **Kind**: section (pushed via `CompanyOperationsSheets.swift`) + property detail sheet `propertySheet` :94 via `centerSheet` (.medium, tone .investment).
- **Reach / do**: company > Properties. See portfolio stats, open a property (renovate, view tenants/buyers, lease, sell, sell to tenant), pick a mortgage LTV and buy from a monthly list.
- **Looks**: a `Card` with two `StatStrip`s (6 cells) and a caption2 footer that crams count, yield, units and a disclaimer into one dot-joined line :33. Owned list and listings are `SettingsTable` / `SettingsTableRow` (settings-app look) :62, :191. Detail sheet is a `PeopleSheet` wrapping a `Card` wrapping a pointless `ForEach([p])` :106 and nested VStacks :104-105. Actions are inline text buttons (`popupText(.effect)` / `.risk`) :124-132. Tenants list is an indented block with a 0.5pt left rule :181. Mixes `textStyle`, raw `.font(.caption2).foregroundStyle(Theme.ivoryFaint)` :51, :187-190, and `popupText` on the same screen.
- **Motion / feedback**: tenants toggle animation :127 (content pops in with no transition); `MoneyBurst` on big sales :212 (the only money animation in the slice); haptics on buy/sell/renovate/lease. `sellBuilding` success has a haptic but no burst, even though it is a premium sale (:231-232).
- **States**: empty owned list caption :59; gone-property sheet text :99. Listings `SettingsTableRow(opens: .sheet)` :194 but tapping opens a confirm dialog, not a sheet; the chevron promises the wrong thing. Renovate shows no cost until the confirm.
- **Why form-like**: property is the most visual asset in the game and it is a settings table of names and prices. No building image, no condition visual, no vacancy picture.
- **Signature moment**: each property as a small facade card whose lit windows equal occupancy; renovate repaints it with a wipe; selling stamps "SOLD" and launches the existing `MoneyBurst`.
- **Perf**: `propertyPortfolio` computed in body and again in sheet; `tenantOffers` in body when open. Fine.
- **Effort**: L (needs property art)

### 9. CompanySecurityCard: `Features/Companies/CompanySecurity.swift:7`
- **Kind**: component card inside `CompanyCoverage.swift`.
- **Reach / do**: pick protection level (radio-style rows), leave to manager, toggle offline backups, train staff.
- **Looks**: `PageGroup` with risk text trailing (hard-coded `.font(.system(size: 11))` :16), 3-cell `FigureStrip`, level rows with check/ring glyph and hard-coded 13.5pt font :63, two `TinyButtonStyle` buttons, "Last: …" log line.
- **Motion / feedback**: `Haptics.choose()` :58, `Haptics.tap()` :38, success :43. No animation of the check moving between levels.
- **States**: no "attack happened" state beyond the last-log caption.
- **Why form-like**: radio list; "Stopped N attacks caught" is a number in a strip.
- **Signature moment**: a shield emblem whose layers match the level; a blocked attack in the log shows as a deflect spark on the shield the first time the card is seen after it happened.
- **Perf**: fine.
- **Effort**: S

### 10. CompanyClub: `Features/Companies/CompanyClub.swift:10`
- **Kind**: tab (club company) + five sub-pages pushed via `navigationDestination(item: $part)` into `SettingsPage` :32-34 (Budget, Staff, Transfers, Sponsors, Table).
- **Reach / do**: company > Club. See season, form, stadium; drill into budget (wage share and ticket level `SegmentedChoice`), staff (hire/dismiss manager and assistant from candidate cards), transfers (three tier cards, "Sign…" disabled when window closed), sponsors (slot offers), league table.
- **Looks**: `MoreHeader` with empty blurb `""` :23; `PageGroup` titled "League · season N" with a 6-cell `FigureStrip`, "Recent form" as a `FlatRow` with an empty value and then a row of W/D/L letters in 12pt :103-104; stadium as an `EntityCard` with `Glyph.gym` :122; past seasons as `FlatRow`s. Hub is a `SettingsTable` :43. Table page uses `SharpTable` rows.
- **Motion / feedback**: haptics on hire, dismiss, sign. No animation, no transition for candidate list appearing :172.
- **States**: no league data caption :28. Candidates empty -> warn toast. Transfer window closed only disables the button. `Part.season` case exists but nothing navigates to it (season shows inline): dead branch :56. `rule: n >= 0` :110 is always true, so the first past-season row draws a stray rule.
- **Why form-like**: owning a football club is pure spectacle in the fiction; here it is a settings table with a "Table" row whose note is empty. Form is letters, the stadium is an icon.
- **Signature moment**: matchday: the stadium card as a stylised bowl that fills with crowd colour to `fill`, form as coloured pips that light in sequence; signing a sponsor slides the sponsor name onto a kit silhouette.
- **Perf**: `clubSummary` called in body and again in each sub-page; `transferWindow` twice. League table ForEach not lazy (about 20 rows, fine).
- **Effort**: L

### 11. ClubMarketView + offer sheet: `CompanyClub.swift:358`, `:432`
- **Kind**: screen (from `GroupView.swift`) + `centerSheet(item:)` offer sheet.
- **Reach / do**: Group > football clubs. Pick a country (`Picker(.menu)` :377), browse clubs for sale, make an offer at 90/120/180/300% of value, found a new club.
- **Looks**: `MoreHeader`, a system menu picker, `EntityCard` rows with `Glyph.achievements` for every club, "Yours" `Chip`. Offer sheet: four `EntityCard` buttons with price and percent, then the answer text, a purchase plan paragraph and a `TinyButtonStyle` buy button :442-448.
- **Motion / feedback**: haptics on buy/found. Answer swaps in with no transition; the negotiation result (accept/counter/reject) is just text.
- **States**: clubs list can be empty with no message. Offer rejection has no distinct visual.
- **Why form-like**: buying a club, a career-defining purchase, is pressed through a "Make an offer" tiny button and a text reply.
- **Signature moment**: club crests (generated from name/colours) and an offer sheet that plays as a sealed envelope opening to "Accepted" / "Counter at X" / "Talks off", with a handshake haptic pattern on accept.
- **Perf**: `clubsForSale` per body, fine.
- **Effort**: M

### 12. PublicCompanyCard: `Features/Companies/CompanyPublic.swift:8`
- **Kind**: component on the sale/money pages.
- **Looks**: label line, 3-cell `FigureRow` (share price tinted by change, you own, public owns), note, an explanatory paragraph, a one-row `SharpTable` for dividend policy that opens `DividendPolicySheet`, two `InfoLine`s.
- **Motion**: none. Share price has no `contentTransition`, no tick colour flash.
- **Why form-like**: a listed company's share price is the most "alive" number in a business game; here it is static text.
- **Signature moment**: share price ticker with a numeric roll and a 1-pixel sparkline under it; colour flash on change.
- **Perf**: linear scan of `exchangeMarket` each body :16. Fine.
- **Effort**: S

### 13. CompanySoftwareSection: `Features/Companies/CompanySoftware.swift:10`
- **Kind**: section on `CompanyDetailView.swift` for IT companies.
- **Reach / do**: before a product: two system menu `Picker`s and "Start building". After: 6-cell `FigureCard`, "- coder"/"+ coder"/"Code yourself" text buttons in a `WrapRow` :64-71, a `Menu` for pricing model, `SegmentedPill` for internal share.
- **Motion / feedback**: none; no haptics at all; `store.settle` toasts.
- **States**: build progress only as "N% done" sub-text :57; no beta/live celebration.
- **Why form-like**: a settings card; building a product has no progress visual.
- **Signature moment**: a build bar made of commit ticks that advance each week, with the phase flipping Being built -> Test version -> On sale as a "ship it" stamp.
- **Perf**: fine.
- **Effort**: S

### 14. CompanyLabourCard: `Features/Companies/CompanyLabourCard.swift:8`
- **Kind**: component on `CompanyMoney.swift`.
- **Looks**: `LedgerSection("Rules")` with country name, label/value rows separated by `Hairline`, `InfoLine`. Pure reference text.
- **Motion**: none (appropriate).
- **Signature moment**: country flag chip in the trailing slot; no more needed.
- **Effort**: S

### 15. ItemsList: `Features/Companies/ItemPriceSheet.swift:22`
- **Kind**: component (products/services list on `CompanySales.swift`).
- **Reach / do**: company > Sales. Tap a row to open `ItemPriceSheet`; "Add a product" row; first-time `FirstItemPicker` when the company has no items.
- **Looks**: `LedgerRow` per item with `.thumb(.trade)` art, status + discount + units, price value and profit note tinted gain/loss :71-73. `LazyVStack` :42. Add row with `Glyph.hire` (a hiring glyph for "add product") :52.
- **Motion / feedback**: `Haptics.tap()` on add :50. Profit note has no change animation; nothing marks a price change after closing the sheet.
- **States**: first-item picker and empty state :36-41 (good). Closed-company state shows the empty state with blank message.
- **Why form-like**: it is a list of priced rows; acceptable, but no "shelf" identity.
- **Signature moment**: after a price change, the row's price rolls to the new figure and the profit note fades from old colour to new.
- **Perf**: `engine.itemPage` per row per body (:65): a full item page computation for every row whenever anything on the sales screen re-renders.
- **Effort**: S

### 16. ItemPriceSheet (+ PriceStepperField, PriceBar): `ItemPriceSheet.swift:103`, `ItemPriceControls.swift:7`, `:82`
- **Kind**: sheet (centre sheet with `popupFooter` Done), coach anchor `.itemPrice`, tutorial `setPrice` step.
- **Reach / do**: tap an item. Step the price with -/+ (48pt circles), tap the figure to type, drag the `PriceBar` (red below cost, tick at market, round handle), quick Cheap/Market/Premium, read the live "≈ N sold a week · profit X" line, fold out promotion (`SegmentedPill` + system `Stepper` weeks) and group listing switch, "Stop selling this".
- **Looks**: reasonably game-like control: big figure between steppers, a coloured bar. The bar is flat capsules; the handle is a gain/loss coloured circle with an ink ring :101-104. Live line is a single coloured text line. Loss reason is a red paragraph :236. When a manager sets prices, the controls are replaced by three `PopupRow`s and a "Change" button :134-145.
- **Motion / feedback**: `Haptics.tap()` on every step, quick price, Done, "More"; `Haptics.choose()` on promotion pick; success haptic on promotion. "More" fold animated :279 but content has no transition. Price figure and live line do not animate between values; the handle jumps on quick picks. No haptic detents when dragging across cost or market on the bar.
- **States**: item gone `EmptyState` :122; zero-width range fallback :186; manager-set; tutorial. Typing mode has a "Set price" button and commits on blur.
- **Why form-like**: close to a game control already; what is missing is the physical feel: detents, numeric roll, the forecast responding visibly.
- **Signature moment**: drag the handle and a small crowd of customer dots above the bar thins or thickens with forecast units, with a selection haptic tick when the handle crosses cost and market lines.
- **Perf** (the worst in the slice): every drag tick sets `draftPrice` (:174), and `content` then calls `e.itemPage(…price:)` and `e.itemForecast(…)` (:129-130) synchronously in body, at drag frequency. On ProMotion that is up to 120 engine forecasts a second on the main thread. `PriceBar` is a `GeometryReader`. `listingTrades` hard-coded in the view :116.
- **Effort**: M

### 17. SupplierPopup: `Features/Companies/ItemSupplier.swift:80`
- **Kind**: sheet with three in-place flow steps: list (`content` :243), confirm (`confirmView` :403), end (`endView` :465). Used by `SupplierProfileScreen.swift:262` and the item/line flows.
- **Reach / do**: choose who supplies an item or a supply line: search, rank Cheapest / Most reliable, expand a row to see `SupplierCompanyCard`, "Use this supplier", confirm (with charge-mode pill for own companies), or end a contract for a fee.
- **Looks**: subtitle, `AcctSearchField`, optional goods-quality `SegmentedPill`, "Your supplier now" row with "In use" chip, grouped rows (`SupplierTile` 44pt, name, price·quality·delivery caption, `FitMark`, mini `TrustBar` 36x5 :518). Each usable row carries its own full-width `PrimaryButtonStyle(.compact)` "Use this supplier" :372, so a list of six suppliers shows six primary buttons.
- **Motion / feedback**: `Haptics.tap/success/warning` throughout. Row expand :344 and step switches (`confirming`, `ending`) swap content with no transition; the sheet height jumps. Signing a contract ends in `store.outcome` toast and close.
- **States**: gone :107; no supplier yet :271; no matches :273; nobody sells :274; cooldown :258; governed :256; unavailable group dimmed 0.6 :285. Good coverage. No loading state while `market.sync` (.task :294) runs, so online listings pop in late.
- **Why form-like**: a search-and-pick list with stacked primary buttons; picking a business partner has no "deal" moment.
- **Signature moment**: confirm step as a contract card: supplier tile and your company tile slide together, the price line stamps, and a signature stroke draws across on Confirm with a firm haptic.
- **Perf**: `makeSheet` rebuilds everything each body: `itemPage`, `market.service.listings` filtered twice (:148, :178), `SupplyLandedBasis.rows` (distance/landed cost) :179, sorting. Every keystroke in search re-runs it all. `@ObservedObject SupplyMarketStore.shared` :82 re-renders the sheet on any market change.
- **Effort**: M

### 18. NewItemSheet: `Features/Companies/NewItemSheet.swift:7`
- **Kind**: sheet.
- **Reach / do**: "Add a product/service". Tap an option (confirm "It goes on sale at once."), a catalogue item, or type your own name.
- **Looks**: own `popupText(.title)` heading :29 instead of `centerSheetTitle` used by siblings; plain text rows; every option has the identical sub-line "Ready at once" :44 (filler); advisor figures as two small right columns; locked line "Hire a market advisor to see this" with lock glyph; text field + "Add" text button.
- **Motion / feedback**: success/warning haptics; `ForEach` wraps rows in `AnyView` :30.
- **States**: nothing to add :32; advisor locked. No preview of the item.
- **Why form-like**: a menu of strings.
- **Signature moment**: options as product cards with trade thumbs (`ThumbSpec(.trade)` already exists); adding drops the card onto the shelf list behind the sheet.
- **Perf**: `AnyView` per row; fine otherwise.
- **Effort**: S

### 19. MarketingSheet: `Features/Companies/MarketingSheet.swift:7`
- **Kind**: sheet; level-locked via `LevelLockCard` :14.
- **Reach / do**: toggle channels with `LedgerSwitch`, step budget up/down, read effect line (customers lift, net a week, payback).
- **Looks**: big weekly total figure, "N channels running", rows of channel name + info button + switch; active rows grow a -/+ stepper and a coloured effect caption.
- **Motion / feedback**: `Haptics.choose()` on steps :98; confirm dialog on big jumps :121-125. No haptic on the switch path; no animation when the stepper row appears; total figure does not roll.
- **States**: locked, no channels, blocked-by-chain reasons. Good.
- **Why form-like**: switches and steppers; spending money on ads has no reach visual.
- **Signature moment**: a reach meter per channel (concentric rings radiating from a megaphone) that widen with budget; the header total rolls numerically.
- **Perf**: `row()` recomputes `total` across all channels for every row (O(n²)) :65; `campaignPlan` and `Marketing.estimate` per row per body.
- **Effort**: S

### 20. WorkerGrowthSection: `Features/Companies/GrowthBrandResearch.swift:7`
- **Kind**: component in `WorkerProfileSheet.swift`.
- **Do**: readiness bar, missing line, Promote / Train buttons, successor switch.
- **Motion**: readiness fill animation :58 (reduce-motion aware): the only progress animation in the slice. Promote success is a toast.
- **Gaps**: `GeometryReader -> AnyView` :45; promotion has no ceremony; buttons offset with `.padding(.leading, -Theme.Space.s)` hack :78.
- **Signature moment**: promote: role name flips like a nameplate from current to next, readiness bar bursts to gold.
- **Effort**: S

### 21. GroupBrandLine: `GrowthBrandResearch.swift:130`
- **Kind**: component on `GroupHome.swift`: "Brand  Label  [BrandBar]  (i)".
- **Motion**: none. Fine as a line; could tick up when brand grows.
- **Effort**: S

### 22. ResearchRow + ResearchSheet: `GrowthBrandResearch.swift:148`, `:174`
- **Kind**: row (from `MarketCompanies.swift`) + centre sheet; sheet swaps in a `DocumentView` for a report :181-185.
- **Do**: buy a research report, see "On its way", read delivered findings, open the report document.
- **Looks**: locked row at 0.6 opacity with lock glyph; sheet lists options as text with `TeamAction("Buy")`, a caption, then "Delivered" capsLabel and report blocks with findings as captions and an "Open report" link.
- **Motion**: success/warning haptics. Document swap has no transition; `AnyView` in three `ForEach`es :199, :227, :242.
- **States**: locked, waiting, delivered. No empty "no reports yet" text (just absent).
- **Signature moment**: a delivered report arrives as a sealed dossier that unfolds into the `DocumentView`.
- **Perf**: `reportDocument` scans the whole inbox for each report each body :235.
- **Effort**: S

### 23. GivingView: `Features/Companies/GivingView.swift:7`
- **Kind**: screen (from `BankAccountView.swift`, tab `.phone`).
- **Do**: see personal cash and giving totals, pick a city, give one-off gifts or yearly sponsorships, endow a foundation (segmented `Picker` of four sizes), see named marks.
- **Looks**: `MoreHeader` (`Glyph.luxury`), 3-cell `FigureCard`, `CardSection("Gifts")` with a `Menu` labelled with a literal "⌄" character :67, gift rows (name, "Every year" chip, cost, detail, lift text, `QuietButtonStyle` gold "Give"), foundation section with system segmented picker :132-134, marks as name/date rows.
- **Motion / feedback**: success/warning haptics; nothing else. Gifts are confirmed with `destructive: true` :100, :141, so generosity is framed as a red danger dialog.
- **States**: no city :34; done per gift :92; short of cash :102; no marks :160. Good coverage.
- **Why form-like**: a legacy system with "named marks" shown as a ledger list.
- **Signature moment**: marks as engraved plaques on a wall that gains a new plaque (engrave-in animation, soft chime haptic) when a gift lands; the foundation as a growing tree.
- **Perf**: fine.
- **Effort**: M

### 24. PromiseMaker: `Features/Companies/PromiseMaker.swift:8`
- **Kind**: component in `HireOnePage.swift` and `ContractDiscussionView.swift`.
- **Do**: open a chip builder: kind chips, detail chips, due-in chips, "Promise …" button.
- **Motion**: `Haptics.tap/choose` throughout; `if open { maker }` :26 pops with no transition.
- **Gaps**: no visual of the promise once made inside this component.
- **Signature moment**: the confirmed promise folds into a small IOU card that slides into the offer summary.
- **Effort**: S

### 25. CarDealerSection (+ CarStockCard, CarPriceSheet, CarOrderSheet): `Features/Companies/CarDealerSection.swift:62`, `:7`, `:120`, `:170`
- **Kind**: section on `CompanySales.swift`, compact centre sheet per car, medium sheet to order, tall-bleed sheet for brand contract.
- **Do**: see showroom/orders, tap in-stock car to set asking price (slider + typed field), order cars from a list, open supplier/brand.
- **Looks**: `CarStockCard` rows: 42pt circular stock photo, title, status · body, profit note, asking price, chevron; non-stock at 0.6 opacity. "Order cars" full-width primary. Supplier group of two `LedgerRow`s. Price sheet: title as `.figure`, cost `FlatRow`s, `LedgerSlider` + `TypedPriceField` + profit row. Order sheet: rows of photo + brand model + cost/list.
- **Motion / feedback**: tap haptics; order success/warn haptic. Price sheet commit discards the result (`_ =` :166): no feedback at all. Ordering a car is one tap on a row with no confirm (:190) although it commits money on delivery.
- **States**: empty showroom text :79; car sold :131. No "showroom full" state in order sheet except text count.
- **Why form-like**: a car showroom with four generic photos in 42pt circles.
- **Signature moment**: the showroom as a top-down floor of parking bays (spaces used/total) with cars parked in them; an ordered car arrives as a truck icon that drops it into a free bay when delivered.
- **Perf**: `CarPriceSheet` fetches all `carDealerRows` to find one car each body :128.
- **Effort**: M

### 26. CarBrandScreen / CarBrandList / CarBrandTermsView / CarContractView: `Features/Companies/CarDealerBrand.swift:17`, `:41`, `:82`, `:140`
- **Kind**: tall-bleed sheet with its own `PopupStack` navigation into terms; contract view when signed.
- **Do**: compare brands (margin, years, segment, standards met), open terms, sign; when signed, see contract, results (pace, warnings), renewal offer, leave for a penalty.
- **Looks**: brand cards are hand-built HStacks on `Theme.surface` rounded rects :77 with `Glyph.group` icons for every brand (no marques), `TeamBadge`s, margin figure. Terms are `FlatRow` groups; "Range" is a comma-joined text list of model names :123; `GoldButtonStyle` sign button that reads "Standards not met" when disabled. Contract view: `FlatRow` groups and a `TinyButtonStyle` red "Leave the contract · penalty X".
- **Motion / feedback**: haptics on sign/renew/leave. "Not now" on renewal :195 has no feedback and ignores the result. Leave success uses `Haptics.success` with tone "warn" :213.
- **States**: unmet standards shown inline; no empty brand list handling.
- **Why form-like**: brand deals are a contract-signing fantasy, rendered as rows of percentages.
- **Signature moment**: brand cards as dealership signage plates; signing hangs the brand plate over a showroom facade; pace shown as a speedometer needle against the 1.00 target.
- **Perf**: `carBrandTerms` recomputed and searched per body in terms view :93.
- **Effort**: M

### 27. DealerAddonsPage / DealerAddonsView: `Features/Companies/DealerAddonsView.swift:257`, `:7`
- **Kind**: screen ("Warranty, loans, insurance") + compact "Apply" centre sheet `applyPopup` :143.
- **Do**: preview expected net per sale for cheaper/typical/dearer car (`SegmentedPill`), per add-on: requirements and conditions -> Apply (pay fees, review weeks) -> in review -> approved controls (switch on/off, warranty months/rate steppers, commission steppers) or declined; "So far" 6-cell totals.
- **Looks**: four stacked `PageGroup`s of text; `FigureStrip`s; minus.circle / plus.circle SF symbols in grey :206-209; conditions as check/ring glyph + 12pt text. Success branch has no `.ledgerBackground()` (only the else branch, :272), unlike sibling screens.
- **Motion / feedback**: `Haptics.tap/choose`. Warranty and commission steppers (:228-234) call `store.act` and discard the result: no toast, no haptic on refusal. `applyPopup` ignores `settle`'s return.
- **States**: not-supported text :272; phases covered. Review countdown is text only.
- **Why form-like**: three bureaucratic applications rendered as paragraphs.
- **Signature moment**: application as a stamped form moving through In review -> Approved / Declined with a rubber-stamp animation and haptic when the answer lands.
- **Perf**: `dealerAddonPreview` called once in `previewBlock` and again inside each of three `addonBlock`s per body (:32, :51): four previews per render.
- **Effort**: M

### 28. UsedCarYardSection (+ UsedCarRowView, UsedCarPhoto): `Features/Companies/UsedCarYardView.swift:109`, `:68`, `:20`
- **Kind**: section on `CompanySales.swift`; pushes `UsedCarPageView` and `HireWorkersView`.
- **Do**: see cars, lot spaces, buyers and their track, auto-repair toggle, last six sales.
- **Looks**: car rows (42pt circle photo, title, status + Reserved/Stuck badges, asking, profit reading, chevron; 0.5 opacity at the garage). Lot as two `FlatRow`s "Spaces used / Free spaces". Buyers as `FlatRow`s. System `Toggle` tinted gold. Last sold as `FlatRow`s.
- **Motion / feedback**: row tap haptic; hire tap haptic. Nothing animates when a car sells or arrives.
- **States**: empty yard with "Buy cars in Marketplace" :137-142; no buyers :180. Good.
- **Why form-like**: a car lot rendered as two numeric rows "Spaces used 7 of 12".
- **Signature moment**: the lot as a row of parking bays filled with car photos (stuck ones with a dust tint, reserved ones with a SOLD-pending tag); a sale drives the car out of its bay.
- **Perf**: `usedCarQuote` per row per body :154; rows wrapped in `AnyView` :144; non-lazy.
- **Effort**: M

### 29. UsedCarPageView: `Features/Companies/UsedCarPageView.swift:7`
- **Kind**: screen pushed from #28.
- **Do**: read cost breakdown, set asking price (slider + typed field + `ProfitBand`), see sell odds and wait, send to repair / sell as is, accept or reject a wholesaler offer.
- **Looks**: 64pt square photo + badges, a `Card` with a 6-cell `FigureStrip`, "Asking price" group with slider, typed field, `ProfitBand` (6pt), three `FlatRow`s, caption lines; repair and offer groups with `GoldButtonStyle` / `GreyOutlineButtonStyle` pairs. No `.ledgerBackground()` on the success branch.
- **Motion / feedback**: `Haptics.tap()` on buttons; warning on refused price. Wholesaler accept toasts "Sold to the wholesaler." immediately after `store.answer` without checking the outcome :219-220. View reads raw inbox JSON (`m.value("data")["price"]`) :197.
- **States**: car gone text :36; quoted / repair / new / ready covered.
- **Why form-like**: a flip-the-car loop (buy, fix, price, sell) that should feel like a deal desk, shown as figure strips.
- **Signature moment**: the price slider drives a "sells in a week" odds dial and the `ProfitBand` marker together; a sale or wholesaler accept stamps the photo and fires the existing `MoneyBurst`.
- **Perf**: every slider tick sets `draft` and re-runs `usedCarQuote(…price:)` in body :19; `wholesalerOffer` scans the whole inbox per body :213.
- **Effort**: M

---

## Cross-cutting

1. **One feedback vocabulary for everything.** Every action, from a 5 MW turbine order to buying a football club, ends in the same `PendingAction` dialog -> `store.show` toast -> `Haptics.success/warning`. The only exceptions are `MoneyBurst` (`CompanyProperties.swift:212`) and the readiness fill (`GrowthBrandResearch.swift:58`). A small set of event-specific "moment" components (drill result, contract signed, sold stamp, promotion, gift plaque) would cover most of this slice.
2. **No transitions anywhere.** `if open {…}` blocks (`CompanyProperties.swift:133`, `ItemPriceSheet.swift:290`, `ItemSupplier.swift:363`, `PromiseMaker.swift:26`, `CompanyClub.swift:172`) and in-sheet step swaps (`ItemSupplier.swift:99-105`, `GrowthBrandResearch.swift:181`) snap. Sheet height jumps on each swap.
3. **Figures never animate.** `FigureStrip`, `FigureCard`, `StatStrip`, `FlatRow` values, the price stepper figure and the share price have no `contentTransition(.numericText())`. Fixing this in the shared figure components lifts every screen at once.
4. **Glyph-in-circle instead of art.** `EntityCard` + `IconCircle` is used for oil fields, stakes, drill, coaches, sponsors, tier signings, clubs, brands and stadium, often with mismatched glyphs (`Glyph.hire` for drilling `CompanyEnergy.swift:168` and for "add a product" `ItemPriceSheet.swift:52`, `Glyph.gym` for a stadium, `Glyph.group` for car brands, `Glyph.richList` for sponsors). Only equipment (`ShopPhoto`, `SlotImage`) and cars (`UsedCarPhoto`, four generic images) have pictures.
5. **Settings-app chrome on game content.** `SettingsTable` / `SettingsTableRow` carry the property list, listings and the club hub; `SettingsPage` hosts club sub-pages; system `Toggle`, `Picker(.menu)`, `Picker(.segmented)`, `Stepper` appear in Salmon, Used-car yard, Software, Club market, Giving and the promotion block, beside the custom `LedgerSwitch` / `SegmentedPill` used elsewhere.
6. **Inconsistent type and button usage between siblings.** Hard-coded `.font(.system(size: 11/12/13/13.5))` in `CompanySecurity.swift:16,63`, `CompanyClub.swift:67`, `DealerAddonsView.swift:35,107,164,220`, `CarDealerBrand.swift:66`, raw `.font(.caption2)` in `CompanyProperties.swift:51,186-190` and `GivingView`, mixed with `textStyle` and `popupText`. Buttons span `TinyButtonStyle`, `QuietButtonStyle`, `GoldButtonStyle`, `GreyOutlineButtonStyle`, `Primary/Secondary/Tertiary`, inline `popupText(.effect)` buttons and a hand-rolled capsule (`EquipmentDetailScreen.swift:227`). Confirm dialogs mix `destructive: true` for gifts with `destructive: false, tone: .danger` for sales. Sheet titles mix `centerSheetTitle` and an inline `.popupText(.title)` (`NewItemSheet.swift:29`). Screens disagree on `.ledgerBackground()` (missing on `DealerAddonsPage` and `UsedCarPageView` success branches).
7. **Engine work in body, often per row or per drag tick.** Worst: `ItemPriceSheet` (forecast + item page per drag tick), `UsedCarPageView` (quote per slider tick), `SupplierPopup` (whole sheet incl. landed-cost basis per keystroke, plus `@ObservedObject` shared store), `ItemsList` (`itemPage` per row), `MarketingSheet` (O(n²) totals), `DealerAddonsView` (preview x4), `CompanyInventorySection` (double inventory scans), `ResearchSheet` / `UsedCarPageView` (inbox scans). `GeometryReader` sits in every equipment row (`EquipmentWearBar`) and the price bars; `AnyView` wraps rows in five `ForEach`es. These must be fixed before 120 fps is realistic on the item and car pages.
8. **Silent or wrong outcomes.** Results discarded with no feedback: `CarPriceSheet.commit` `CarDealerSection.swift:166`, dealer warranty/commission steppers `DealerAddonsView.swift:228-234`, renewal "Not now" `CarDealerBrand.swift:195`, salmon toggles `CompanyEnergy.swift:235-236`, inventory repair success `CompanyInventorySection.swift:55`. Wrong copy: "Vehicle returned." on a failed sale `EquipmentDetailScreen.swift:314`; "Sold to the wholesaler." before the answer resolves `UsedCarPageView.swift:220`. Dead/sloppy: `CompanyClub.Part.season` never navigated, `rule: n >= 0` `CompanyClub.swift:110`, empty `MoreHeader` blurb `CompanyClub.swift:23`, `ForEach([p])` `CompanyProperties.swift:106`, `opens: .sheet` on rows that open a confirm `CompanyProperties.swift:194`. `FlatRow` (used app-wide) and `CompanySalmon` live in `CompanyEnergy.swift`.
