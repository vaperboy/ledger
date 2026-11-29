# Market slice: polish map

Files: `Features/Market/*` (17), `Design/LiveSparkline.swift`, `Design/LedgerCharts.swift`. Paths below are relative to `native/App/Ledger`.

## Overview

The Market app is a three-tab pager (Overview, Invest, Exchange) built from the shared "outside palette" kit: a serif `MarketHero` number, small-caps `MarketLabel` section headers, `LedgerRow` / hairline lists and flat `ExchangeCard` boxes with a 0.5 pt stroke. It looks like a tidy brokerage web app or a bank statement, not a game: no art, no trading-floor setting, no tickers, no motion on price changes.

**How changing prices are presented.** Every price, percentage and sparkline is drawn as a static snapshot of the engine state. Engine prices move once per trading day (the closing auction) or once per week (funds, energy). When the day advances the view re-renders and numbers swap instantly. Nothing animates:
- Every chart in the slice uses the static `Sparkline` (`Design/Components.swift:109`, a `GeometryReader` + `Path`). The one animated chart, `LiveSparkline` (`Design/LiveSparkline.swift:80`), which can grow, slide and tail-morph a series, is used only on Home (`Features/Home/HomeView.swift:157`), never in Market.
- No `contentTransition(.numericText)`, no tick flash, no colour pulse on a gain or loss. `ExchangeChangeTag` (`MarketExchange.swift:66`) is a static capsule.
- The players' exchange polls the server every 15 s (`MarketExchangeLive.swift:81-86`). Board prices, bids and asks swap without any transition, so the one truly live feed in the game looks exactly like the static ones.
- The only `withAnimation` in the slice's views is the "Show all" expand in `PlayerCompetitorsSection` (`MarketCompetitors.swift:69`). Page swipes come from the shared `SegmentPager` (`Design/SegmentPager.swift:24-36`, `Motion.quick`), and button presses dim to 0.6 opacity through `PressableStyle` (`Design/Motion.swift:44`) or `AcctPressStyle`.
- Haptics are thorough but generic: `tap` on every row, `choose` on chips, `success` / `warning` on outcomes. There are no sound calls anywhere in the slice.

---

## Surfaces

### 1. MarketApp: the Market shell
`Features/Market/MarketApp.swift:7`, screen.
- **Reached from:** the phone home's Market app. `take()` (`:45`) deep-links to a tab or a company from `store.appRequest`.
- **Looks like:** `.appScreen` title "Market" and subtitle, a scrolling `SectionTabs` strip capped at 760 pt, and a `SegmentPager` of three pages. A locked Exchange tab shows a bare `LevelLockCard` in a ScrollScreen (`:40`).
- **Motion:** pager slide only (shared). The tab strip has no indicator animation of its own in this file.
- **States:** no engine gives `Color.clear` (`:22`), a blank screen. There is no first-visit introduction to the market.
- **Why it feels like a web app:** it is a tabbed document: text tabs over pages of lists, with no sense of place (a trading floor, a ticker tape, a screen wall).
- **Signature moment:** a thin ticker tape under the tabs that scrolls the World Index, your biggest mover and an energy price, each flashing green or red when the day's close lands.
- **Performance:** `MarketDestination` uses `.id(route)` (`:101`), which forces a full rebuild on every route change. That is acceptable.
- **Effort:** M.

### 2. MarketOverviewPage: Overview tab
`MarketOverview.swift:8`, tab.
- **What the player does:** reads their combined market share, their companies' rank, other players in their markets, movers, opportunities and threats, and hires the data analyst.
- **Looks like:** a `MarketHero` with the share as a serif number. The hero has no series, so this one has no chart (`:42`). Below it come `PlayerCompetitorsSection`, then "Your companies" as `LedgerRow`s with trade thumbnails and a ↑/↓ text arrow glued to the share text (`:64`). Movers use raw SF Symbol arrows (`:89`), unlike the `LedgerGlyph` used elsewhere. Opportunities and Threats are `MarketSignalTile` cards. The page ends with a lone "Analyst" `LedgerRow`.
- **Motion:** none. Taps give `Haptics.tap` through the tiles.
- **States:** with no companies, the hero says "No market yet" and a second EmptyState also says "No market yet" (`:38`, `:47`), so the text is duplicated. When no data analyst is hired the hero says "Share unknown", with no picture of the fog of knowledge. Movers, Opportunities and Threats vanish silently when empty.
- **Why it feels like a web app:** a newsfeed of text rows with "#2 of 7" strings. Rank, a fundamentally competitive idea, is never shown as a podium or a ladder.
- **Signature moment:** the hero becomes a pie or ring of the market, with your slice in gold. When the week's share moves, the slice grows or shrinks with a spring, and rivals' slices give way.
- **Performance:** all lists are memoised (`store.memo("mk.*")`, `:15-22`), so this page is fine.
- **Effort:** M.

