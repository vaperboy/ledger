# Phone: outside apps (AirStay, Atlas, Luxury, Marketplace, TechPro)

Paths are relative to `native/App/Ledger`. Everything was read in full.

## Overview

Five fictional third-party apps live inside the game phone. Four of them (AirStay for premises, Atlas for insurance, TechPro for equipment, Marketplace for used goods) are built from one kit, `Features/Phone/ShopKit.swift`. They all have the same 48pt band (back chevron, glyph, title), the same 40pt serif `ShopHero` figure, the same caps-label `ShopSection` and hairline `ShopFacts` tables, the same `ShopBottomAction` bar with a full-width primary button, and the same `ShopSuccess` receipt page. Each brand gets a different light palette (`Design/OutsidePalettes.swift:85-111`). The palettes are AirStay coral `D2384A` on warm off-white, Atlas navy `1F4B8F` on cool grey, TechPro green `1E6B45` on mint-grey, and Marketplace teal `0E7C7B` with an orange `C47A2C` accent on cream. Apart from that accent colour and one band glyph, the four apps look the same: same type, spacing, card shapes and button styles. They feel like four Shopify themes of one checkout. A full-colour splash palette exists for each one (`OutsidePalettes.swift:112-136`), but the launch splash that uses it lives outside this slice (`PhoneAppScreen.swift:52`). After the splash, no brand colour appears anywhere except small tints.

Luxury ("Private sales") is the one app with its own grammar. It has a dark gold palette (`OutsidePalettes.swift:55`), a tracked serif wordmark, an editorial feed with a big flagship photo, an uppercase tracked category rail and a custom bottom tab bar. Its purchase and inspect sheets, though, fall back to generic `PrimaryAction`, `SegmentedPill` and `FlatRow` controls.

How a purchase feels today, in every app: tap a card (opacity drops to 0.6 through `PressableStyle`, `Design/Motion.swift:44`), then a hard cut to the next `step` (no transition anywhere), then a form page, then the bottom button, then the shared `confirmAction` popup, then `Haptics.success()`, then a hard cut to a static `ShopSuccess` page (green check circle, serif title, fact table, two buttons). Sometimes there is only a toast instead. There are no sound calls anywhere in the slice. Outside of the shared kit there is one bespoke animation in all 5,640 lines: the Marketplace haggle sheet's price count, shake and green flash (`MarketplaceListing.swift:7-39`, `:172-176`, `:243-251`).

---

## AirStay (premises rental), `Features/Phone/AirStayApp.swift`

Brand today: coral accent on warm off-white, house glyph in the band. Listing cards use real photos (`airstay-office-1..3`, `airstay-shop-*`, `airstay-store-*` via `StayPhotos`, `:7-16`) or item-sheet art (`:235`). It is visibly an Airbnb pastiche: big rounded photo, title, grey one-line meta, price "a month". Booking flow: card, then the info page, then "Rent" in the bottom bar, then the company picker page, then "Continue", then the popup, then the success page. That is three hard-cut pages and a popup to rent an office.

### AirStayApp (shell), `AirStayApp.swift:18`, screen
- Reached from the phone home, or by deep link via `store.takeAirStayRequest()` (`:91`). Deep links pick the company focus and the tab.
- `ShopBand` sits in the top safe-area inset (`:47`). `step` is a five-case enum switched in `page` (`:57-79`). `back()` walks the steps (`:81-89`).
- Motion: no transitions between steps. The `swipeBackEnabled(canStep:)` hook (`:46`) steps back with no interactive animation. The band back button fires `Haptics.tap()` (`ShopKit.swift:36`).
- States: when `store.engine == nil` it renders `Color.clear` (`:77`), a blank page.
- Reads as a web page because every step change is a route swap with no shared element and no motion.
- Signature moment: none at shell level. See the steps below.
- Effort: M (adding transitions between steps).

### Explore tab, `exploreView`, `AirStayApp.swift:127`, tab
- What the player does: searches, picks a category (Offices, Shops, Retail), scrolls listing cards, taps one.
- Layout: `ShopTabs` (Explore/Rented) above a `SegmentPager`, then a capsule search field, then a glyph-over-label category strip with a 2pt underline (`:171-190`), then an optional "Places for X / Show all" wash note (`:192`), then "N places" with a cities line (`:142`), then a `LazyVStack` of `ShopProductCard`s with 220pt photos (`:204-252`).
- Motion: `Haptics.choose()` on a chip (`:175`) and `Haptics.tap()` on a card (`:242`). The underline jumps with no animation. No card entrance.
- States: the empty copy is decent (`:214-217`), with a "Clear search" action. There is no loading state (synchronous). There is no first-time state.
- Bug-ish: the Shops chip uses `Glyph.techPro`, another app's logo (`:166`).
- Performance: `resultsLine` calls `e.premisesTerms` per offer (`:144`), and `listingCard` calls it again per card (`:240`). `placesText` reaches back into `store.engine` per card (`:227`). `visibleOffers` with a focus runs `placeCandidates` per offer (`:115`). All of this runs inside `body`. Photos load synchronously through `ArtLibrary.image`/`ArtAsset.uiImage`. First decode goes `UIImage(contentsOfFile:)` then `preparingForDisplay()` on the main thread (`Design/ArtLibrary.swift:44-46`), so the first scroll can hitch.
- Reads as a web page: it is a search-results page. Nothing says the city is a place in your game world (no map, no district, no foot-traffic visual, even though `location` is a number).
- Signature moment: a foot-traffic pulse on each photo, with tiny pedestrian dots flowing past at a speed tied to `listing.location`. Busy streets visibly bustle, quiet ones barely move.
- Effort: M.

