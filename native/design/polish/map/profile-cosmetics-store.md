# Profile, cosmetics and Store: polish map

Slice: `Features/Profile/` (8 files), `Features/Cosmetics/` (5), `Features/Store/` (20), `Core/GameStore+MoneyPacks.swift`, `Core/Purchases/PurchaseManager.swift`, `Design/PlayerCard.swift`, `Design/ProfileBadges.swift`, `Design/RewardThumb.swift`. Paths are relative to `native/App/Ledger`. Every file was read in full. Nothing was built or run: behaviour marked "by code reading" needs one check on a phone.

## Overview

This slice is where the player looks at themselves and at what they own, and where they spend. It holds the only real set piece in the app (the box opening) and the largest amount of flat form UI around it.

What is on screen today:

- **Two unrelated looks.** The Store tab is loud: saturated purple, orange and yellow, 4 pt corners, black italic caps, yellow price bars (`StoreColors`, `Features/Store/StoreLook.swift:5-23`). Everything it leads to (the box screen, the result popups, the cabinet, auctions, the profile, the wardrobe) is the muted dark app theme with 12 to 28 pt corners and gold accents. Tapping a box tile changes the art direction mid-flow.
- **One set piece, played inside a dialog.** The box opening has a recoloured video clip, drawn gas, sparks, a flash, a card flip, confetti and timed haptics. It runs inside the generic popup card with a title bar that already says "You opened a box" and a two-button footer visible throughout.
- **No sound.** There is not one `SoundCues.play` call in the slice, and the opening clip is muted (`Design/AnimatedArt.swift:237`).
- **Feedback is text.** A sale, a listing, a completed collection, a redeemed gift, a finished purchase: each is a line of green caption text or a modal with a "Done" button.
- **Motion outside the opening is close to nil.** Three Store sections fade up on appear, buttons dim to 60% opacity on press (`PressableStyle`, `Design/Motion.swift:44-52`), a few content swaps use a 0.2 s ease. Profile, wardrobe, cabinet, trophies, auctions list and the listing form have no animation at all.
- **Stock iOS controls show through:** `Menu` (profile privacy, auction filter), `Toggle` (listing), `PasteButton` (redeem), `ProgressView` (collections, bundle wait), `Link` (terms).
- **Dead and half-built pieces** are listed under Cross-cutting. The largest: the Store's float and sheen modifiers are empty stubs still called from live code; "Show on your profile" writes a list no view reads; animated profile cards are frozen on the player card they are for; no animated-backdrop clip exists in the bundle.

Sections: A is the box opening beat by beat. B to F are one record per surface. G is cross-cutting.

---

## A. Box opening and reward reveal, every beat as built

Files: `Features/Store/BoxView.swift`, `Features/Store/LootReveal.swift`, `Features/Store/StoreEvents.swift:65-177`, `Design/AnimatedArt.swift:117-262`.

### A1. Ways in

| Entry | Code |
|---|---|
| Store, "Boxes" / "Card packs" tile | `StoreApp.swift:72-81` `NavigationLink` to `BoxView` (stock nav slide) |
| Store, "Your boxes" stock tile | `StoreApp.swift:119-128` |
| Store, event tile | `StoreEvents.swift:15-21` |
| Bought bundle | `StoreApp.swift:60-65` then popup `BundleOpenSequence` (`:49`) |
| Unseen opening from an earlier visit | `BoxView.swift:81-85`: on appear, `session.pendingOpening` is shown at once and the whole build-up replays |

### A2. Single box, in order

**Beat 0. The box screen** (`BoxView.swift:53-80`). Chest picture 190 pt, centred, still. `.storeFloat(amplitude: 5, period: 4.6)` on it (`:55`) does nothing: `StoreFloat.body` returns `content` (`StoreFx.swift:21-28`). Under it: three-line blurb, the price as a 10 pt flat gold dot plus number plus the word "gold" (`GoldAmount`, `StoreParts.swift:38-50`, not the `StoreCoin` used one screen earlier), a stock line, then two full-width text buttons: "Open box for 120 gold" and "Open 10 boxes for 1 200 gold". Header: box name, subtitle "Paid with gold", info button.

**Beat 1. Tap "Open box"** (`:65`). No haptic: the call site has none and `PrimaryButtonStyle` adds none (`Design/ButtonSystem.swift:110-117`). `open(1)` (`:148-161`):
- From stock (cost 0): goes straight to `start`.
- Paid: `StorePurchase.ask` (`StorePurchase.swift:60-65`). Short of gold opens `ShortOfGoldCard`. Otherwise a text confirm popup: "Open a box?" / "If you buy this, you open a cabinet box now. You pay 120 gold." / button "Buy". `alwaysAsk: true`, so it shows every time.

**Beat 2. Waiting on the server** (`start`, `:224-232`). `working = true` disables both buttons. No spinner, no change to the chest. If the call fails for any reason other than gold, nothing is shown: `session.problem` is only printed in the X-ray variant (`:61`). A failed normal open is silent.

**Beat 3. The popup arrives** (`:88-92`). `centerSheet(item:, title: "You opened a box", size: .fitFixed, category: .detail)`. The `.detail` entrance slides the card in 90 pt from the right on a spring (response 0.38, damping 0.9; `Design/PopupEntrance.swift:21,35`) over the dim. The title announces the result before anything has opened. The chest on the screen behind and the chest in the popup are not connected.

**Beat 4. Build-up** (`BoxResultCard.play`, `:335-359`; `BoxShake`, `LootReveal.swift:133-208`). Dismissal is locked (`centerSheetLocked`, `:303`). The footer shows "Done" and a greyed "Open another"; "Done" here means skip (`:305`). "Tap to skip" sits at the bottom of the stage from the first frame (`:394`).

Length depends on the best rarity inside (`LootTiming.buildUp`, `LootReveal.swift:8-15`): 3.6 s common, 3.8 s rare, 4.1 s epic, 4.5 s legendary. The last 1.5 s is the burst (`:18`).

A `TimelineView` at 60 fps (`:144`) drives `LootPulse` (`:88-128`):
- First fifth: the chest sits still with thin grey wisps.
- Quiet part: the chest wobbles in beats that come faster and faster (`shakePhase`, `:30-32`): rotation up to about 4.6 degrees, sideways up to 3.7 pt, scale up 4% (`chest`, `:178-185`). Strength is multiplied by a per-rarity `power` of 0.7 / 0.8 / 0.9 / 1.0 (`LootGlow`, `:223-226`), so a legendary shakes about 40% harder than a common from the first wobble. The build-up length and the shake give the rarity away before the colour does.
- Gas: two `Canvas` layers, 16 wide wisps behind and 8 small ones in front, additive radial ellipses rising from the lid seam (`LootGas`, `:245-281`). Smoke grey (`ClipGrade` 0.80/0.84/0.90).
- The chest itself is the box's own `box.<kind>.open.mp4` (19 clips in the bundle, 165 to 685 KB) played by a muted `AVPlayer`, slowed to stretch over the quiet part and then sped up for the burst (`OneShotView.start`, `AnimatedArt.swift:231-252`). Every frame goes through a Core Image recolour (`ClipGrade.apply`, `:144`) and is screen-blended with a feathered radial mask (`LootReveal.swift:190-195`). No clip: a still chest picture at 60% size.
- 1.3 s before the end the gas, glow and clip light turn from grey to the rarity colour over 0.85 s (`colour`, `:120`): grey `A7ABB3`, blue `4C8DFF`, purple `A65CFF`, gold `FFC93C`. The comment calls this the reveal (`:99`).
- Burst: 14 sparks, or 26 for epic and legendary, orbit and rise from the seam (`LootSparks`, `:331-357`); the chest swells 6% and the shake damps; a white-to-colour radial whiteout covers the last 0.24 s (`:121`, `:170-172`).

Haptics (`LootHaptics.buildUp`, `:52-64`): a soft tap (`Haptics.tap`) on each early beat, a medium impact (`Haptics.countDone`) on the later beats and at the start, +0.5 s and +1.0 s of the burst. Nothing at the peak itself (`:60` breaks before firing).

Sound: none.

The clock starts at `Date()` when the task begins (`BoxView.swift:356-357`), not when the video has its first frame. The player is created cold in `makeUIView` with no preload, so the clip can run behind the gas and the haptics (by code reading).

**Beat 5. The card appears** (`reveal(_:)`, `:361-367`). `revealed` flips under a spring (response 0.55, damping 0.66). The stage swaps (`stageBody`, `:402-433`):
- `BoxShake` is removed (default fade; the video view is torn down).
- A radial glow, `LootMist` (the same gas at 30 fps, `LootReveal.swift:285-312`) and a face-down card scaling in from 0.3 with a fade (`:421`).
- `LootFlash`: a 300 pt white-to-colour disc that grows 0.7 to 1.5 and fades over 0.6 s (`LootReveal.swift:315-328`).
- The opening is acknowledged to the session (`onRevealed`, `:364`).