### 3. PlayerCompetitorsSection: competing players
`MarketCompetitors.swift:22`, component (a section).
- **What the player does:** sees online players' companies in each of their markets and taps through to a `PlayerProfileView`.
- **Looks like:** a caption per market, then `LedgerRow`s with an avatar "look" or initials, "Cheaper/Dearer/Market price" and a size word. "Show all N" appears as a tertiary button.
- **Motion:** expand and collapse use `Motion.quickAnimation` (`:69`). There is no row insert transition, so rows pop in.
- **States:** loading uses `OnlineWaiting`. There are three empty texts (signed out, cached, none). A note says "Last seen online" when it falls back to the cache. These are decent, but every state is text only.
- **Why it feels like a web app:** these are rival people, yet they are drawn as a contacts list.
- **Signature moment:** rival avatars line up on a "street" of shopfronts sized by staff, with a price tag swinging above each one (cheaper or dearer).
- **Performance:** `load()` awaits each market one after another (`:110`), with no concurrency. It re-runs whenever `markets` changes.
- **Effort:** M.

### 4. MarketSignalTile: opportunity or threat card
`MarketApp.swift:233`, component.
- **Looks like:** a raised rounded card with a glyph tinted loss, gold or soft, a title, a detail line and a chevron. It is disabled when it has no target.
- **Motion:** `PressableStyle` dims it to 0.6.
- **Gaps:** `tone` is a stringly-typed "bad"/"gold"/"n". A rival target ignores the rival ID and opens the company page (`MarketOverview.swift:121`).
- **Signature moment:** a threat tile carries a slow red edge pulse, and an opportunity ("rival for sale") gets a gold "FOR SALE" stamp that thunks in on first view.
- **Effort:** S.

### 5. MarketHero: shared money hero
`MarketApp.swift:122`, component. It is also used by Rankings and World (`Features/Phone/RankingsApp.swift:83`, `Features/World/WorldCountries.swift:35`).
- **Looks like:** a label, a 40 pt serif number, a context line and an optional 48 pt filled `Sparkline`.
- **Motion:** none. The value swaps instantly, and the series is the static `Sparkline`, not `LiveSparkline`.
- **Signature moment:** the number rolls digit by digit (`.contentTransition(.numericText(value:))`) when the day closes, and the sparkline extends by one point through `LiveSparkline`'s `.grow` step. This is the single highest-leverage change in the slice, because every Market detail page leans on this component.
- **Effort:** S.

### 6. MarketInvestPage: Invest tab
`MarketInvest.swift:7`, tab.
- **What the player does:** sees their portfolio positions, fund offers and partner shares, opens the fund manager, and taps a sticky "Buy" button.
- **Looks like:** an optional owner `SegmentedPill`, which never shows because `owners` is always one (`MarketData.ownerName` handles only `.player`, `MarketData.swift:245`). Positions follow as `PositionRow` (a `MarketBarRow` with a 2 pt allocation `ProgressLine`), then the `InvestOffersSection` and `PartnerSharesSection`, then a fund manager row. The bottom inset holds the `PrimaryAction` "Buy" on a 96% ground scrim.
- **Motion:** none beyond the haptic on row taps.
- **States:** with no positions there is a bare `EmptyState(glyph:title:"No positions")` (`:46`): no message and no call to action besides the bar. The portfolio has a history (`Portfolio.history`), but no hero is drawn, so this tab is the only money page without a total value or chart.
- **Why it feels like a web app:** it is a brokerage account list. There is no total-worth headline, no allocation picture, and no treatment that makes the holdings feel owned.
- **Signature moment:** a portfolio "vault" hero, with the total value and a stacked allocation bar in which each slice is an asset class with its glyph. On a day where the value moved, the slices re-proportion with a spring, and the row that moved most ticks.
- **Performance:** a memoised portfolio and a `LazyVStack` (`:50`). Fine.
- **Effort:** M.