### Listing detail, `infoView`, `AirStayApp.swift:254`, flow step
- Layout: a 260pt photo, then the title and subtitle, then a `FigureRow` of floor area, desks and passing trade between hairlines (`:280-290`), then "To move in" facts with a "Due now" total, then "About this place" prose, then optional "Space in your own building" and "Or buy it" text notes (`:311-324`), then the `ShopActionBar` with the monthly price and a "Rent" button (`:268-277`).
- Motion: none. "Buy instead" is a tertiary text button inside a note, so buying a building gets less visual weight than renting.
- States: if `offer` is nil it shows `Color.clear` (`:68`).
- Reads as a web page: a property listing page. Deposit and fit-out are plain rows, and the buy option is a paragraph.
- Signature moment: a floor-plan overlay that draws in the m² outline with desks dropping in one by one to the `officeCapacity` count.
- Effort: M.

### Company picker, `companyView`, `AirStayApp.swift:341`, flow step
- Layout: a `ShopHero` ("Rent X", the due amount, a note in red when it cannot be paid), then `ShopChoiceRow`s per candidate company with cash, rent and shortfall text (`:368-379`), then `ShopReceiptPicker` (a second, nearly identical list of radio rows, `ShopKit.swift:587`), then a "Continue" button.
- Motion: `Haptics.choose()` per row (`ShopKit.swift:475`). The selection wash appears instantly.
- States: the disabled Continue gives no reason (`:361`), unlike `PrimaryAction blockedReason` elsewhere. The hero note is the only explanation.
- Reads as a web page: two stacked radio lists, "which company pays" and "receipt goes to", is a checkout form.
- Signature moment: the company cards stack like a wallet, and picking one slides its cash figure down while the due amount is subtracted live.
- Effort: S/M.

### Confirmed, `confirmedView`, `AirStayApp.swift:416`, flow step
- `ShopSuccess` with a 150pt photo, facts and "View in Rented" / "Back to Explore".
- Bug: the title is always "Rent confirmed", even after a purchase (`:431`). The Cost line does say "Bought, no rent".
- Motion: none on the success page itself. The success haptic fired at the popup (`:403`).
- Signature moment: a key handover. A brass key drops onto the photo and the company name is lettered onto the shop window.
- Effort: S (fix) / M (moment).

### Rented tab, `rentedView`, `AirStayApp.swift:437`, tab
- Layout: a hero ("Rent a month" total), then a non-lazy `VStack` of rows: a 56pt thumb (or a house glyph on `cardDeep` for home-based), name, meta line, rent, and an ellipsis `Menu` with Find a place, Move to another company, or Work from home (`:487-503`).
- Motion: none. `newGroupMarker` badge (`:479`).
- States: the empty state is a hero reading "No places yet" plus a tertiary button (`:443-445`), which is bare.
- Reads as a web page: an account "My bookings" list with a kebab menu.
- Signature moment: a row of little building facades, one per company, with lights on in occupied ones and a "for rent" sign on any you are leaving.
- Effort: M.

### Move the lease, `reassignView`, `AirStayApp.swift:536`, flow step
- `ShopPageTitle`, `ShopChoiceRow` targets, and an inline `PrimaryAction` (not a bottom bar, unlike the sibling steps).
- Success: a toast plus a jump back to Rented (`:566-569`). No success page, unlike rent and buy.
- Signature moment: a moving box slides from one company's chip to the other's.
- Effort: S.

### Work-from-home flow, `askHome`, `AirStayApp.swift:505`, popup
- Only a `PendingAction` popup, then a toast. No visual of giving the place up.
- Effort: S.

---

## Atlas (insurance), `Features/Phone/AtlasApp.swift`

Brand today: navy on cool grey, a shield glyph. Policy icons come from `ArtLibrary` insurance items, falling back to a shield glyph in a tinted circle (`:155-169`). It reads like a generic insurer's account page. Buying: tap a "Not covered" row or "Get a quote", then the checkout page, then "Confirm purchase", then the popup, then the "Insurance active" success page.

### Atlas home, `homeView`, `AtlasApp.swift:86`, screen
- Layout: a `ShopCompanyMenu` ("Insured company", with a native `Menu`), then a `ShopHero` ("Fully covered" / "2 of 5 covered"), then a `ProgressLine` (animated fill, `Design/SystemKit.swift:236`), then a "Get a quote" `PrimaryAction`, then the "In force" and "Not covered" sections of 44pt icon rows (`:128-206`). In-force rows carry an inline red "Cancel" tertiary button.
- Motion: only the ProgressLine fill animation, plus `Haptics.tap()` on uncovered rows (`:199`). Cancelling or buying a policy just re-renders.
- States: with no company it shows `EmptyState` "Nothing to insure" (`:47`). With no overview yet, an `EmptyState` inside the page (`:101`). Both are bare text plus a glyph.
- Oddities: "Get a quote" always opens the first uncovered policy (`:110`, `:121`), not a choice. `policyIcon` calls `ArtLibrary.image` straight in `body` per row (`:158`).
- Reads as a web page: a policy list with a progress bar, like a settings page.
- Signature moment: a coverage shield made of segments, one per policy. Buying a policy locks its segment in with a metallic stamp, and the hero shield closes when you are fully covered.
- Effort: M.