No haptic at this instant. The card back is a dark card with an SF Symbol question mark, and its border and question mark are already in the rarity colour (`LootCardBack`, `LootReveal.swift:382-396`). The colour here is the pastel `BoxRarity.tint` (`StoreParts.swift:4-13`: `7F9BC4`, `B59AD6`, `E0BC5E`), not the saturated burst colour from half a second earlier, so the hue visibly shifts between burst and card.

**Beat 6. Hold** (`turnOver`, `:370-375`). The card waits face down: 0.35 s common, 0.45 s rare, 0.7 s epic, 1.1 s legendary (`LootTiming.hold`). A tap flips it at once (`tapStage`, `:377-385`).

**Beat 7. Flip.** `faceUp = true`. The card turns 180 degrees round the vertical axis over 0.75 s with perspective and an 8% bump at the half turn (`FlipFaces`, `LootReveal.swift:360-380`; `.animation(.easeInOut(duration: 0.75))`, `:437`). At the same moment, under a 0.35 s ease-out (`:373`):
- glow and mist brighten (`:410-414`);
- `StoreRays` fade in: ten rays in an angular gradient, static, the doc comment says "Still rays" (`StoreFx.swift:179-200`);
- `ConfettiBurst` for rare and better: 30, 60 or 90 pieces, gold only for legendary (`:424-427`). It fires when the flip starts, so it launches while the card is still edge-on;
- the text block fades up 10 pt (`:293-298`) and takes height from the stage, so the card shrinks while it turns (`cardWidth`, `:405`).

Haptic (`LootHaptics.flip`, `LootReveal.swift:67-84`), fired at the start of the turn, not when the face shows: common one soft tap; rare one success; epic two successes 180 ms apart; legendary a medium impact then three successes 140 ms apart.

Card face (`LootCardFront`, `:400-416`): the prize fills the card (`RewardStage`). Clothing is shown on the player's own avatar, a backdrop behind it, a card as its face, an artifact as its picture, gold as a pile picture, cash as a handful of notes. Frame and outer glow in the pastel rarity colour.

**Beat 8. What it is** (`details`, `:311-323`). Rarity word plus "8 of 100" / "New" / "Doubled", the name in title type, one line saying what it does (`RewardFacts`, `Design/RewardThumb.swift:698-717`). Then:
- wearable: "Use now" (`RewardUseBar`), which applies it and shows a green capsule note for 1.8 s (`RewardThumb.swift:677-685`);
- artifact or card: "Sell for X" and "Auction" (`PieceActions`, `BoxView.swift:506-574`). A sale replaces the buttons with the text "Sold for X. The cash is in your account." and a success haptic (`:498`, `:516`);
- gold or cash: a green caption "Added to your gold." with a "Show me" link. No count-up, nothing flies to the gold chip (the chip is behind the popup). `CountingNumber` exists for this and is unused (`StoreFx.swift:114-121`);
- a completed collection: one green caption line (`:317-320`).

**Beat 9. Again or out.** "Done" closes. "Open another (3 in stock)" or "Open another for 120 gold" (`another`, `:462-473`) opens the next box with no confirm, although the first one asked. The new opening replaces `opened`, `.task(id:)` re-runs `play()`, and the full 3.6 to 4.5 s build-up plays again every time. The only fast path is tapping twice per box.

Time from confirm to seeing the item, untouched: about 5.1 s for a common (0.4 entrance + 3.6 + 0.35 + 0.75), about 6.75 s for a legendary.

### A3. Ten boxes (`BoxBatchCard`, `BoxView.swift:641-925`)

1. Popup "You opened 10 boxes", size `.tall`, default entrance (`:93-96`).
2. `shaking` (`:683-693`): one `BoxShake` at the best rarity of the ten, caption "Opening 10 boxes. Tap to skip". Same clip, same length, same haptics as one box. Ten boxes look exactly like one.
3. `cards` (`:698-720`), cross-fade in: a 5 by 2 grid of ten face-down cards, 52 by 73 pt. Each back carries its own rarity colour, so all ten rarities are readable before a single card turns. After the hold for the best rarity the cards flip left to right, one every 230 ms (`startFlips`, `:730-746`), with a success haptic for rare and better and a soft tap for the rest, then the legendary or epic pattern once more at the end. Tapping anywhere turns them all at once (`flipAll`, `:722-728`). No glow, rays, flash or confetti in this state: a legendary in a ten-pull is a 52 pt card and a buzz.
4. Button "See the haul" (disabled until all are turned), 0.2 s fade to `results` (`:765-789`): a summary sentence, a three-column grid of tinted rectangles (34 pt thumb, name, rarity line, "x2"), a detail panel for the picked entry with "Use now" and sell or auction, "Sell all duplicates (n) for X", collection lines as green captions. Footer "Done" / "Open 10 more for 1 200 gold".

### A4. Bundle (`BundleOpenSequence`, `StoreEvents.swift:76-177`)

Gold confirm popup, success haptic, 0.45 s wait (`StorePurchase.afterPopup`), then a popup "Opening your bundle": a stock `ProgressView` and "Opening your first box" (`:107-114`). Then the single-box card embedded with the title "Box 1 of 5" and a compact "Skip to results (4 more)" button under it (`:95-105`). Each next box comes from the card's own "Open another (4 in stock)" footer button. Skip opens the rest in one or more server calls and shows a plain list: "5 boxes opened", rows of 40 pt thumb, name, rarity line (`summary`, `:149-176`). Its footer has two buttons, "Back to the Store" and "Done", that do the same thing (`:175`). Nothing shows the bundle as a stack that gets smaller.

### A5. X-ray variant (regions where paid boxes are closed)

`BoxView` with `xray` (`:47`). "X-ray the box" calls `session.scan` (`:201-206`). There is no scan effect: the buttons disable, then the chest picture snaps from 190 to 120 pt (`:55`, not animated) and a face-up card with its facts appears (`xrayPanel`, `:166-176`). "Buy for 120 gold", confirm, then the result popup titled "Your item" with `known: true`: no build-up, the card arrives face down and turns after 0.5 s (`:338-345`, `:371`). Footer "Scan the next box".

### A6. Reduce Motion and Low Power

- Reduce Motion: no build-up; the card cross-fades over 0.4 s after the hold (`:346-352`, `LootReveal.swift:429-434`). No flash, no confetti.
- Low Power only: `play()` still waits the full 3.6 to 4.5 s with haptics while `BoxShake` shows a still chest under a slowly brightening glow at 20 fps (`LootReveal.swift:141-165`). A long wait on a still picture. The root also disables every animation in Low Power (see the popups-navigation map), so the flip snaps.

### A7. What is missing from the set piece

- Sound, entirely.
- A stage: it plays in a popup of at most 400 pt of body (`room`, `:270`) with chrome on both sides.
- Continuity: screen chest to popup chest, chest to card, card to wardrobe or cabinet, gold to the gold chip. Each is a cut.
- A hidden rarity: build-up length, shake strength, spark count and the card back all show it early.
- A haptic at the two peaks (lid burst, face showing).
- A fast repeat mode, and any difference between one box and ten.
- An error state and a waiting state for the server call.
- Refresh rate: the timeline is capped at 60 fps (`minimumInterval: 1/60`, `LootReveal.swift:144`).

---

## B. Profile

### B1. ProfileView
`Features/Profile/ProfileView.swift:8` - screen (phone app "Profile").

- **Reach:** the avatar button on Home (`HomeProfileButton`, `HomeProfileControls.swift:13`) calls `store.openProfile()`, which pushes `.app(.profile)` (`Features/Phone/PhoneAppScreen.swift:106`). No launch splash for this app.
- **Does there:** looks at the card, renames, opens Customise, the level ladder, trophies, the cabinet, friends, groups; sets privacy; links an account.
- **Looks:** one long scroll (`PhonePageScroll`, `:23`). Top: `PlayerCard`. Under it a full-width "Customise" button, then a caption "340 XP to level 8 ›" over a 3 pt, 160 pt wide progress line (`:55-67`). Sign-in text and buttons (`codeSection`, `:170-189`). `InviteAcceptCard`. "Trophies" caps label with "See all" and a sideways strip of up to 12 glass tiles, 48 pt round thumb and name (`:72-103`). "Collection" caps label, a 3-column grid of the first six pieces, "12 more in See all" (`:106-128`). "Friends": up to five rows with hairlines (`:141-168`). "Player groups": one `CardRow`. "Who can see my profile" with a stock `Menu` (`:197-209`).
- **Motion and feedback:** one `Haptics.tap` on the level line (`:55`). No animation, no transition, no sound. The XP line does not animate when it changes.
- **States:** no engine: a blank screen under the header (`:22`). Empty trophies and empty collection: a sentence of caption text (`:83`, `:117`). No friends: "No friends yet. Add one." Offline: caption. Name taken: red caption (`:48-51`). No loading state for the friends fetch; the list pops in.
- **Web-page tells:** a settings-style stack of labelled sections with "See all" links; the level, the single progression number the game has, is a caption and a hairline; privacy is a system menu; sign-in buttons sit between the card and the trophies.
- **Signature moment:** the card is dealt onto the desk from the Home avatar and the level seal is pressed into it with a thud while net worth counts up.
- **Performance:** `PlayerCardData.mine` runs in `body` and reads `e.netWorth.total` and filters companies (`OwnPlayerCard.swift:18-26`); `TrophyList.unlocked` filters and sorts every trophy in `body` (`TrophyShowcase.swift:7-9`). Both re-run on every `GameStore` publish because the view observes the store. The trophy strip is a non-lazy `HStack` (12 at most, fine).
- **Effort:** M.