### 7. PositionPage: a single holding
`MarketInvest.swift:80`, screen.
- **Reached by:** tapping a `PositionRow`.
- **Looks like:** a `MarketHero` with value, profit and loss, and a history sparkline. A `FigureRow` grid follows (units, price, paid, held by), then one-line notes. "Very volatile" for crypto is plain warn text, and the sell note is truncated by `.lineLimit(1)` (`:139`). Bottom actions: Sell, Manage, or Buy more.
- **Motion:** none. Selling a private-equity stake opens the `centerSheet` popup (shared animation).
- **States:** when the position is gone it shows "Nothing held here any more". A startup says "Sold under Startups", which is a dead end with no link.
- **Signature moment:** the hero chart draws in left to right on push, ending on a pulsing dot at today's value. The bought-at price shows as a dashed line, so profit appears as the gap between the line and the dot.
- **Performance:** `MarketData.position(e, id:)` maps the whole portfolio on every body pass (`MarketData.swift:266`). It is not memoised.
- **Effort:** S–M.

### 8. MarketTradeFlow: Buy or Sell multi-step flow
`MarketTrade.swift:7`, flow steps: what (`:98`), who (`:143`, effectively dead), amount (`:166` buy / `:209` sell), review (`:228`), done (`:299`).
- **Reached from:** the Invest "Buy" bar, Position "Sell" or "Buy more", or a fund-dip opportunity tile.
- **Looks like:** a custom `AppHeader` with Back, the system nav bar hidden and the swipe-back stepper. The "what" step is a hairline list of assets with a 52×22 sparkline and weekly change. The amount step is a large serif `TextField` with the currency code and 10%/25%/50%/Max secondary buttons. Sell uses a fraction `SegmentedPill`. Review is a receipt of label–value lines plus a `PrimaryAction`, or a `HoldToConfirmButton` for a large sell-all (`:266`). Done is an `EmptyState` with a check glyph and the result text, plus a "Done" button (`:301`).
- **Motion:** step changes are plain state swaps with no transition (`step = ...` at `:114`, `:185`, `:292`), so each step hard-cuts. Haptics: `choose` on asset pick and chips, `success` / `warning` on the outcome (`:289`, `:294`). The hold-to-confirm button has its own fill, which is shared and not in this slice.
- **States:** a refusal shows as a `blockedReason` on the action plus a warn caption. There is no loading state, which is fine because it is synchronous.
- **Why it feels like a web app:** it is a checkout form. The climactic "you bought it" is an empty-state component.
- **Signature moment:** on confirm, the cash figure counts down while units count up, a coin or stack glyph flies from "Cash after" into the asset row, and the done card stamps "FILLED" with a heavy haptic.
- **Performance:** `MarketData.asset(e, id:)` rebuilds the full asset list (`MarketData.swift:281`) and is called again in every step body. `MarketData.owners(e)` is called through `ownerCount` on every back or skip. Each keystroke reruns `marketQuote`. This is acceptable but not memoised.
- **Effort:** M.