### Atlas checkout, `checkoutView`, `AtlasApp.swift:227`, flow step
- Layout: a 56pt icon, then a `ShopHero` (policy name, yearly price), then "What is covered" check-lines (`:263-276`), then "Policy" facts, then the receipt picker, then a bottom "Confirm purchase".
- Wrapped in `AnyView` twice (`:229`, `:234`), which costs view identity.
- Hardcoded "Insurer: Atlas Insurance" (`:267`). The `.needInsurer` failure tells the player to "Choose an insurer first" (`:290-292`), but nothing in Atlas lets them choose one. That is a dead end.
- "Back to My Insurance" (`:229`) and "Go to My Insurance" (`:310`) name a section that does not exist under that title.
- Signature moment: the policy document slides up as a paper certificate, and the premium is written onto it.
- Effort: S/M.

### Insurance active, `activatedView`, `AtlasApp.swift:300`, flow step
- `ShopSuccess` showing the policy number, period, company and receipt. Same static check circle as every app.
- Signature moment: an embossed seal stamps the policy number with a heavy haptic thud.
- Effort: S.

### Cancel policy, `askToCancel`, `AtlasApp.swift:208`, popup
- Popup, then a toast. The row moves between sections with no animation.
- Effort: S.

---

## Luxury ("Private sales"), `LuxuryView.swift`, `LuxuryShowroom.swift`, `LuxuryVault.swift`, `LuxuryItemSheet.swift`, `LuxuryGateView.swift`

Brand today: the most distinct of the five. It uses near-black `0A0B0E`, gold `C5A059`, a tracked serif "PRIVATE SALES" wordmark (`LuxuryView.swift:90`), uppercase tracked category tabs (`LuxuryShowroom.swift:54`), a 320pt flagship photo, a 30pt serif name and gold price figures. Buying: tap a card, then the `centerSheet` with photo, specs, breakdown and Cash/Financed choice, then "Confirm purchase". The purchase completes immediately (no `confirmAction` popup, unlike every other app). Then `Haptics.success()` fires, a `tellLuxury` toast appears, the sheet closes and the tab flips to My Vault (`LuxuryView.swift:35`). Buying a jet ends with a sheet dismiss and a tab switch.

### LuxuryView (shell and tab bar), `LuxuryView.swift:9`, screen
- `LuxuryHeader` (round back button, wordmark, "Cash available"), then a `SegmentPager` of Showroom and Vault, then a custom bottom tab bar (`:51-75`, glyph plus caption, gold when on).
- Motion: the pager slide (`Design/SegmentPager.swift:35`) and `Haptics.choose()` on a tab. Item and inspect sheets use `centerSheet ... tone: .prestige` (`:34-39`). Whatever prestige motion `centerSheet` has comes from outside this slice.
- The gate swap (`:22`) is a hard cut from the gate to the app when access flips.
- Signature moment: when access is granted, the gate's gold glyph opens like a vault door into the showroom.
- Effort: M.

### LuxuryGateView, `LuxuryGateView.swift:5`, screen (locked state)
- Centred glyph, "Private sales" label, "By application only" title, a message, and "Apply for access" (or a caption "You may apply again later").
- Motion: `Haptics.tap()` only (`:49`). After applying, the result is whatever text `luxuryGate` gives. Nothing says "application sent", there is no pending visual, and a decline gets no ceremony.
- States: only declined, applicable and not applicable. No "under review" state.
- Reads as a web page: a centred login-wall card.
- Signature moment: an embossed invitation envelope. Applying seals it with wax. A decline comes back as a returned card, and acceptance as a gold-edged member card.
- Effort: M.

### LuxuryShowroom, `LuxuryShowroom.swift:6`, tab
- Category rail (`:45-69`), then the flagship `LuxuryHero` (the most expensive item of the filter, 320pt photo, "In your vault" chip, `:108-132`), then "N pieces" and a sort toggle text button, then a `LazyVStack` of `LuxuryCard`s (220pt photo, category, title, trend with % a year, gold price, upkeep, `:134-157`).
- Motion: `Haptics.choose()` on a category or sort. The underline and the list reorder snap with no animation.
- States: no empty state for a category with zero items (data probably prevents it). The flagship changes with the filter, with no transition.
- Performance: `items` is filtered and sorted in `body` (`:14-17`). `owned()` scans `e.luxuryPieces` per card (`:43`). `LuxuryPhoto` decodes full images synchronously (`LuxuryView.swift:116`).
- Reads as a web page: an e-commerce feed, though an editorial one. The photos are static, and nothing shows value moving, even though `growth` and `trend` exist.
- Signature moment: a slow parallax and light sweep across the flagship photo, with a gold sheen moving across the serif name as you scroll.
- Effort: M.