### B2. PlayerCard
`Design/PlayerCard.swift:74` - component. Used on Profile (`ProfileView.swift:47`), Customise (`CustomiseView.swift:83`), other players (`Features/Online/PlayerProfileView.swift:100`).

- **Looks:** a rounded card with a 1 pt line. Top 176 pt is picture only: the half-body avatar, 150 pt wide, standing on a 1.5 pt white ledge line (`AvatarPortrait`, `AvatarView.swift:125-143`). The backdrop fills the whole card: a 4:3 picture (`BackdropFill`), a profile card's gradient (`CardFace`), or a default grey-blue gradient (`:109-117`). A scrim darkens the lower 58% (`:120-126`). Text on the scrim: name in title type, flair art 28 pt, Hall of Fame mark, creator or beta badge, Supporter pill; "Rank · Level 7"; three small translucent figure tiles: Net worth, Companies, Weeks played (`:212-227`).
- **Edit mode** (`onPart` set): backdrop, avatar and flair are tap targets and empty slots show a dashed "+ Backdrop" / "+ Flair" chip (`AddChip`, `:231-252`).
- **Motion and feedback:** `Haptics.tap` on part taps (`:94`, `:144`, `:200`, `:236`). Nothing else. The avatar does not move, the backdrop does not move, no shine, no tilt.
- **Broken:** an animated profile card is drawn with `live: false` (`:113`), so the rarest thing a card pack can give never animates on the card it is made for. It animates only in the reward preview (`RewardThumb.swift:380`) and on company cards.
- **States:** private profile note (`:162-163`); no backdrop default gradient. `badgeIcons` and `badgeTexts` are carried in the data and never drawn (`:21-23`).
- **Web-page tells:** it is a profile header: photo, name, three stats. Nothing says "issued by the game".
- **Signature moment:** a foil band that slides across the card as the phone tilts, stronger on rarer backdrops and cards, with the name embossed.
- **Performance:** `BackdropFill` wraps a `GeometryReader` and a full-size 1600 by 1200 picture (`CabinetView.swift:237-258`); the avatar is five or six stacked full-canvas PNG layers (see C2).
- **Effort:** M.

### B3. CustomiseView (wardrobe)
`Features/Profile/CustomiseView.swift:7` - screen.

- **Reach:** Profile "Customise" (`ProfileView.swift:52`); "Show me" on a wearable prize (`BoxView.swift:102`); `store.push(.customise)` (`CompanyRouteDestinations.swift:44`).
- **Does there:** picks a part (Character, Backdrop, Flair), then an item. Owned items are worn at once; locked items are "tried on" and shown on the card with a note saying where to get them.
- **Looks:** the live `PlayerCard` at the top of a plain `ScrollView`. Under it either an overview (label "What do you want to change?" and three text tiles with a status line, `:117-144`) or, after choosing a part: a row of three capsule chips (`:160-177`), a caption hint with a "Stop trying" link (`:179-190`), then a grid. Character adds a Face / Hair / Outfit segmented pill and the pickers (C1). Backdrop and Flair are adaptive grids of `LookTile` (`:338-370`): 48 pt art, name, "Equipped" in green or the source text; locked art is grey at 45% with a small lock.
- **Motion and feedback:** tapping a card part scrolls to the chips with a default `withAnimation` (`:85`). `Haptics.choose` on part and locked tiles, `Haptics.success` on equip (`:129`, `:165`, `:265`, `:270`, `:289`, `:304`). The look on the card swaps in one frame: no cross-fade, no dressing motion. Chips and grids swap with no transition.
- **The core problem:** the card is the only preview and it scrolls away. After picking a part the view scrolls so the chips are centred (`:85`), which pushes the card up; in the outfit grid it is off screen while the player chooses. There is no pinned preview.
- **States:** locked = grey with lock and a source note. Empty slot = "Empty. Tap to add one." No loading. No "new" marker on items just won. Nothing leads from a locked item to where it is sold.
- **Web-page tells:** chips plus a grid of thumbnails with captions is a product filter page; trying on has no stage; equipping is a border colour change.
- **Signature moment:** a tailor's mirror: the card stays pinned, and a picked outfit is pulled on in a quick change (old garment drops, new one slides up from the collar) while locked ones carry a swinging price tag.
- **Performance:** `rewards(kind)` concatenates and filters the whole season and gold catalogue in `body` (`:237-242`); `CustomiseView.how` is a linear scan per locked tile (`:314-329`); see C1 for the pickers.
- **Effort:** L.

### B4. Username change
`Features/Profile/UsernameChange.swift:4` (modifier) and `RenameCard`, `Features/Profile/RenameCard.swift:3` - popup flow.

- **Reach:** tap the name on your own card (`NameTapLabel`, `RenameCard.swift:37-56`; `PlayerCard.swift:189-193`).
- **Looks:** popup "Username": one text field on an inset rectangle, focused on appear, a status line, a note ("3 to 16 letters... Changing costs 50 gold..."), one full-width button "Save" or "Change · 50 gold".
- **Flow:** submit closes the popup; for a paid change it waits 0.45 s and opens the gold confirm popup; short of gold opens `ShortOfGoldCard`; on success `Haptics.success()` and the name on the card changes with nothing else shown (`:54-66`).
- **Motion and feedback:** tap haptic on submit (`RenameCard.swift:28`), success haptic at the end. No animation.
- **Likely bug (by code reading):** the name is claimed on the server before the gold is charged (`:55-63`). If the charge then fails, the online name has changed, the local name has not, and nothing was paid.
- **States:** taken, invalid and unreachable each raise a notice popup (`:58-60`).
- **Web-page tells:** a text input with validation text and a submit button.
- **Signature moment:** the new name is engraved onto the card's nameplate letter by letter and the old one is struck through.
- **Effort:** S.

### B5. TrophyShowcase
`Features/Profile/TrophyShowcase.swift:18` - screen.

- **Reach:** Profile, Trophies, "See all" (`ProfileView.swift:78`).
- **Looks:** two-column grid per trophy group, each cell a glass card: 72 pt round thumbnail, name, three lines of text, the date won (`plinth`, `:63-76`). A "Business awards" section in the same cells (`:78-96`).
- **Motion and feedback:** none of either kind.
- **States:** empty: the shared `EmptyState` with "Nothing in the showroom yet" (`:28-33`), the only proper empty state in the slice. Locked trophies are not shown at all, so there is nothing to aim for and no count.
- **Web-page tells:** the copy says "showroom" and the function is called `plinth`, but it is a two-column card grid.
- **Signature moment:** a lit trophy cabinet with shelves, unearned trophies as dust outlines, and the newest one rising on its plinth under a spotlight sweep.
- **Performance:** grids are lazy inside a non-lazy `VStack`; `TrophyList.unlocked` and `awards` run in `body`.
- **Effort:** M.

### B6. Home header controls
`Features/Profile/HomeProfileControls.swift` - components, used at `Features/Home/HomeView.swift:77-84`.

- `HomeProfileButton` (`:5`): 36 pt avatar, a gold level capsule on its corner, a 3 pt XP line under it. Tap haptic. Level-up and XP gain do not animate.
- `HomeGoldChip` (`:35`): capsule with a flat 10 pt gold dot (not the `StoreCoin`), the gold total and a plus. Tap haptic, opens the Store. The number swaps with no roll.
- `HomeRoundButton` (`:62`): 40 pt glass circle with a glyph and a red count bubble.
- **Signature moment:** coins arc into the gold chip, it bumps and the number rolls; on level-up the XP ring closes and the level badge flips to the new number.
- **Effort:** S.

### B7. Badges
`ProfileBadgeMark` / `ProfileBadgeRow`, `Design/ProfileBadges.swift:30,59`; `SupporterMark`, `Features/Store/StoreLook.swift:399` - components beside the name.

- 22 pt creator and beta marks (art exists: `badge.creator.png`, `badge.beta.png`), a pink "Supporter" pill with a heart. Static. No tap, no explanation of what a badge is.
- **Signature moment:** a badge is pressed onto the card like a wax seal the first time it is shown.
- **Effort:** S.