### 9. MarketExchangePage: Exchange tab
`MarketExchange.swift:91`, tab. It is also pushed as `ExchangeDestination` (`MarketApp.swift:105`).
- **What the player does:** browses the shares, prices, players' exchange, orders and positions.
- **Looks like:** a `MarketHero` with "Held on the exchange" and the next close, then a World Index `ExchangeCard` (price, change tag, 56 pt filled sparkline, explanatory caption). A five-way `SegmentedPill` (Market, Prices, Players, Orders N, Positions) switches the body in place inside the same ScrollScreen.
- **Motion:** none. The segmented part switch hard-cuts (`:108`). The order-cancel gives `Haptics.success` (`:169`).
- **States:** good textual empties for shares, orders and positions (`:149`, `:161`, `:183`). The hero hides the result line when it is zero.
- **Why it feels like a web app:** a pill bar of five text tabs nested under a three-tab strip makes two levels of tab chrome. The exchange's one dramatic event, the daily closing auction, has no presence. It is announced only as the caption "Next close: today, Monday".
- **Signature moment:** a closing-bell moment. When the day advances with open orders, the board dims, a bell glyph swings, the prices roll to their closes one row at a time, and filled orders flip to "FILLED" cards.
- **Performance:**
  - **Serious:** `ExchangeUI.history(e, id)` builds `ExchangeBook(e.state)` (`MarketExchange.swift:33`), which parses the whole `xch` JSON blob of every instrument, order and position (`Engine/Sources/Businesses/ExchangeState.swift:55`). It is called once per share row (`:153`) plus the hero (`:123`). That is O(n²) JSON decoding inside `body` on every render.
  - `positions()` builds another `ExchangeBook` (`:178`).
  - `allocation` uses a GeometryReader (`:220`).
  - `ForEach` over the rows sits in a non-lazy VStack (`:151`).
- **Effort:** L, counting the close ceremony.

### 10. ExchangeShareCard: a share on the board
`MarketExchange.swift:235`, component.
- **Looks like:** a kind label in caps (INDEX / RAW MATERIAL / YOURS / PLAYER), name, a 64×28 line sparkline of the last 30 points, a price in the `.figure` style, a change capsule, and an `ExchangeBandBar` (a 4 pt capsule track with the day range and a 9 pt dot at the close). Under that: band text, "You hold N", halted or blocked notes with a lock glyph, or a free-text note, and an open-orders count.
- **Motion:** press dim only. The price, dot and tag do not animate on change.
- **Gaps:** seven stacked text lines per card make the list long and dense. The note text repeats per row.
- **Signature moment:** the band-bar dot slides to the new close with a spring when the day ticks, leaving a fading trail from yesterday's spot. The price flashes the gain or loss colour for 300 ms.
- **Performance:** a static `Sparkline`, a GeometryReader inside the row (`Components.swift:115`), and `ExchangeBandBar`, another GeometryReader (`MarketExchange.swift:50`). That makes two GeometryReaders per row in a non-lazy list.
- **Effort:** S.

### 11. ExchangeOrderCard and ExchangePositionCard
`MarketExchange.swift:297`, `:335`, components.
- **Order card:** a BUY/SELL capsule, the name, "N at price", a meaning sentence, and a "Cancel order" outline button. **Position card:** name, value, shares and paid, a result coloured by sign, and a 3 pt allocation line. "Your listed companies" rows use `.onTapGesture` on a card rather than a Button (`:211`), so they get no press feedback.
- **Motion:** none. Cancelling an order removes the card instantly.
- **Signature moment:** an order card reads like a paper order slip (perforated edge, limit price stamped). Cancel tears it off and it slides away. A fill turns it into a receipt.
- **Effort:** S.

### 12. ExchangePriceBoard: raw materials and energy
`ExchangePrices.swift:14`, tab part ("Prices").
- **Looks like:** a `MarketLabel` with "against 12 weeks ago", an Electricity row (SF Symbol arrow, demand and supply words, "N% of normal"), then hairline rows per commodity showing an index percentage and a change percentage. The change percentage is always `inkFaint`, never coloured (`:52`, `:73`). Only the arrow carries direction. A summary caption closes the section.
- **Motion:** none.
- **States:** no empty state. If `worldPrices` returns nothing, only the electricity row shows.
- **Why it feels like a web app:** a table of percentages. There are no units, no history and no chart, although these are the prices the player's businesses actually pay.
- **Signature moment:** a commodity "departure board" with split-flap digits that flip when the weekly price updates, and a tiny fuel-gauge needle for "% of normal".
- **Performance:** `EnergyMarket.snapshot` and `worldPrices` are computed in body, not memoised (`:20-21`).
- **Gaps:** the "Raw materials and energy" link on the company page opens the Exchange on the Market part, not on Prices (`MarketCompanies.swift:69` → `ExchangeDestination` defaults `part = .market`). The link lands on the wrong part.
- **Effort:** S–M.