### LuxuryItemSheet, `LuxuryItemSheet.swift:6`, sheet
- `LuxuryItemHead` (240pt photo, category, title), then `LuxuryItemSpecs` (a two-column `LazyVGrid` of caption over body text, `:132-156`), then `LuxuryBreakdown` (price, upkeep in red, value change), then settlement (a Cash/Financed `SegmentedPill` plus five finance `LuxuryLine`s), then a footer reading "Due at closing" with a `PrimaryAction`.
- No `ScrollView` (`:23-34`). With financed lines open on a small phone, content can overflow unless `centerSheet .fitBleed` scrolls, which is unverified.
- Motion: none. Finance lines pop in with no animation. Errors show as inline `.risk` text (`:51`).
- Confirmation: none. "Confirm purchase" buys at once (`:92-108`), the only app without the shared popup.
- Reads as a web page: a spec table and a payment toggle for a superyacht.
- Signature moment: on purchase, the photo dims and a gold "SOLD" lot card slides over it. The price counts down out of "Cash available" in the header, then the piece drops into the vault tab icon.
- Effort: M/L.

### LuxuryVaultTab, `LuxuryVault.swift:6`, tab
- Summary (40pt serif worth, gain or loss on what you paid, piece count and upkeep), then a non-lazy row list (80x60 photo, name, value, change, chevron).
- Motion: `Haptics.tap()` per row (`:57`). Worth does not count.
- States: an `EmptyState` with a bank glyph and "Open the Showroom" (`:19`), which is generic.
- Reads as a web page: a portfolio list.
- Signature moment: a vault wall of lit display niches. Each piece sits in a niche, and the total worth ticks like an auction-house board when a week passes.
- Effort: M.

### LuxuryInspectSheet, `LuxuryVault.swift:80`, sheet
- Reuses `LuxuryItemHead`, then a use line, then `FlatRow` facts, then a "Use" `SegmentedPill` (charter, rent, museum), then the e5 castle open/private pill, `LendPieceSection`, and a `WrapRow` of compact buttons (host dinner, retreat, a week off), then a red tertiary "Sell for X".
- No `ScrollView` and a long conditional stack (`:100-116`), so overflow is likely for estates.
- `store.act` runs inside `Binding` setters (`:158-159`, `:165-166`), so a pill tap mutates the game. Feedback is a `store.saved` toast only.
- Reads raw JSON in `body` (`e.state.rest["lux"]...`, `:151`, `:163`) and force-unwraps `vint!` (`:152`).
- "A week off" acts with no confirmation (`:196-201`). Dinner and retreat go through a popup.
- Sell: popup, then a toast, then dismiss. No sale moment.
- Reads as a web page: a settings sheet of segmented controls.
- Signature moment: selling brings down an auction gavel with the price stamped, and the photo desaturates out of the vault.
- Effort: M.

### Shared Luxury components
`LuxuryPriceLine`, `LuxuryChip`, `LuxuryLine`, `LuxuryPhoto` (`LuxuryShowroom.swift:83-106`, `LuxuryItemSheet.swift:173`, `LuxuryView.swift:102`). `LuxuryFacts.item` (`LuxuryView.swift:125`) is dead: nothing calls it.

---

## Marketplace (used goods, NPC and online players), `MarketplaceApp.swift`, `MarketplaceListing.swift`, `MarketplacePlayers.swift`, `MarketCards.swift`, `Design/ListingKit.swift`

Brand today: teal on cream with an orange "New listing" floating pill (`MarketCards.swift:130-150`). A gold-currency pill sits in the band (`:66-82`). Cards are bordered rounded tiles with a photo, a dark gradient caption, a black "Used" or condition badge, the price, a seller avatar and a cart glyph (`MarketCards.swift:3-64`). It reads like Facebook Marketplace or Vinted. Buying from an NPC: tile, then the listing page, then "Message seller", then the haggle `centerSheet` with live price, seller line, patience bar and Discuss/Buy, then the popup, then a toast "Bought X for Y", then back to the grid (`MarketplaceListing.swift:260-270`). There is no success page. Buying from a player: tile, then the player listing, then "Buy now", then a popup "Send buy request". It then runs async, ending in `Haptics.success()` and nothing else (`MarketplacePlayers.swift:386-391`).

### MarketplaceApp (shell, header, FAB), `MarketplaceApp.swift:7`, screen
- Band with the gold pill. Under it, a header of up to three stacked rows: the Mode chip row (Near you, Players, Deals (n), Sell), a kind or filter chip row, and the used-car lot line (`:86-132`). Then a `SegmentPager` of the four modes (`:207`). The orange FAB floats at the bottom (`:55-57`).
- Navigation is three optionals (`openID`, `playerListingID`, `itemID`) rather than steps (`:79-84`). The NPC listing detail renders inside the pager page (`:267-270`), while the player and inventory details replace the pager (`:201-205`). That makes two navigation models in one app.
- Motion: the pager slide. `ShopChip` fires `Haptics.choose()`. The selected chip fill snaps.
- Performance: `.task(id: mode)` refetches online listings on every mode swipe (`:64`).
- Reads as a web page: a filter-chip toolbar stack, 150pt or more of chrome before content.
- Signature moment: the FAB unfolds into a price-tag, string and all, that you "pin" on an item.
- Effort: M.