---

## C. Cosmetics and avatar

### C1. Avatar pickers
`AvatarFacePicker`, `AvatarHairPicker`, `AvatarOutfitPicker`, `AvatarPickTile` - `Features/Cosmetics/AvatarPickers.swift:71,127,173,4` - tab content inside Customise.

- **Looks:** Face: a row of six skin-colour dots, then the four faces of that tone as 56 pt round heads. Hair: grid of heads with each style, then eight colour dots. Outfit: grid of 66 pt half-body crops. Tile = art, name, source note when locked; selected = accent wash and a 1 pt accent border.
- **Motion and feedback:** `Haptics.choose` on every pick (`:92`, `:108`, `:142`, `:153`, `:185`). No animation.
- **States:** locked: grey at 50% with a lock. No empty state needed. No sort or filter beyond "owned first".
- **Web-page tells:** swatches and thumbnails in a grid.
- **Signature moment:** outfits hang on a rail that slides sideways; the picked hanger lifts off its hook and the avatar above is wearing it.
- **Performance:** each picker builds `AvatarOwnership()` and `AvatarParts.shown()` in `body` (`:78-79`, `:134`, `:180`): set unions and a full `CosmeticCatalog.entries()` pass per render. `AvatarOwnership.how` scans the catalogue again for every locked tile (`AvatarLook.swift:233-235`). Each outfit tile draws a full layered avatar.
- **Effort:** M (with B3).

### C2. The avatar itself
`HalfBodyAvatar`, `AvatarPortrait`, `AvatarHead` - `Features/Cosmetics/AvatarView.swift:61,125,147`; `PlayerAvatar` - `Features/Cosmetics/AvatarCatalog.swift:145` - component, on every list row that shows a person.

- **Looks:** photo-style layers stacked in a `ZStack`: outfit back, hair back, body base, face (masked at the collarbone), outfit, hair front (`:77-109`). Art exists for 24 faces, 12 body bases, about 275 outfit files and 35 hair files; vector stand-ins are drawn when a file is missing (`:174-310`). `AvatarHead` renders the stack at 1.6 times the size and clips a circle. `PlayerAvatar` puts the head on the player's backdrop in a rounded square when one is worn and the size is at least 30 pt.
- **Motion:** none. No blink, no breathing, no reaction to being dressed.
- **Legacy:** `PlayerAvatar` still takes `initials` and `icon` and never draws them (`AvatarCatalog.swift:185-198`). `AvatarModel.equip` has no caller. No view constructs `GoldGood.avatar` (`StorePurchase.swift:8`), so the profile-icon shop path is unreachable.
- **Signature moment:** the portrait breathes and blinks, and glances down at an item the moment it is put on.
- **Performance:** five to seven image lookups per avatar per `body` (`:71-82`, `:100`), each through `UIImage(named:)` first and then the file cache (`Design/ItemArt.swift:143-148`). Files are decoded at full size on the main thread on first use and cached at full size (`ItemArt.swift:40-54`), then drawn at 36 pt. A row avatar with a backdrop adds a `GeometryReader` and a 1600 by 1200 picture. Nothing is flattened to one bitmap per look.
- **Effort:** M.

### C3. CosmeticsUI
`Features/Cosmetics/CosmeticsUI.swift` - `CosmeticBadgeView` (`:14`), `AccentRing` (`:30`), `CountUpPercent` (`:49`) have no references anywhere in the app. `CosmeticKeys.theme` is read once (`Features/Home/HomeInsights.swift:10`); `CosmeticKeys.badge` is unused. Dead file apart from one key.

---

## D. Store

### D1. StoreApp
`Features/Store/StoreApp.swift:5` - tab root (Store tab, `Features/Root/CustomTabView.swift:20`) and pushed screen (`PhoneAppScreen.swift:86`, `BoxView.swift:100`, `UsernameChange.swift:24`, `CompanyRename.swift:24`).

- **Does there:** buys gold, plans, the pass, bundles, boxes, money, cosmetics; opens boxes; redeems codes; watches ads for gold.
- **Looks:** header "Store" with the gold chip on the right. One scroll of slanted colour bands, each followed by tiles (`:23-39`), in this order: OFFERS (pass hero, featured bundle hero), LEDGER PLANS (Founder wide, Plus and Pro side by side), BUNDLES, the event name with a timer (three tiles), BOXES, YOUR BOXES (when stock exists), GOLD (packs with App Store prices), MONEY (free ad pack plus packs), CARD PACKS, then a disclosure row "More in the store" hiding the redeem row, TODAY'S SHELF and FREE GOLD. "Restore purchases", Terms, Privacy and a paragraph of gold rules close the page (`:133-144`). A purple "+1 gold" ad pill floats bottom right (`:40-42`).
- **Motion and feedback:** the first three sections fade up 18 pt on a spring with a 70 ms stagger (`storeAppear`, `StoreFx.swift:4-19`; `StoreApp.swift:24-27`). The rest have nothing. "More" toggles under a 0.22 s ease (`:87`) and its rows fade in. Tiles dim on press. Tap haptics on tiles; success haptic when a gold purchase completes (`StorePurchase.swift:71`). No sound.
- **After a purchase:** a bundle starts the opening sequence. A shelf cosmetic or save slot only changes its price bar to "OWNED": no reveal, no try-on (`ask`, `:60-65` handles bundles only). A money pack raises the generic notice "Money added" (`Core/GameStore+MoneyPacks.swift:8`).
- **States:** prices loading: "..." then the price or "Unavailable" at 60% opacity (`StoreFeatured.swift:149-153`). Catalogue error: one caption under the gold packs (`ProPlans.swift:260-262`). Shelf offline: caption. Region without paid boxes: one caption (`:115-117`). No first-visit state: gold, boxes and X-ray are never introduced; `offer.firstpurchase.png` is in the bundle and nothing loads it. No event running: the band still draws with the title "Event boxes" over an empty row (`StoreEvents.swift:11-22`, by code reading).
- **Web-page tells:** eleven bands of the same tile on one page is a catalogue. Nothing is staged as the offer of the day; the gold balance is a chip in the corner that changes silently; legal text and "Restore purchases" share the scroll with the goods.
- **Signature moment:** a roller shutter lifts when the tab opens and the day's hero offer is hit by a shop light, with the till (the gold chip) ringing on every sale.
- **Performance:** `PhonePageScroll` is a plain `VStack` in a `ScrollView` (`Design/ScreenKit.swift:16-17`), so every section is built on open; only grid cells are lazy. Five sections carry `.id(prices)` (`:24-30`) and are torn down and rebuilt whenever `priceVersion` changes. Three `ProPlansView` instances each run `session.load()` and `purchases.loadProducts()` in `.task` (`ProPlans.swift:29`) on top of the screen's own (`:56`): up to four product requests per open. Tile pictures are looked up in `body` (`StoreFeatured.swift:240`, `StoreLook.swift:285-286`) and decoded full size on the main thread on first use. The tab is rebuilt on every tab switch (see the popups-navigation map), so the entrance stagger and all of this repeat.
- **Effort:** L.

### D2. Store kit: StoreBand, StoreTile, StoreHero
`StoreFeatured.swift:6`; `StoreLook.swift:204,267` plus `StoreTileBar` (`:182`), `StorePriceLabel` (`:38`), `StorePriceBar` (`StoreFeatured.swift:114`), `StoreTimer` (`StoreLook.swift:56`), `StoreInsideRow` (`:157`), `StoreTileBack` (`:104`) - components.

- **Looks:** `StoreBand`: white black-italic caps on a slanted colour strip, optional "ENDS IN 5h 12m" and an info button. `StoreTile`: tinted gradient lit from above with a darker diagonal cut, the picture in the upper part, a black fade carrying the caps name, a yellow fact line and small "what is inside" thumbs, then a bar: dark left ("2/3", "SOLD OUT"), yellow right with a coin and the price. A yellow corner tag. `StoreHero`: the same full width with a 2:1 picture and buttons below.
- **Motion and feedback:** none of their own. The sheen and float these were designed with are stubs: `StoreSheen.body` and `StoreFloat.body` return `content` (`StoreFx.swift:21-38`), with the comment "the Store no longer floats or sweeps a sheen, so it stays light on every phone". Still called at `StoreFx.swift:84`, `:173`, `BoxView.swift:55`, `:959`.
- **States:** sold out = dark bar text plus the fact line "Back in 3h 20m" and a dimmed price; the tile does not change shape. Timers tick once a minute.
- **Web-page tells:** every good in the game, a chest, a membership, a wad of cash, a save slot, is the same rectangle with a different PNG.
- **Signature moment:** the yellow price bar is a till key: it sinks with a clunk when pressed and a coin drops from it into the gold chip.
- **Effort:** M.