### 13. ExchangeLivePage: players' exchange ("Players")
`MarketExchangeLive.swift:60`, tab part.
- **What the player does:** sees other players' listed companies, their own listings, open orders and holdings, and lists one of their own companies.
- **Looks like:** stacked `ExchangeCard`s. Each listing card has six text lines: owner, name, price with change tag, market cap and volume, day range, bid and ask, and open or closed status. There is no sparkline at all, even though this is the only real-time market. "List on the exchange" is an outline button per unlisted company.
- **Motion:** none. A 15 s poll (`:81-86`) replaces the data with no transition. `Haptics.success` fires on cancel (`:242`).
- **States:** offline uses EmptyState (`:71`), loading a bare `ProgressView` (`:74`), failure EmptyState (`:76`), and there is an empty-board message. A failed refresh after a first good load is silent: `failed` is set but nothing on screen says the data is stale.
- **Why it feels like a web app:** live prices from real players are shown as static text blocks. Nothing on screen signals that this data is live.
- **Signature moment:** a "LIVE" dot that breathes, with each price cell flashing up or down on a poll that changed it, plus a ticking clock to the market's open or close.
- **Performance:**
  - `ExchangeLive.clock` allocates a `DateFormatter` on every call (`:48`), several per card per render.
  - `ownValues` runs `Valuation.companyValue` for every company on every 15 s poll (`:96`).
  - `refresh` also writes to the server (`reportValue`) from the view's poll loop (`:29-34`). That is a side effect hidden in the view model.
  - `ForEach` runs inside a non-lazy VStack.
- **Effort:** M.

### 14. ExchangeTicketSheet: live order ticket
`MarketExchangeLive.swift:252`, sheet (system `.sheet`, `:87`).
- **Looks like:** a raw `ScrollView` with the title, status, a "Last price" sentence, a two-column text depth list (Buyers and Sellers, 5 levels each), Buy/Sell and Market/Limit pills, `TextField`s in the stock `.roundedBorder` style (`:326`), a note and a primary button. There is no detents setting, no close button, no grabber or title bar, and no `.ledgerBackground`. The `form` body indentation is broken (`:287`).
- **Motion:** none. The book loads with no placeholder.
- **States:** the book has no loading state (it is just absent until loaded). Busy changes the button title to "Sending".
- **Why it feels like a web app:** it is literally an HTML form with default text fields. It is the least finished surface in the slice and is inconsistent with the custom `centerSheet` popups used by the fund sheets.
- **Signature moment:** the depth list becomes a mirrored bid/ask ladder of horizontal bars. Your limit price shows as a draggable marker on it, and sending slides the order into the book.
- **Effort:** M.

### 15. ExchangeListSheet: list a company
`MarketExchangeLive.swift:391`, sheet.
- **Looks like:** a title, one paragraph of rules, and one button. That is a bare VStack with no detents, background or close control.
- **Motion:** none. Success is a haptic plus a toast.
- **Signature moment:** an IPO bell. The company's nameplate rises onto the board with share certificates fanning out.
- **Effort:** S–M.

### 16. MarketStockPage: one public-exchange share
`MarketStock.swift:7`, screen.
- **Reached by:** tapping an `ExchangeShareCard` or position card.
- **Looks like:** a `MarketHero` with the last close, the day's change and the history sparkline. A figures card follows (band bar, 4–5 `ValueRow`s, a rules caption). Then an "Order ticket": side pill, Shares field with 10/100/1000 or sell-fraction chips, Limit field with Band low / Last close / Band high chips. Then an "If you do this, this will happen" card of check-mark sentences or a refusal, the open orders, and a sticky "Place buy/sell order" `PrimaryAction`.
- **Motion:** none. The focus underline changes colour and thickness instantly (`:99`). Haptics: `choose` on chips, `success` or `warning` on place.
- **States:** missing share shows "This share is gone." A refusal appears inline and as the bar's blocked reason. The consequence card is good copy but reads as legal text.
- **Why it feels like a web app:** a form plus a terms-and-conditions paragraph. The price band, the game's key rule, is a 4 pt bar.
- **Signature moment:** the band bar becomes the hero: a large horizontal gauge with the day's allowed range. Dragging the limit chip along it sets the price, and the bar shows in colour whether the limit can fill at the next close.
- **Performance:**
  - **Serious:** `trial(e, cur)` copies the whole `GameEngine` and runs `placeExchangeOrder` (`:149-153`). It is called twice per render, from `consequence` (`:156`) and `placeBar` (`:214`), so every keystroke copies the engine twice.
  - `e.exchangeMarket` (the full market build) runs unmemoised in body (`:23`).
  - `ExchangeUI.history` and `canSell` each parse `ExchangeBook` again (`:43`, `:126`), and `happenings` parses it once more (`:203`).