### Near you grid, `gridPage`, `MarketplaceApp.swift:280`, tab
- `ShopCompanyMenu` "Buying for", then "N listings" with a subtitle, then a tools row (Filter menu pill, Sort menu pill, search box with `minWidth 110`, squeezed into one line, `:140-161`), then the empty note, then a two-column `ShopGrid` (lazy) of `MarketplaceTile`s, then a 56pt spacer for the FAB.
- Motion: tap haptic, `newMarker` badges (`:302`).
- States: empty or no-match with "Show all listings". With no company it shows "Nothing to buy for" (`:275`).
- Performance: `MarketplaceBridge.listings` plus `visible()` filtering and sorting in `body` (`:265`, `:182-198`). The category check calls `ArtLibrary.itemKeys` per listing (`:178`).
- Reads as a web page: a classifieds grid with sort and filter pills.
- Signature moment: fresh listings arrive as a little corkboard pin-drop into the grid as days pass, with "today" items wiggling once.
- Effort: M.

### MarketplaceListingPage (NPC), `MarketplaceListing.swift:47`, flow step
- 280pt photo, then the price in `.display`, title, city and posted, then the blurb, then the "Seller" `LedgerRow` with initials, then an optional "Your lot" facts block, then a bottom "Message seller" button with a caution reason when blocked.
- Motion: none on the page.
- States: refused ("Not selling to you"), lot full, and lot zero. All are caption text under a disabled button.
- Signature moment: the seller's avatar leans in from the side with a speech bubble greeting, setting up the haggle.
- Effort: S/M.

### MarketplaceDealView (haggle sheet), `MarketplaceListing.swift:141`, sheet
- Title, then a `CountedFigure` price (`.display`) that animates down, flashes green for 1.3s on a drop (`:243-251`) and shakes on refusal (`ShakeEffect`, `:7-39`, reduce-motion aware). Then the seller's last line, a `ProgressLine` patience bar, and two equal-width secondary buttons (Discuss/Don't buy, Buy at X).
- Haptics: `choose` on a price drop (`:233`), `warning` on stuck (`:238`), `success`/`warning` on buy.
- This is the best moment in the slice, but the frame is still plain: no seller face, the patience bar is a 4pt line, and both buttons share one style, so "Buy" has no weight.
- `flashGreen` uses `Task.sleep` (`:247`) rather than an animation timeline.
- Signature moment: the patience bar as a burning fuse, with the seller's avatar changing expression (smile, then flat, then arms crossed) per `mood`. The price tag is crossed out and rewritten by hand on each drop.
- Effort: M.

### Players grid, `playersPage`, `MarketplaceApp.swift:220`, tab
- Same layout as Near you but with `PlayerListingTile`s (condition badge and online dot, `MarketplacePlayers.swift:231-241`).
- States: signed out, loading (`OnlineWaiting`), failed with retry, and empty. Those are covered, but the grid renders even when the states show (`:251`). Harmless, since it is empty.
- Performance: filter and sort in `body`, with `Date()` in body (`:223`).
- Money is formatted `"1,234 EUR"` by `ListingFormat.money` (`MarketplacePlayers.swift:8-11`), while the Near you tab uses `cur.tidyShort`. The two tabs of one app show prices differently.
- Signature moment: online sellers' avatars breathe with a soft live ring, and offline ones are greyed like a closed stall.
- Effort: S/M.

### PlayerListingPage, `MarketplacePlayers.swift:243`, flow step
- `ListingHero` (260pt, location pill, a "1/1" counter that is always 1/1 because there is no gallery (`:274`), a Share pill), then the title and kind capsule, then `ListingStats` (price | posted), then Details facts, then a Seller panel that is a `NavigationLink` to `PlayerProfileView` (a navigation push inside the phone app, `:324`), then a deal note and a problem caption. The bottom bar has Buy now, Make an offer, Accept/No thanks or Withdraw.
- Offer sheet (`:372-384`): body text, a `MarketPriceField` (decimal pad, an underline only), and "Send offer".
- Motion: none. `run()` waits on async work with no spinner. Buttons only disable on `model.busy` (`:360`).
- Reads as a web page: it is close to a copy of a classifieds detail page, down to the "1/1" photo counter.
- Signature moment: a sent buy request is drawn as a sealed envelope flying to the seller's avatar, and the held cash leaves your balance as a "held" chip.
- Effort: M.

### MarketDealsView, `MarketplacePlayers.swift:394`, tab
- Two text sections, "Wants to buy from you" and "Your requests", with rows of `SellerLine` (a raw `Color.green` dot, `:220`), title, price text and up to three buttons in an HStack (Accept, Decline, Discuss, `:450-454`), which is cramped at phone width. A "Lower the price" sheet comes with a price field.
- No art, thumbnails or status chips. Outgoing rows have no identifier.
- States: a single empty note.
- Reads as a web page: an inbox of form rows.
- Signature moment: each deal as a handshake card. Accepting snaps the two avatars together with the price between them.
- Effort: M.