### D3. Offers: pass, season card, featured bundle
`StoreOffersSection`, `StoreFeatured.swift:157`; `StoreSeasonCard`, `StoreShowcase.swift:23` - section.

- **Looks:** before buying the pass: a pink hero "SEASON 3 BATTLE PASS", "One season. Nothing renews.", inside-row thumbs, two App Store price buttons side by side (bundle, and "+25 tiers" with its price), and a right-aligned caps text link "SEE EVERY REWARD" (`:172-194`). After: a hero with "Level 12/50 · 9 days left", a 10 pt yellow progress capsule drawn with a `GeometryReader` (`StoreShowcase.swift:36-42`) and an "Open pass" bar; a yellow tag "2 rewards ready". The featured bundle is an orange hero with "BEST SAVING" and a timer.
- **Motion and feedback:** tap haptics. The progress bar does not animate. Two price buttons with no explanation of the difference beyond "+25 tiers".
- **Signature moment:** the pass is a season ticket: the progress strip is perforated and a punch clips the next tier with a snap when rewards are ready.
- **Effort:** M.

### D4. Bundles
`StoreBundlesSection`, `StoreFeatured.swift:213` - section. Green tiles "5 CABINET BOXES", "20% off", scene picture or the chest. Whole tile is the button. Sold out disables it. No motion. **Signature moment:** the boxes are stacked on a pallet as real chests, and tapping makes the stack shift and rattle. **Effort:** S.

### D5. Event boxes
`EventBoxesSection`, `EventBoxTile`, `Features/Store/StoreEvents.swift:5,31` - section.

- **Looks:** pink band with the event's name, "ENDS IN 3d 4h" and an info button; three tiles Basic (orange), Premium (purple), Elite (red, yellow ring) all showing the same event chest picture. `EventTier.frame` (`:56-62`) is defined to tell the tiers apart and is never used, so the three tiles differ only by tile colour.
- **Motion and feedback:** tap only. The countdown is minute-resolution text.
- **States:** no event: empty band (see D1).
- **Web-page tells:** a limited-time event looks like any other row.
- **Signature moment:** the three event chests stand on a lit stage in the set's own weather (snow for winter, lanterns for lunar) and the countdown is a split-flap board.
- **Effort:** M.

### D6. Box tiles
`BoxTile`, `StockBoxTile`, `StoreShowcase.swift:55,70` - components. A chest picture on a tile with a gold price, or cyan with "x3" and a yellow "OPEN" bar. Static. A box waiting in stock, a free thing to open, has no pull at all. **Signature moment:** a stocked chest rattles now and then and light leaks from its lid seam. **Effort:** S.

### D7. Gold packs
`ProPlansView(part: .packs)`, `ProPlans.swift:239`; `PackTile`, `StoreShowcase.swift:85`; `StoreAppStoreButton`, `StoreFeatured.swift:126` - section.

- **Looks:** red band "GOLD · FIRST PACK BONUS", the biggest pack wide on top, the rest two per row. Each: pack picture (pouch, purse, chest, hoard, vault), "+1 200", tag "BEST VALUE" / "POPULAR" / "+BONUS", yellow App Store price. A spinner and "Working..." replace the price while buying.
- **Flow:** tap, the game's own confirm popup ("Get the Pouch?" ... "Buy for $4.99", `PurchaseManager.swift:109`), then Apple's payment sheet, then a "Purchase" popup: "Purchase complete", "1 200 gold added to your wallet.", "Paid $4.99.", "Receipt number 2000000123456" and "Done" (`receipt`, `PurchaseManager.swift:290-311`). Two confirmations and a receipt.
- **Motion and feedback:** tap haptic. No haptic call on success in `PurchaseManager` or `PurchaseNoticeCard`. The gold chip changes its number silently behind the popup.
- **Web-page tells:** spending real money is answered with a receipt number.
- **Signature moment:** the bought pouch bursts and its coins pour in an arc into the gold chip while the total rolls up.
- **Effort:** M.

### D8. Plans and the plan sheet
`ProPlansView(part: .offers)` and `sheet(_:)`, `ProPlans.swift:33,133` - section and popup.

- **Looks:** Founder wide with a ring, Plus and Pro below; picture tiles with "TRY FREE · $29.99/YR" or the price, or a green "OWNED" / "ACTIVE" tag. The sheet: a 2.2:1 picture, one paragraph, option rows (title, accent note, an accent capsule `PurchaseButton`), the renewal paragraph and Terms / Privacy links.
- **Motion and feedback:** tap haptic. Nothing else. Owning a plan changes a tag.
- **Web-page tells:** a pricing table in a modal.
- **Signature moment:** a metal membership card that flips to show the perks engraved on its back, the Founder's with a stamped serial.
- **Effort:** M.

### D9. Money
`StoreMoneySection`, `MoneyPackTile`, `FreeMoneyTile`, `StoreFeatured.swift:321,340,364` - section.

- **Looks:** green three-column tiles with a cash picture, the amount in game currency, a "+15%" tag, daily counter "2/3", gold price. The free tile is cyan with "WATCH AD" and a yellow "FREE" bar. With no game open every tile is dimmed to 55% and says "Open a game".
- **Flow:** confirm popup, then the generic notice "Money added / +12 000 kr is in your personal account." (`GameStore+MoneyPacks.swift:8`).
- **Motion and feedback:** success haptic (`StorePurchase.swift:71`, `StoreFeatured.swift:398`). Cash, the thing the whole game counts, arrives as a sentence.
- **Signature moment:** a note counter riffles the bundle, the total ticks up, and a bank slip stamps "PAID IN" on the personal account.
- **Effort:** M.

### D10. More: redeem row, daily shelf, free gold
`moreRow`, `StoreApp.swift:84`; `RedeemGiftRow`, `StoreRedeem.swift:111`; `StoreShelfSection` / `ShelfTile`, `StoreFeatured.swift:258,295`; `StoreFreeGoldSection`, `:405`; `StoreDetailCard`, `StoreLook.swift:365` - sections.

- **Looks:** a headline row with a chevron. Inside: a dark strip "Redeem code" with a system `PasteButton`; TODAY'S SHELF: three cosmetics on rarity-coloured tiles (common blue, rare cyan, epic purple, legendary orange, a third rarity palette) with a midnight timer, then a violet "Save slots" link row; FREE GOLD hero with the Supporter pill and "Ads watched 12/50".
- **Motion and feedback:** the 0.22 s toggle. Tap haptics. The shelf does not mark the change of day.
- **States:** shelf empty offline: a caption. Owned: "OWNED".
- **Hidden by default:** the daily shelf, the one thing that changes every day, is behind a collapsed row.
- **Signature moment:** at midnight the shelf restocks: the three items flip over on their pegs to tomorrow's.
- **Effort:** S.

### D11. RedeemCodeCard
`Features/Store/StoreRedeem.swift:6` - popup.

- **Looks:** a sentence, a monospaced text field with the placeholder "LEDGER-XXXX-XXXX-XXXX", a system paste button, a yellow "Redeem" bar with a spinner while working, a result line in green or red (eleven different messages, `:69-84`), a link to Apple's own offer-code sheet.
- **Motion and feedback:** success or warning haptic (`:96`, `:100`, `:104`). A gift closes this popup and opens the shared reward popup titled "Gift received" (`StoreApp.swift:52`).
- **Web-page tells:** a coupon field.
- **Signature moment:** the code is a paper voucher whose four blocks fill as you type; redeeming stamps it and tears it off along a perforation.
- **Effort:** S.

### D12. StoreShelfView (save slots)
`Features/Store/StoreShelfView.swift:5` - screen, from the "Save slots" row.

- **Looks:** one violet band and a two-column grid of slot tiles ("+1 saved game", price, or "OWNED", or "BUY THE ONE BEFORE"), then a text link "Open your saved careers". A whole screen for three or four tiles.
- **Motion and feedback:** none; the slot buttons have no haptic (`:49`).
- **Signature moment:** save slots are deposit-box drawers; buying one slides a new drawer into the wall and turns its key.
- **Effort:** S.

### D13. StoreGoldChip
`Features/Store/StoreShowcase.swift:4` - component in the Store header. Coin disc, the number (or "Unlimited"), yellow outline. Not a button here, unlike the Home chip. The number swaps with no roll, no bump, no coin landing. **Signature moment:** the counter rolls digit by digit and the chip bulges as coins land in it. **Effort:** S.

### D14. AdGoldBubble
`Features/Store/AdGoldBubble.swift:6` - overlay on Home (`Features/Companies/CompaniesView.swift:40`) and Store.