- **Effort:** M.

### 17. CompanyInMarketPage: your company in its market
`MarketCompanies.swift:7`, screen.
- **Looks like:** a `MarketHero` with "Your share", points moved and rank, plus the share history when it was measured. A "Market prices" headline sits beside a 96×30 sparkline, then the Exchange link row, then `ResearchRow`. An ellipsis menu offers the analyst report.
- **Motion:** none. Ordering a report gives `Haptics.success` and a toast (`:78`).
- **States:** a closed company shows an EmptyState. When the share is unmeasured, the hero shows "Not measured" with no chart: a fog-of-war moment shown as plain text.
- **Gaps:** the page is thin, with no rival list here. `MarketData.compareRows` and `whatWins` look built for this page but are unused.
- **Signature moment:** a share "tug of war". Your bar against the top rival's, with the rope edge moving by this month's points change.
- **Effort:** M.

### 18. DataAnalystCard: data analyst
`DataAnalystCard.swift:6`, screen content (pushed via `MarketRoute.dataAnalyst`, `MarketApp.swift:96`).
- **Looks like:** a `CardSection` reading "Hired" or "Not hired: shares are your guess", with quiet buttons (gold report, loss "Let them go") and, after "Find a data analyst", a `CandidateHireList`. It uses `Theme.gold` / `Theme.loss` directly rather than the palette `P` and a literal `spacing: 8` (`:14`), unlike its siblings.
- **Motion:** none. Candidates pop in.
- **States:** when hired it shows only the word "Hired", with no name, face or cost. Finding candidates goes through `store.act` (`:32`), which treats a read as a mutation.
- **Why it feels like a web app:** a settings card for what is actually a person.
- **Signature moment:** the analyst's portrait card, with a "lens" that sweeps over the Overview hero when hired and turns "Share unknown" into a number.
- **Effort:** S–M.

### 19. InvestOffersSection and the FundCommitSheet popup
`InvestFunds.swift:11`, component. `InvestFundSheets.swift:9`, popup (centerSheet, `.investment` tone).
- **Section:** a "Stake on offer" block and "Funds open this year" `LedgerRow`s with a "Commit" pill. When empty it shows a single grey caption (`:27`).
- **Commit popup:** the fund name, description, a manager's record row, a `SegmentedPill` of 1×–25× commitment amounts, six `PopupRow`s, a rules caption, a risk text, and "Commit X". A `PendingAction` confirm follows, with the investment tone and the `chart.pie` icon.
- **Motion:** shared popup present and dismiss. `Haptics.success` / `warning` (`:64`, `:66`).
- **Signature moment:** signing the commitment as a pen stroke across a term sheet, with the fund's 10-year capital-call timeline drawn beneath.
- **Effort:** S.

### 20. FundSellSheet and VenturesAskControl / VenturesSaleReply
`InvestFundSheets.swift:73`, popup. `InvestSaleAsk.swift:6`, `:30`, components.
- **Looks like:** the fund name, value and quote rows, a `LedgerSlider` for the asking multiple (0.05 steps), a range row, explanatory captions, the buyer's reply (counter offer with a "Take" button, or a decline), and "Ask X". A destructive confirm follows.
- **Motion:** none on the reply. The counter offer just appears.
- **Why it feels like a web app:** a negotiation shown as a slider and a paragraph.
- **Signature moment:** the buyer's reply arrives as a chat-bubble counter-offer that slides in, with a "thinking" ellipsis beforehand and a firm haptic when they counter.
- **Effort:** S–M.