### MarketSellView, `MarketplacePlayers.swift:479`, tab
- "For sale" rows with a "Take down" button styled with `.textStyle` rather than a button style (`:511-516`), so it falls back to the default button look. Then "Inventory" with 84x64 photo rows.
- Take down: popup, then fire-and-forget `Task`, with no success or failure feedback (`:513`).
- Signature moment: listed items wear a hanging price tag that swings when you scroll.
- Effort: S/M.

### MarketPickItemSheet, `MarketplacePlayers.swift:556`, sheet
- A plain list of title and value rows with no thumbnails. Luxury pieces run a move-to-inventory engine action on tap with no confirmation (`:574-579`).
- Effort: S.

### InventoryItemPage, `MarketplacePlayers.swift:599`, flow step
- 280pt photo, then value, title, Item facts, Repair offers (rows that open a popup), "Sell through your dealership" (buttons that act immediately, no confirmation, `:676-679`), then a bottom "List for sale" / "Keep it" (no confirmation, `:696-699`). The list sheet holds a price field.
- Feedback: failures are toasts. Repair success is silent (`:650-651`).
- Signature moment: sending to repair shows a tow-hook pulling the photo off screen with an ETA chip.
- Effort: M.

### MarketCard, `MarketCards.swift:3`, component
- The shared tile for both grids. It has a 150pt photo, a black capsule badge, a gradient caption, the price figure, avatar, seller, online dot and a decorative cart circle that does nothing on its own.
- Effort: S.

### ListingKit (`ListingPill`, `ListingHero`, `ListingPanel`, `ListingStats`, `ListingCountdown`), `Design/ListingKit.swift:7-117`, component
- Used by PlayerListingPage, and `ListingCountdown` by `AuctionsApp.swift:368`. The hero overlays use raw `Color.black`/`Color.white` and ignore the palette (`:19`, `:43-47`).
- Effort: S.

---

## TechPro (equipment store), `TechProApp.swift`, `TechProSuppliers.swift`, `TechProProduct.swift`, `TechProOwned.swift`

Brand today: green on mint-grey, a shopping-bag glyph, a cart button with a count badge in the band (`TechProApp.swift:114-129`). A storefront hero reads "3 things to buy", and round category icons sit in white circles (`:293-314`). It is a Best Buy or Currys pastiche. Buying runs through ten steps (`:63`): the store, then category, then suppliers, then the product, then "Add to basket" (`Haptics.success()` plus a toast "Added to your basket", `TechProProduct.swift:94`, `TechProApp.swift:507`), then the basket, then "Checkout", then delivery choice, then "Pay securely". Then the player types or autofills an account holder and number, which must match the bank (`:732-741`). Then "Continue", then the popup, then "Order placed". That is the longest, most form-heavy flow in the game for buying a till.

### TechPro shell, `TechProApp.swift:56`, screen
- Band with the cart. `ShopTabs` (Store, Products, My items, My orders) show only on the four tab steps (`:98`). A `SegmentPager` renders the tabs (`:163`), and the other six steps hard-cut in (`:178-196`).
- `select()` empties the basket silently, or with a toast, when the company changes (`:246-255`).
- Motion: the pager slide. The cart badge `ShopCount` appears without a bump when its count changes.
- Signature moment: see Product and Basket.
- Effort: M.

### Store front, `storeView`, `TechProApp.swift:262`, tab
- "Shopping for" menu, then a hero ("All set" / "N things to buy", cash, deals count, a full-width "Shop what you need"), then a horizontal category icon row, then "Deals this week" (or "Black Friday: up to X% off", `:391`) as a two-tile grid, then "For X businesses" with the top four tiles and "See all".
- Tiles: `TechTile` → `ShopProductCard` (120pt photo, red `-N%` capsule, name, "from X" price, status note Missing / 1 of 3 / In place / Upgrade, `TechProSuppliers.swift:7-22`).
- Motion: tap haptics only. Black Friday gets a different string and nothing else.
- Performance: `equipmentNeeds` once here, but `tile()` → `vehiclePhoto` and `tileItem` each do a `catalog.allEquipment.first(where:)` per tile (`:348-359`).
- Reads as a web page: a retail homepage.
- Signature moment: on Black Friday the hero becomes a slashed-price banner with tickets fluttering. On normal weeks, "Missing" tiles pulse a soft red outline matching the shelf gap in your company.
- Effort: M.

### Products / category, `categoryView`, `TechProApp.swift:430`, tab
- Search field, then a shelf chip row (All, On sale, departments), then the title, count and sort `Menu` (7 options), then the empty note, then the `ShopGrid`.
- Performance: `shelfItems` filters and sorts in body. `presentDepartments` calls `equipmentNeeds` a second time (`:473-477`).
- Signature moment: re-sorting shuffles the tiles to their new positions instead of snapping.
- Effort: S/M.