- **Looks:** a purple capsule: play glyph, "+1", coin. Other states: spinner; "+2" and coin for two seconds after a paid ad; hourglass and "4:32"; moon and "Tomorrow". Dimmed when not ready.
- **Motion and feedback:** tap and success haptics (`:96`, `:104`). `.transition(.opacity)` on appear and disappear (`:33`) with no animation driving it, so it likely pops (by code reading). States swap in one frame.
- **Performance:** a one-second `TimelineView` runs whenever it is visible, including when no countdown is showing (`:30`).
- **Signature moment:** after the ad a coin flips out of the bubble and arcs into the gold chip.
- **Effort:** S.

### D15. Gold purchase confirm
`StorePurchase.ask`, `Features/Store/StorePurchase.swift:60` - flow step; a `PendingAction` shown through `confirmAction`.

- **Looks:** the generic confirm card: icon in a ring, title "Buy 5 Cabinet Boxes?", one long sentence starting "If you buy this, ..." ending "You pay 480 gold.", "Buy" and cancel.
- **Feedback:** success haptic once the purchase returns (`:71`).
- **Web-page tells:** a legal sentence where a price tag should be. The price is the last clause of a paragraph.
- **Signature moment:** the till prints a short receipt: the item, the price in coins, your balance after, and "PAID" stamped when you confirm.
- **Effort:** M.

### D16. ShortOfGoldCard
`Features/Store/BoxView.swift:927` - popup, raised from five places.

- **Looks:** "You need 40 gold more. You have 80 gold available.", caps label "Value deals", two or three pack rows on gold-tinted cards (44 pt pack picture, name, "Best value" tag, "1 200 gold, covers it", an accent capsule price button), a caption, footer "Not now" / "See all packs".
- **Broken on the Store itself:** there "See all packs" only closes the popup (`StoreApp.swift:46`); the page does not scroll to the packs.
- **Motion and feedback:** none. `storeSheen` on the best pack is a stub.
- **Signature moment:** the till drawer opens with the missing coins as empty slots, and the suggested pack fills them.
- **Effort:** S.

### D17. Purchase plumbing
`PurchaseButton`, `PurchaseNoticeCard`, `PurchaseHost`, `Features/Store/PurchaseUI.swift:4,49,113`; `PurchaseManager`, `Core/Purchases/PurchaseManager.swift:18` - components and flow.

- `PurchaseButton`: an accent capsule, a third price-button style beside the yellow bar and the plain primary button.
- `PurchaseNoticeCard`: title text in the tone colour, lines of body text, optional "Retry payment" and "No thanks", or "Done". After a first paid purchase on an unlinked account it appends a paragraph and the sign-in buttons inside the same card (`:80-93`).
- Outcomes covered: pending approval, cancelled (silent), failed with retry, wrong account, delivery delayed, restored, nothing to restore.
- **Feedback:** no haptic call in either file.
- **Signature moment:** a "PAID" stamp lands on a receipt that tears off and drops into the wallet as coins.
- **Effort:** M.

---

## E. Loot surfaces (records; the flow itself is section A)

### E1. BoxView
`Features/Store/BoxView.swift:28` - screen. Reach, layout and states are in A2 beat 0 to 2 and A5.
- **Missing states:** waiting on the server; failure on a normal box; "no boxes" for a free box is a disabled button with a caption.
- **Web-page tells:** a product page: picture, description, price, two buy buttons.
- **Signature moment:** the chest sits on the counter under a lamp; drag it to shake it and hear what is inside, and the button is its latch.
- **Performance:** light. Three `navigationDestination(isPresented:)` and five `centerSheet` attachments on one view.
- **Effort:** M.

### E2. BoxShake (the opening)
`Features/Store/LootReveal.swift:133` with `LootGas` (`:245`), `LootSparks` (`:331`), `LootPulse` (`:88`), `LootTiming` (`:6`), `LootHaptics` (`:48`) - overlay inside the result popups.
- **Signature moment:** the lid seam is the tell: light the colour of the prize leaks only through the crack, the latch strains, and the lid blows clean off past the edge of the screen, in sync with sound.
- **Performance:** a 60 fps `TimelineView` redrawing two gas canvases (24 radial-gradient ellipses), a spark canvas, two full-size radial gradients, and an `AVPlayerLayer` with a per-frame Core Image composition, a screen-blend compositing filter and a radial mask. `GeometryReader` at the root. The player is created cold with no preload. Capped at 60 fps.
- **Effort:** L.

### E3. BoxResultCard
`Features/Store/BoxView.swift:240` - popup (also embedded in the bundle sequence).
- **Signature moment:** the prize is lifted out of the open chest on a velvet tray, not swapped in as a card, and an appraiser's tag prints its number and market value.
- **Performance:** `LootMist` keeps a 30 fps canvas running behind the prize for as long as the popup is open; `HaulEntry.group([r])` runs in the stage body on every layout pass (`:419`); the stage is a `GeometryReader` whose height changes as text appears.
- **Effort:** L.

### E4. LootFlipCard
`Features/Store/LootReveal.swift:420` (`FlipFaces` `:360`, back `:382`, front `:400`) - component.
- Back: dark gradient, rarity-coloured border, SF Symbol question mark. Front: the prize in a rarity gradient frame with a glow.
- **Signature moment:** a neutral foil back that hides the rarity; the rarity colour escapes round the edge only at the half turn, and the card lands with weight.
- **Effort:** M.

### E5. BoxBatchCard
`Features/Store/BoxView.swift:641` - popup. See A3.
- **Signature moment:** ten crates come off a delivery pallet and pop in a run, the best one held back for last under a drum roll, and the haul is laid out on the counter.
- **Performance:** ten `RewardStage` views in the grid, each possibly a layered avatar plus a backdrop `GeometryReader` at 52 pt (`:706`); `HaulEntry.group` over all results in `body` (`:699`, `:767`).
- **Effort:** L.

### E6. BundleOpenSequence
`Features/Store/StoreEvents.swift:76` - popup. See A4.
- **Layout risk (by code reading):** the embedded `BoxResultCard` sizes itself to the popup's spare height (`room`, `BoxView.swift:270`) and the wrapper adds a Skip button below it.
- **Signature moment:** the bought stack of chests stands beside the stage and loses one each time, with the count on the pallet.
- **Effort:** M.

### E7. Odds and rules
`LootBoxInfoSheet` / `LootBoxInfoContent`, `Features/Store/BoxInfo.swift:18,30`; `BoxOddsTable`, `Features/Store/StoreParts.swift:91`; `LootInfoButton`, `BoxInfo.swift:4` - popup.
- **Looks:** caps label, four rarity rows with a percentage to two decimals, "Every prize" rows, two paragraphs, a thumb grid "Only in this box", the pity line, then eleven paragraphs of rules (`:35-47`) in caption type.
- **Motion and feedback:** tap haptic on the button; inside the result cards the swap is a 0.2 s ease (`BoxView.swift:277`, `:302`).
- **Three different info buttons** lead here: `LootInfoButton`, `StoreBand`'s and `StoreHero`'s.
- **Signature moment:** the odds are an engraved brass plate riveted to the chest, with each rarity as a weight on a balance.
- **Effort:** S.

### E8. PieceActions
`Features/Store/BoxView.swift:506` - component (result cards, haul panel, artifact popup).
- "Sell for X" (primary for an artifact, secondary for a card) and "Auction", or a passive "Auctions closed" / "Auction at level 12", or a lock note for bound pieces, or "Open a game to sell it for cash." After acting: one green sentence.
- **Feedback:** tap on Auction (`:561`), success on sale (`:498`). The Sell button itself has no tap haptic.
- **Signature moment:** the pawnbroker counts notes onto the counter and the piece slides away under his hand.
- **Effort:** S.

### E9. RewardRevealCard and the reward kit
`RewardRevealCard`, `Design/RewardThumb.swift:720`; `RewardStage` (`:329`), `RewardFacts` (`:698`), `RewardUseBar` (`:509`), `RewardThumb` (`:275`), `RewardPicture` (`:183`), `RewardChip` (`:312`) - shared popup (attached once at `Features/Root/RootView.swift:35`) and components.

- **Reach:** tapping any reward thumbnail anywhere (preview); claims: collection reward (`CollectionCards.swift:54`), gift code (`StoreApp.swift:52`), pass and level rewards from other slices.
- **Looks:** with several rewards, a sideways strip of 48 pt thumbs to step through; one reward shown big, 236 by 200, over a soft radial glow (worn on your avatar, behind it, on a company card, or the plain picture); rarity, name, one line; an optional note; "Use now", "In use", or where it went with "Show me".
- **Motion and feedback:** `.detail` entrance (slides from the right). Stepping swaps with no animation (`.id(at)`, `:749`). `Haptics.tap` on the thumb, `Haptics.choose` on a step, `Haptics.success` plus a green capsule note for 1.8 s on use (`:677-685`). No flash, no confetti, no difference between a preview and a claim: winning something and looking at something are the same popup.
- **States:** locked reason line; "Start a company to use it."; queueing of several claims (`:415-449`).
- **Web-page tells:** a product quick-view.
- **Signature moment:** a claim arrives as a courier parcel stamped with where it came from (Season, Level, Gift) that tears open; a preview stays plain.
- **Performance:** `RewardUse.of` builds `AvatarOwnership()` in `body` (`:477`); `RewardPicture` looks up catalogue images in `body`.
- **Effort:** M.