### 21. BigMeetingOfferBlock: stake offered at a meeting
`InvestGroupStakes.swift:10`, component (inline expandable).
- **Looks like:** a `LedgerRow` with an "Offer" pill that toggles open (`:27`). Expanded it shows a `FigureCard` (price, you pay, bank lends), captions in `Theme.inkFaint` / `Theme.warn` rather than the palette (`:35`, `:37`), and a `WrapRow` with Buy, "Ask for 10% off" and "Walk away".
- **Motion:** the expand is an un-animated `open.toggle()`, so the block pops open. The counter offer gives no haptic (`:65-71`).
- **Signature moment:** a handshake deal card with the seller's face. "Ask for 10% off" pauses, then shows a stamped "AGREED" or a walked-out door.
- **Effort:** S.

### 22. LiveSparkline (Design)
`Design/LiveSparkline.swift:80`, component.
- **What it is:** an animatable `Shape` that morphs between series. It detects grow (a point appended), slide (a window shifted) and tail (the last point changed), animating 0.7 s ease-in-out and interpolating the y-range. It respects Reduce Motion, but not Low Power Mode (`Motion.still` is not used, `:109`).
- **Use:** Home only. It is exactly the component every Market chart needs, and Market uses none of it.
- **Gaps:** no end-point dot and no draw-in on first appear (the first render is static). `range` is a closure stored in the Shape, so its `animatableData` exists but equality cannot be checked.
- **Effort:** S to adopt across the slice.

### 23. ChartKey (Design)
`Design/LedgerCharts.swift:3`, component.
- **What it is:** a legend row of 10×2 capsules plus captions. It is used only by `SystemKit.swift:355`, not by any Market surface. It is static, with `ForEach` by offset over tuples.
- **Effort:** S.

### Not player-visible
- `MarketBoardSource.swift`: a leaderboard service protocol plus `BoardRivals.fill`, which generates fake names and net worths for Rankings (`RankingsApp.swift:172`). It sits in the wrong folder and has nothing to do with Market. The fake rival net worths are deterministic curves.
- `MarketData.swift`: view-model mapping. Dead code: `whatWins`, `marketKey`, `groups`, `rivals`, `isWatched`, `toggleWatch`, `compareRows`, `investedHistory`, and the types `RivalItem`, `GroupItem`, `CompareRow` have no callers outside the file. `ownerName` handles only `.player`, so the "who pays" step and the owner pills are effectively dead UI.

---

## Cross-cutting

1. **Nothing moves when money moves.** The slice has no numeric transitions and no change flashes. Every chart uses the static `Sparkline` (a GeometryReader). Adopting `LiveSparkline`, adding `.contentTransition(.numericText)` to `MarketHero`, `ExchangeChangeTag` and the price texts, and adding a shared "tick flash" modifier would lift every screen at once.
2. **There is no ceremony for the game's core market events.** The day's closing auction, an order fill, a fund commitment, a listing and a buyer's counter offer all end in a toast plus `Haptics.success`. The trade flow's "done" step is an `EmptyState`.
3. **Two-level tab chrome.** `SectionTabs` (3 tabs) over `SegmentedPill` (5 parts) on Exchange. The Players part nests a live, polled page inside a static ScrollScreen. The deep link to Prices lands on the Market part.
4. **Inconsistent sheets.** The fund and stake flows use the custom `centerSheet` popup with a tone and `PendingAction` confirms. The live exchange uses bare system `.sheet`s with `.roundedBorder` text fields. The stock ticket is a full pushed page. The trade flow hides the nav bar and uses its own `AppHeader`. That is four different ticket idioms for one action, "place an order".
5. **Palette drift.** `DataAnalystCard` and `BigMeetingOfferBlock` use `Theme.*` constants. Everything else uses the `outsidePalette` `P`. Signal tones are untyped strings.
6. **Render-time cost on the Exchange.** `ExchangeBook(e.state)` JSON parsing repeats per row and per helper. Each render makes two `GameEngine` copies on `MarketStockPage`. `DateFormatter` is allocated per call. Lists are non-lazy and each row carries two GeometryReaders. These matter for a 120 fps target once rows animate.
7. **Text-heavy cards with no art.** Every surface is labels, hairlines and capsules. Only company rows carry a trade thumbnail. Commodities, funds, rivals and the analyst have no imagery or identity beyond an SF or ledger glyph.
8. **Dead or vestigial code.** The multi-owner "who" step and owner pills, the unused MarketData builders, and `MarketBoardSource` in the wrong feature folder.