### TechProSuppliers, `TechProSuppliers.swift:24`, flow step
- Hero (kind label, item name, "N suppliers · from X"), then "Choose a supplier" with a sort menu, then rows (56pt thumb, title, stars text "4.2 ★ (311)", price, red -%, chevron). Special rows: "Buy it used on Marketplace", which jumps apps through `store.openApp(.marketplace)` (`TechProApp.swift:481-484`, no transition), "Your own companies" and "Your companies".
- Rating is a text star, not a visual.
- Signature moment: supplier rows as brand shelf-cards with a star bar filling to the rating and a reliability gauge needle.
- Effort: S/M.

### TechProProduct, `TechProProduct.swift:19`, flow step
- 220pt photo, then the title, kind, life, warranty, "You have 1 of 3 needed" (caution tint), the deal caption, a Buy/Lease `SegmentedChoice`, and options. Options are a `ShopQuantity` stepper (`Design/ShopControls.swift:3`), a Cash/Finance `SegmentedChoice`, and an "About this offer" facts table, or plan rows with "Add", or own-company rows. At the bottom are a basket strip ("N items in your basket · View basket") and a `ShopActionBar` (price tag plus "Add to basket").
- Motion: `Haptics.choose()` on the stepper, `Haptics.success()` on add (`:94`, `:361`). That is the same success haptic as a completed payment, used for a basket add. The toast comes from the parent.
- The "Used" mode exists in the enum (`:30`) but is never offered (`:59`). Dead case.
- `AnyButtonStyle` (`:379-383`) is dead: nothing uses it.
- Own-company buy is a popup, then a toast, and stays on the page.
- Reads as a web page: a product detail page with quantity and payment widgets.
- Signature moment: "Add to basket" flies the product photo in an arc into the band cart, and the badge bumps with a spring.
- Effort: M.

### Basket, `basketView`, `TechProApp.swift:523`, flow step
- Hero (due), then rows (48pt thumb, name, subtitle, price, X remove), then a caption, then a bottom "Checkout".
- Performance: `storeQuote` per line in body (`:524`). `basketRow` calls `e.equipmentNeeds` for every row (`:560`), the heaviest repeated read in the slice.
- Remove: haptic plus a toast. The row vanishes with no animation.
- Empty: hero "Empty" plus a tertiary button.
- Signature moment: the basket as a shopping trolley that tilts as rows are added and removed.
- Effort: S/M.

### Checkout, `checkoutView`, `TechProApp.swift:589`, flow step
- Hero (total, arrival), then Delivery `ShopChoiceRow`s (own fleet, standard, express), then the receipt picker, then Summary facts, then "Pay securely".
- The digital-delivery choice row has an empty action (`:616`).
- Each delivery option runs a full `storeQuote` (`:590-612`): four quotes per render.
- Signature moment: choosing express versus standard slides a little van along a route line to an arrival date.
- Effort: S/M.

### Payment, `paymentView`, `TechProApp.swift:662`, flow step
- Hero "Pay", then a saved-account choice row with "Autofill from Bank", then holder and number `LedgerField`s, then a "Save my details" toggle, then an inline error, then "Continue". A mismatch gives a warning haptic and "These details do not match your account" (`:735-737`).
- This is a real web-checkout form inside a game. Typing a 16-digit account number to buy a printer is friction without play.
- Signature moment: if the step is kept, Autofill types the details in with a typewriter cadence, and a card-tap animation fires on Continue. Otherwise drop the step.
- Effort: S (cut) / M (stylise).

### Order placed, `placedView`, `TechProApp.swift:782`, flow step
- `ShopSuccess` showing order number, arrival, carrier and total.
- Signature moment: a parcel is taped shut, a shipping label prints with the order number, and the parcel drops onto a delivery van.
- Effort: M.

### My orders, `ordersView`, `TechProApp.swift:794`, tab
- Hero ("2 on their way"), then a non-lazy list of glyph rows (cart or check glyph, items joined, number, company, carrier, "Arrives" date). It reads across all companies, `flatMap` in body (`:795-797`). `ForEach(... id: \.offset)` (`:807`) loses identity when orders change.
- Signature moment: in-transit orders show a mini progress track with a van moving from depot to company over the delivery days.
- Effort: M.

### My items, `TechProOwnedView`, `TechProOwned.swift:7`, tab
- Hero ("Condition: Good", units, in repair), then "Still needed" `LedgerRow`s with a "Shop" value, then "What you own", which is one link row out to the company Operations screen (`:29-34`). The tab never lists what you own. It is thin and arguably unfinished.
- Signature moment: a pegboard of owned kit silhouettes, greyed and cracked as condition falls.
- Effort: M.

---

## Shared kit components (player-recognisable)

### ShopBand, `ShopKit.swift:23`, component
48pt bar on `P.page`: back glyph, brand glyph and title, optional trailing. No brand wordmark, logo art or colour band. The brand glyph is the only brand mark, at icon size. Effort: S.

### ShopHero, `ShopKit.swift:114`, component
A caps label over a 40pt serif medium figure (`.serif` system font) and a note. It appears on almost every page of all four light apps, so they share one face: New York serif. Effort: S.

### ShopSuccess, `ShopKit.swift:618`, component
The one completion page for AirStay, Atlas and TechPro: a 56pt white check on a green circle, a serif title, a message, an optional extra, facts and two buttons. No animation, no stamp or reveal. Haptics on the buttons only. It is the single biggest generic moment in the slice. Effort: M (one bespoke receipt per brand).