---

## F. Cabinet and auctions

### F1. CabinetView
`Features/Store/CabinetView.swift:5` - screen, titled "Artifacts".

- **Reach:** Profile, Collection, "See all" (`ProfileView.swift:112`); "Show me" on a piece (`BoxView.swift:101`); `store.push(.cabinet)`.
- **Looks:** label "In storage" and a dark brown panel with a 2 pt brown border holding rows of three pieces, each row standing on an 8 pt wood-gradient plank (`shelf`, `:49-58`). A piece is its 64 pt picture or an 84 pt card thumb with a rarity-coloured glow and a two-line name. Below, "Collections": a flat inset card per collection (F3).
- **Motion and feedback:** tap haptic on a piece (`:64`). Nothing else. A piece just won is not marked.
- **States:** empty: a sentence, with no shelf drawn (`:34-36`). No count of how many pieces exist to find; no empty places on the shelves.
- **Web-page tells:** the one skeuomorphic thing in the slice is three hex colours; the wood stops at the collections; items have no numbers on show, though every piece is numbered.
- **Signature moment:** a glass-fronted cabinet: pieces sit on shelves with brass number plates, missing ones are dust rings, and a new piece is set down under a spotlight.
- **Performance:** the shelves are a non-lazy `VStack` over every owned piece (`:38-40`); collections are a non-lazy `VStack` (`:22-24`); `cabinet.sorted` and the row chunking run in `body`.
- **Effort:** L.

### F2. ArtifactDetailCard
`Features/Store/CabinetView.swift:85` - popup, from the cabinet and from the Profile grid.

- **Looks:** picture left (96 pt, or a 110 pt card thumb), rarity word, "8 of 100", "First owner" in gold; a note; a primary button ("Show on your profile", "Set as profile active" or "Use for a company"); "Gift to a friend"; Sell and Auction. Gift and company modes replace the body with a list of `ChoiceCard` rows and a "Back" text button, with no transition.
- **Broken:** "Show on your profile" toggles `ProfileLocal.showcase` (`:154-161`), a list that no view reads. The button changes its own label and nothing else in the game.
- **Feedback:** `Haptics.success` on set-active (fired on tap, before the equip is confirmed, `:139`), `Haptics.choose` / `warning` on showcase, success on company apply.
- **States:** no friends: a caption. Gift failure: red text.
- **Signature moment:** the piece lifts off its shelf onto a turntable you can spin with a finger, with its serial and first owner on an engraved plaque.
- **Effort:** M.

### F3. CollectionCard
`Features/Store/CollectionCards.swift:6` - component.

- **Looks:** a 2:1 picture (art exists for five collections), name and "2 of 5", a blurb, a row of 44 pt thumbs greyed when not owned, a stock `ProgressView` bar, the reward thumb with "Reward" over its name, then "Claimed" or a full-width "Claim reward".
- **Motion and feedback:** `Haptics.success` on claim, then the shared reward popup (`:54`). Completion itself has no moment: when the last piece arrives the counter turns green.
- **Signature moment:** the pieces sit in cut-outs on a velvet board; the last one snaps in, the frame turns gold and the reward drawer slides out.
- **Effort:** M.

### F4. PieceGrid
`Features/Store/PieceGrid.swift:5` - component (Profile preview, auction "Put something up"). Three columns of inset rounded tiles with art and a name. A fourth design for the same object (cabinet crate, haul tile, `LookTile`, `AvatarPickTile` are the others). Tap haptic only. **Effort:** S.

### F5. Card and backdrop art
`CardFace` (`CabinetView.swift:382`), `CardMotion` (`:326`), `CardThumb` (`:413`), `CompanyCardView` (`:434`), `BackdropFill` (`:232`) - components.

- A card is a diagonal gradient of its colours with a white rim that brightens with rarity. Animated cards add one of four drawn layers at 20 fps: a slanted sheen crossing every 5 s, two drifting colour blobs, a breathing glow, or two blurred "aurora" ellipses (`:345-379`). `CardThumb` is always a still with an SF Symbol logo and a sparkle mark for animated ones.
- `BackdropFill` would play a looping clip over large backdrops (`:241-243`), but the bundle has no `.anim.mp4` file, so it never does.
- `LookBackdrop` (`:285`) has no references.
- **Web-page tells:** the rarest collectable is a CSS-style gradient.
- **Signature moment:** a pressed foil card with an embossed serial number that catches light as the phone tilts.
- **Performance:** `CardMotion` is a `GeometryReader` plus a 20 fps timeline, and the aurora uses `.blur(radius: 22)` with additive blending; `BackdropFill` is a `GeometryReader` used down to 30 pt avatars.
- **Effort:** M.

### F6. AuctionsApp
`Features/Store/AuctionsApp.swift:6` with `LiveAuctionsList` (`:211`), `AuctionTile` (`:167`), `MyAuctionsList` (`:251`), `AuctionRow` (`:145`) - screen with two tabs.

- **Reach:** the Auctions phone app behind a level gate (`PhoneAppScreen.swift:88`); listing from a prize jumps here with the listing sheet open (`:45`).
- **Looks:** a cash line ("Cash available 48 000 kr", "6 000 kr held in bids"), a Live / Mine pill, two pages that swipe. Live: "7 live, ending soonest first" with a stock `Menu` for rarity, then large cards: a 230 pt inset panel with the piece centred, a "LIVE" pill with a red dot, a time pill, the name, rarity, "You lead" / "Outbid", "Current bid" in title type and the bid count. Mine: grouped lists "You lead", "Outbid", "You are selling", "Ended" with footers, a "Recently" list of note strings with "Clear", and a grid of what you can sell.
- **Motion and feedback:** tap haptic on a tile. Time and prices re-render each second with no transition. Being outbid changes a word from green to red. Winning adds a string to "Recently".
- **States:** region hidden: one sentence on a blank page (`:19-21`). Loading: `OnlineWaiting`. Empty: sentences. Level lock: the shared guard.
- **Web-page tells:** it is a marketplace listing page. No room, no auctioneer, no lot numbers, no sense that a clock is running out.
- **Signature moment:** an auction room: each lot on an easel with a paddle count, and in the last ten seconds the clock goes red and a gavel hangs over the lot.
- **Performance:** the whole list is inside a one-second `TimelineView` that re-filters and re-sorts every auction and rebuilds every tile each second (`:223-247`; Mine runs four filters and a sort, `:259-266`). `AuctionHero` puts a `GeometryReader` in every tile (`:128`). The screen polls the server every 2 s for as long as it is open (`:46-49`). `cabinet.sorted.filter` runs each second in `sellable` (`:283`).
- **Effort:** L.

### F7. AuctionPopup
`Features/Store/AuctionsApp.swift:319` - popup.

- **Looks:** built from the property-listing kit: `ListingHero` 240 pt with the seller's name, a gavel glyph, a photo counter "1/1" that means nothing here (`:348`), a share button, "LIVE" or "ENDED"; title and rarity capsule; note; a two-column stat block (current bid with the last raise in green, time left as a countdown); reserve and buy-now captions; "Bidders": the last five bids with avatars, a crown on the leader, amount and "3m ago"; a "Starting price" panel; then minus, a number field, plus, and two caption lines. Footer "Close" or "Buy now", and "Bid 12 500 kr".
- **Motion and feedback:** the bidder list has `.animation(.default, value: a.bids.count)` (`:418`), the only animation in the auctions. `Haptics.tap` on the steppers, `Haptics.success` on a placed bid, a bought-now and a listing (`:457`, `:487`, `:549`). Placing a bid has no visual answer beyond the list updating on the next poll. Being outbid while the popup is open: the green "You lead" sentence is replaced by the bid controls. Winning: "Status: Sold for X".
- **States:** gone: "This auction is no longer listed." Problems: red body text.
- **Web-page tells:** a bid form under a listing.
- **Signature moment:** your paddle goes up, the price board flips to the new figure like a split-flap display, and a win ends with the gavel and a "SOLD" stamp across the lot.
- **Performance:** the whole page, text field included, sits in a one-second `TimelineView` (`:331-333`).
- **Effort:** L.

### F8. ListingCard
`Features/Store/AuctionsApp.swift:498` - popup.