### ShopProductCard / ShopPhoto / ShopThumb, `ShopKit.swift:241-338`, component
The photo falls back from item-sheet art to a named asset to a glyph on `cardDeep` (`:259-278`). Decode is synchronous and cached (`Design/ArtLibrary.swift:40-48`). There are no shimmer or fade-in states, and missing art is a grey box with a glyph. Effort: S.

### ShopChoiceRow / ShopReceiptPicker / ShopCompanyMenu, `ShopKit.swift:463-603`, component
Radio rows (ring or check glyph, wash on selected). The receipt picker appears on every checkout and repeats the company list. The company menu is a native `Menu`. Effort: S.

### ShopTabs / ShopChip / ShopChipRow / ShopSearchField / ShopMenuLabel / ShopMoreMenu, `ShopKit.swift:71-461`, component
Standard capsule chips (ink fill when selected), a capsule search field, an ellipsis `Menu`. Selected-state changes are instant. Effort: S.

### ShopQuantity, `Design/ShopControls.swift:3`, component
A minus/number/plus stepper on an inset. The plus is `Glyph.hire`, a borrowed glyph. The number does not animate. Effort: S.

---

## Cross-cutting

1. **One checkout kit, four logos.** AirStay, Atlas, TechPro and Marketplace differ only by `OutsidePalette` accent and band glyph. The type, spacing, card shapes, hero and success pages are identical (`ShopKit.swift`). Making each brand distinct needs per-app type and layout tokens (a brand font weight or width, card radius, photo treatment, header art), not only colours. The splash palettes (`OutsidePalettes.swift:112-136`) are the only bold brand colour, and they vanish after launch.
2. **No motion grammar.** Every flow is `@State step` plus `switch`, and every change is a hard cut (`AirStayApp.swift:57`, `AtlasApp.swift:38`, `TechProApp.swift:178`, `MarketplaceApp.swift:200`). Press feedback is `opacity 0.6` (`Motion.swift:44`). Selected chips, tabs, sort orders and list inserts and removals all snap. The only motion comes from `SegmentPager`, `ProgressLine`, `CountedFigure` and `ShakeEffect`, and only the haggle sheet uses the last two.
3. **Completion is inconsistent.** AirStay rent and buy, Atlas buy and the TechPro order get `ShopSuccess`. AirStay lease move, Atlas cancel, Marketplace NPC buy, Luxury buy and sell, and repairs end in a toast. Marketplace player actions and take-down end silently. Luxury buy is the only purchase with no confirm popup. Several engine actions run with no confirmation at all (Luxury "A week off" `LuxuryVault.swift:196`, dealership stock `MarketplacePlayers.swift:676`, "Keep it" `:696`, the luxury-to-inventory move `:576`).
4. **Haptics are thin and miscalibrated.** Only `tap`, `choose`, `success` and `warning` are used. `success` fires on a basket add (`TechProProduct.swift:94`) with the same weight as paying. There are no sound calls anywhere in the slice.
5. **Blocked-state handling is split.** `PrimaryAction(blockedReason:)` explains itself (TechPro, Atlas, Luxury). `ShopFilledButtonStyle().disabled()` does not (AirStay Continue `:361`, Marketplace offer and list sheets).
6. **Money formatting differs** between `store.short`, `store.short(v, in:)`, `store.money`, `cur.tidyShort`, `cur.tidyDisplay` and `ListingFormat.money` ("1,234 EUR"). Near you and Players in one app show prices differently.
7. **Performance.** Engine queries repeat inside `body`: `premisesTerms` twice per AirStay card, `equipmentNeeds` per basket row (`TechProApp.swift:560`), four `storeQuote`s per checkout render, `coverageOverview` twice per Atlas step, and orders flattened across all companies. Images decode synchronously on the main thread on first sight (`ArtLibrary.swift:44-46`). There are `AnyView` wrappers in Atlas, and non-lazy `VStack`s for Rented, Vault, Orders and Deals. `ForEach(Array(enumerated()))` with `\.offset` ids appears in TechPro orders. Online refetch runs on every Marketplace mode swipe. There is a `GeometryReader` inside `ProgressLine`, but it is used once per screen, so that is fine.
8. **Dead or unfinished items:** `AnyButtonStyle` (`TechProProduct.swift:379`), `LuxuryFacts.item` (`LuxuryView.swift:125`), the never-offered `Mode.used` (`TechProProduct.swift:30`), the hardcoded "1/1" photo counter (`MarketplacePlayers.swift:274`), "Insurer: Atlas Insurance" plus the unreachable "Choose an insurer first" (`AtlasApp.swift:267`, `:291`), "Rent confirmed" shown on buy (`AirStayApp.swift:431`), TechPro "My items" never listing the items (`TechProOwned.swift:29`), and borrowed glyphs (`Glyph.techPro` for AirStay Shops, `Glyph.hire` as plus, `Glyph.bank` for vault). Luxury sheets have no `ScrollView` and risk overflow (`LuxuryItemSheet.swift:23`, `LuxuryVault.swift:102`).