- **Looks:** the piece as a list row, a caption with market value and the cap, "Start price" with a right-aligned number field, a stock `Toggle` "Set a reserve" (reveals a field), a stock `Toggle` "Set a buy-now price" (reveals a field), "Length" with a segmented choice, a hairline, a paragraph of proceeds, preview lines, problems in red. Footer "Cancel" / "Put it up for 6 hours".
- **Motion and feedback:** success haptic on listing. Fields appear with no transition. The piece does not go anywhere on screen when listed.
- **Web-page tells:** a form with toggles.
- **Signature moment:** a lot ticket is written out and tied to the piece, which is carried off to the block with its lot number.
- **Effort:** M.

---

## G. Cross-cutting

### G1. Patterns repeated across these files

1. **Everything is a `centerSheet`.** More than twenty attachments in the slice. The box opening, the ten-pull, the bundle run, a rename, a bid, a listing, the odds and a receipt are all the same card.
2. **Success is a sentence.** "Sold for X. The cash is in your account." (`BoxView.swift:516`), "Up for auction..." (`:517`), "Collection complete: ..." (`:318`, `:780`), "Gift received." (`StoreRedeem.swift:74`), "Purchase complete" with a receipt number (`PurchaseManager.swift:309-310`), "Money added" (`GameStore+MoneyPacks.swift:8`).
3. **Money never moves.** Gold and cash change in three chips (`StoreGoldChip`, `HomeGoldChip`, the auctions cash line) and none animates. `CountingNumber` (`StoreFx.swift:114`) is unused.
4. **No sound** in any file of the slice.
5. **Haptics are five stock calls** (`tap`, `choose`, `success`, `warning`, `countDone`; `Design/Haptics.swift`). Missing where they matter most: the "Open box" buttons (`BoxView.swift:65`, `:69`, `:188`, `:193`), the lid burst and the card face, App Store purchase success, the save-slot tiles, the Sell button.
6. **Work in `body`:** catalogue scans (`CustomiseView.swift:237-242`, `AvatarPickers.swift:78-80`, `AvatarLook.swift:233-235`, `RewardThumb.swift:477`), whole-game reads (`OwnPlayerCard.swift:18-26`, `TrophyShowcase.swift:7-9`), result grouping (`BoxView.swift:419`, `:699`, `:767`), image lookups (`StoreLook.swift:285`, `AvatarView.swift:71-82`).
7. **Images:** every dropped picture is read and decoded at full size on the main thread the first time it is drawn and cached at full size (`Design/ItemArt.swift:40-54`). The art folder is 144 MB over 1 370 files. A first visit to the Store, the wardrobe or the cabinet decodes dozens of them in one go. Small avatars are drawn from full-canvas layers.
8. **One-second timelines around whole lists** (`AuctionsApp.swift:223`, `:259`, `:331`; `AdGoldBubble.swift:30`).
9. **Non-lazy pages:** `PhonePageScroll` builds everything (Store, Profile, Cabinet, Auctions pages).

### G2. Shared components this slice leans on

`appScreen` header and `PhonePageScroll` (`Design/NewLook.swift`, `Design/PhoneKit.swift:157`); `centerSheet`, `popupFooter`, `PopupFooter`, `confirmAction`, `centerSheetLocked` (`Design/CenterSheet.swift`); `PressableStyle` (opacity only, no scale); `PrimaryButtonStyle` / `SecondaryButtonStyle` / `TertiaryButtonStyle`; `textStyle` and `capsLabel`; `SegmentedPill`, `SegmentPager`, `SegmentedChoice`; `OnlineGroup`, `ChoiceCard`, `CardRow`, `PlayerRow`, `InfoLine`, `Hairline`; the listing kit `ListingHero` / `ListingPill` / `ListingStats` / `ListingPanel` / `ListingCountdown` (`Design/ListingKit.swift`); `ThumbnailView`, `ItemArt`, `ArtLibrary`; `ConfettiBurst` (`Design/Celebration.swift:42`); `OneShotClip` and `AnimatedClip` (`Design/AnimatedArt.swift`); `Haptics`; `EmptyState` (used once).

### G3. Inconsistencies between sibling screens

- **Rarity has three palettes.** `BoxRarity.tint` pastel (`StoreParts.swift:4-13`), `BoxRarity.storeTint` (`StoreLook.swift:25-35`: common blue, rare cyan, epic purple, legendary orange) and `LootGlow` (`LootReveal.swift:223-226`: grey, blue, purple, gold). A rare is cyan on the shelf, saturated blue in the burst and dusty blue on its card. A common is blue on the shelf and grey everywhere else.
- **Gold has three pictures:** the `StoreCoin` disc (`StoreFx.swift:75`), a flat 10 pt dot (`StoreParts.swift:43`, `HomeProfileControls.swift:42`) and the word "gold".
- **Three price buttons:** the yellow bar (`StorePriceLabel`), the accent capsule (`PurchaseButton`), a plain primary button with the price in its text (`BoxView.swift:65`).
- **Five tiles for one object:** cabinet crate, `PieceGrid` tile, haul tile, `LookTile`, `AvatarPickTile`.
- **Three info buttons** for the same sheet (`BoxInfo.swift:9`, `StoreFeatured.swift:25`, `StoreLook.swift:327`).
- **Confirm or not:** the first box asks, "Open another" does not; a gold purchase is confirmed once, an App Store purchase twice.
- **Popup entrance:** the single result and the reward popup slide in from the right (`.detail`); the ten-pull and the bundle use the default.
- **Empty states:** the same sentence about where artifacts come from appears three times as plain text (`ProfileView.swift:117`, `CabinetView.swift:35`, `AuctionsApp.swift:286`); only trophies use `EmptyState`.
- **Text colours:** the Store uses `.white` and `Theme.ivory`; the rest uses `Theme.ink`.
- **Half a metaphor:** the cabinet has wooden shelves, the collections under it are flat cards, the trophies say "showroom" and are a grid.

### G4. Dead, broken or unfinished

| What | Where |
|---|---|
| `StoreFloat` and `StoreSheen` are empty stubs still called | `StoreFx.swift:21-38`; callers `BoxView.swift:55`, `:959`, `StoreFx.swift:84`, `:173` |
| Unreferenced views and helpers | `CountingNumber` `StoreFx.swift:114`; `StoreLimitPill` `StoreFeatured.swift:97`; `LookBackdrop` `CabinetView.swift:285`; `CosmeticBadgeView`, `AccentRing`, `CountUpPercent` `CosmeticsUI.swift:14-59`; `BoxRarity.suspense` `BoxView.swift:5-7`; `EventTier.frame` `StoreEvents.swift:56-62` |
| "Show on your profile" writes a list nothing reads | `CabinetView.swift:147-161`, `ProfileLocal.swift:16`, `:58-61` |
| Animated profile cards frozen on the player card | `PlayerCard.swift:113` |
| No `.anim.mp4` in the bundle, so animated backdrops never play | `CabinetView.swift:241-243`, `AnimatedArt.swift:18-22` |
| Normal box open fails silently, and has no waiting state | `BoxView.swift:61`, `:224-232` |
| Username claimed before gold is charged | `UsernameChange.swift:55-63` |
| "See all packs" does nothing on the Store | `StoreApp.swift:46` |
| Bundle summary footer: two buttons, one action | `StoreEvents.swift:175` |
| Event band draws with no event | `StoreEvents.swift:11-22` |
| Card badges and badge texts carried, never set or drawn | `ProfileLocal.swift:19`, `:48-51`; `PlayerCard.swift:21-23` |
| Legacy icon avatars: `initials` and `icon` never drawn, `AvatarModel.equip` uncalled, `GoldGood.avatar` never built | `AvatarCatalog.swift:138-141`, `:185-198`; `StorePurchase.swift:8` |
| Art in the bundle that no Swift file names (checked by search, literal and built names) | `box.<kind>.f1` to `f5.png` (30 files), seven `store.band.*` image sets in `Assets.xcassets`, `offer.firstpurchase.png` |
| Rarity readable before the reveal | `LootReveal.swift:8-15`, `:223-226`, `:390-392`; `BoxView.swift:706` |
| "Done" means "skip" during the build-up | `BoxView.swift:305`, `:678` |
| Ad bubble transition with no animation behind it | `AdGoldBubble.swift:33` |

### G5. Effort summary

- L: `CustomiseView`, `StoreApp`, `BoxShake`, `BoxResultCard`, `BoxBatchCard`, `CabinetView`, `AuctionsApp`, `AuctionPopup`.
- M: `ProfileView`, `PlayerCard`, avatar rendering, avatar pickers, `TrophyShowcase`, Store kit, offers, event boxes, gold packs, plans, money, gold confirm, purchase plumbing, `BoxView`, `LootFlipCard`, `BundleOpenSequence`, reward popup, `ArtifactDetailCard`, `CollectionCard`, card and backdrop art, `ListingCard`.
- S: username change, Home header controls, badges, bundles, box tiles, "More" rows, `RedeemCodeCard`, `StoreShelfView`, `StoreGoldChip`, `AdGoldBubble`, `ShortOfGoldCard`, odds sheet, `PieceActions`, `PieceGrid`.
