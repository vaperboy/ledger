# Map: art, audio and assets

Slice: every picture and sound the game owns. Read-only survey; nothing built or run. Paths are relative to `native/App/Ledger` unless they start with `native/` or the repo root.

## 1. Inventory

### 1.1 Asset catalogue (`Assets.xcassets`, 2.1 MB)

| Folder | Imagesets | What it is | Resolution | Used by |
|---|---|---|---|---|
| AppIcon.appiconset | 1 set, 19 PNGs | Flat serif gold "L" with an underline on #0F1011. 8 KB at 1024 px, drawn by a script that is no longer in the repo (`native/tools/make_app_icon.py`, deleted in git history). Reads as a wordmark placeholder, not a game icon. | 1024 + all sizes, incl. iPad sizes although `TARGETED_DEVICE_FAMILY` is `"1"` (iPhone only, `native/App/project.yml`) | system |
| HomeBackdrop.imageset | 1 | Pre-blurred dusk lake photo, 268x479, 8 KB | 268x479, stretched to full screen | `Design/Components.swift:206` (home page backdrop) |
| Onboarding | 4 | AI-generated cinematic photos (golden-hour shopkeeper, skyline with cranes, ...), bottom ~40 % fades to near black for the caption | 1170x1600 JPEG, 120-224 KB | `Features/Start/StartView.swift:169-206` |
| Store | 7 | `store.band.*` cinematic AI banners (treasure chests on gold, etc.) | 1170x420 | **Nothing.** No Swift or JSON references `store.band` (grep). Dead, ~440 KB. |
| AppPhotos | 13 | AI "stock photos": `airstay-office/shop/store-1..3`, `techpro-car/van/pickup/premium` | 640x374..640x510, baseline JPEG | AirStay and TechPro phone apps, `Features/Companies/UsedCarYardView.swift:13-16` |
| Art/{Themes,Artifacts,Flair,Plates,Backdrops,Trades,Rewards,Boxes,Avatars} | **0** | Nine empty folders (Contents.json only). `ItemArt.catalogueImage` still tries `UIImage(named: "art.<cat>.<id>")` first (`Design/ItemArt.swift:17`). | - | dead lookup path |
| AccentColor / LaunchBackground | colours | #E6CF9A gold, #0F1011 | - | - |

Defects seen in AppPhotos: `techpro-van.jpg` has garbled AI lettering on the livery ("50 DE EE RECE"); `airstay-shop-3.jpg` has a blank white sign panel. At 640 px wide they are upscaled ~1.8x on a 3x phone at full width.

### 1.2 Bundled folders (`Resources`, 157 MB on disk)

`Resources/Content/art` (144 MB, 1,371 files: 1,153 PNG, 198 JPG, 19 MP4), loaded by name through `ArtLibrary.droppedImage` (`Design/ItemArt.swift:40`):

| Prefix | Files | Size | Pixels | Style (opened) |
|---|---|---|---|---|
| avatar.* | 364 | 36 MB | 512x563 layers, 512 icons | photoreal paper-doll layers (see section 3) + 18 painted round icons |
| equipment.* | 206 | 8.3 MB | 320x320 | AI photoreal product/room photos, many on full backgrounds (compressor room, alarm panel, freezer) |
| backdrop.* | 143 | 13 MB | 768x384 | painted fantasy-cinematic scenes (aurora peaks with a gold galaxy swirl); 72 are event sets (`backdrop.backdrop.ev.*`) |
| box.* (png) | 101 | ~5 MB | 512 | painted ornate chests/baskets, transparent |
| box.*.open.mp4 | 19 | 6.8 MB | 540x540 h264 yuv420p, ~4 s | rendered chest opening (purple fire, sparks) on dark studio; screen-blended and recoloured live (`Design/AnimatedArt.swift:139-261`) |
| premises.* | 92 | 19 MB | 512x288 RGB PNG (not JPEG) | photoreal interiors (clinic corridor) |
| flair.* | 91 | 4.8 MB | 512 | painted heraldic medals, gold and amethyst trim |
| artifact.* | 84 | 9.1 MB | 512 / 768x480 | mix: photoreal objects (wooden abacus) and painted card faces (aurora) |
| trade.* | 75 | 21 MB | 512 RGBA | **mixed**: photoreal (bread), heraldic gold crests (bank, mechanic), pencil sketch (robot arm, food truck), flat vector (estate agent house), square photos with white backgrounds (dentist, airline). 280-460 KB each for an icon drawn at 44 pt. |
| logo.* | 27 | 5.6 MB | 512 RGBA | painted copper medallions (anchor) |
| namePlate.* / tradePlate.* | 22 / 7 | 4.5 MB | 512 / 768x384 | glossy 3D plates (carbon fibre in chrome) |
| world.* | 16 | 0.8 MB | 512 | cartoon weather/landmark stickers (storm cloud) |
| icon.* | 16 | 0.6 MB | 512 | cartoon mobile-game icons (purple bell with crown) |
| luxury / gold / theme / badge / offer / event / city / tradePlate / reward / moneypack / goldpack / collection / advisor / saveSlot | 14 / 14 / 10 / 11 / 10 / 8 / 8 / 7 / 7 / 6 / 5 / 5 / 5 / 4 | ~11 MB | 256-768 | mobile-game painted (event banners are neon cartoon with transparent letterbox and baked rounded corners, `event.blackfriday.png`) |

`Resources/art/cells` (9.1 MB, sliced from sheets; sheets deleted, `MISSING.md:26`), read through `ArtLibrary.image` with per-folder `manifest.json`:

| Sheet | Cells | Pixels | Style / problems |
|---|---|---|---|
| items | 141 | 400x369 | AI product photos of vehicles, kit, software screens, insurance cards. **Every cell carries the sheet's caption strip burned into its bottom ~20 px** ("ambulance", "bike_v2", "car_luxury", cut off mid-glyph). Shown through `ThumbnailView` `.premisesPhoto` "items:" keys and `ArtAsset.cellFallback` with `scaledToFill`, so the strip is on screen. Real brands visible (Mercedes star on ambulance and vans) while `docs/cosmetics_catalog.md:257` gives them invented names ("Moverra 20"). |
| logos | 309 | 192x192 | flat navy line marks on a **cream** background (rival company logos). Low resolution, light square on a dark UI. |
| premises | 45 | 640x360 | photoreal interiors, same family as `premises.*` |
| luxury | 31 | 512x384 | photoreal watches, art, homes |
| cars | 25 | 512x250 | soft, upscaled-looking renders of recognisable supercars (Lamborghini Aventador shape) |
| trophies | 37 | 384x384 | photoreal gold trophies on dark plinths; the most coherent set |

Loose sheets: `faces-sheet.jpg` 2576x1438 (15x9 casual AI headshots), `faces-suits.jpg` 2048x2048 (13x13), `art/workers-sheet.jpg` and `art/managers-sheet.jpg` 1696x2528. The managers sheet has a burned-in title "100 GENERIC MANAGER PORTRAITS FOR GAMES", row/column numbers, and two rows both labelled "7"; `FaceSheet.swift:21-25` hard-codes pixel bands to crop around them. Faces are cropped live by `Design/FaceSheet.swift`.

JSON: `Content/avatars/avatars.json` (18 icon defs with SF Symbol fallbacks), `Content/trade_icons/trade_icons.json` (74 trades with SF Symbol + family colours).

### 1.3 Drawn in code (no picture)

- `EmblemView` (`Design/EmblemView.swift`): SF Symbol on a two-stop gradient, a 17 % motif (rays, rings, dots, stripes, waves, grid, hills, stars, plate lines), a white radial sheen and a rarity frame (grey / blue / purple / gold double stroke; epic and legendary add a shadow glow; legendary adds a `sparkle` symbol). This is the fallback for every `ArtCategory` and the only art for outfit/face/hair/skin tiles without a file (`EmblemCatalog.costume`, line 121), advisor, save slot, gold and badge (`EmblemCatalog.swift:59-61,172`).
- Avatar placeholders: vector head, outfit and hair built from ellipses and V shapes (`Features/Cosmetics/AvatarView.swift:174-310`). With all art present they never draw.
- Phone app icons: flat colour tile with a white custom line glyph (`Design/NewLook.swift:268-275`); `phoneicon.*` pictures are looked up but none exist.
- Store: its own saturated palette (purple #8E3BF0, cyan, orange, yellow #FFD23C price buttons, 4 pt sharp corners, black italic caps) in `Features/Store/StoreLook.swift:5-23`, stated as "used inside the Store only".

## 2. Style consistency

There is no single art direction; at least six styles ship side by side:

1. **Photoreal AI photography**: equipment, items cells, premises, luxury, cars, AppPhotos, onboarding, face sheets, avatar faces and outfits, trophies.
2. **Painted mobile-game (Clash-like) props**: boxes, flair, artifacts' medals, logos (copper), badges, gold, moneypacks, avatar icons, backdrops.
3. **Cartoon stickers with outlines**: `icon.*`, `world.*`, event banners.
4. **Mixed bag inside one category**: `trade.*` alone mixes photo, crest, sketch and flat vector. Trade icons sit next to each other in lists, so the clash is on one screen.
5. **Flat line marks on cream**: rival logos (`cells/logos`).
6. **SF Symbol emblems on gradients**: every fallback plus whole categories that have no art.

Concrete clashes:
- Company list rows: a heraldic gold bank crest next to a photo of bread next to a pencil-sketch food truck (`trade.*`).
- Store: painted chests and neon Store palette next to photoreal outfit cut-outs on the avatar and SF Symbol emblems for outfits without files.
- Player logos (`logo.*`, painted copper medallions) versus rival logos (`cells/logos`, cream flat line marks) in the same rankings/supplier rows.
- App chrome is a dark, gold, serif "ledger book" (AccentColor #E6CF9A, `.serif` in 70 font calls); the Store and cartoon icons are bright purple/cyan casual-game.
- Cut-out PNGs have a **baked light-grey drop shadow** to the lower right (bread, abacus, chests, bell, storm cloud). On the dark UI it reads as a dirty grey smear, not a shadow.
- 533 of 1,153 PNGs are 8-bit palette (pngquant). Gradient-heavy art bands visibly: `artifact.card.p.aurora.png` (768x480, colormap) shows posterised aurora steps. All 59 PNG backdrops are palette PNGs too.

## 3. How avatars are composed

`HalfBodyAvatar` (`Features/Cosmetics/AvatarView.swift:61-121`) stacks full-canvas 512x563 layers, all aligned without offsets:
outfit back (18 outfits have one) -> hair back (tinted with `colorMultiply`) -> body base by skin tone and sex (12 files: 6 tones x m/f) -> face photo (24 files: 6 tones x 4, gradient-masked between rows 350 and 374 so the photo chest melts into the base) -> outfit (257 files) -> front hair (18 styles, greyscale, tinted). Hair colour is a multiply of one of 8 hex colours (`AvatarLook.swift:189`).

What is on screen: a photo of a real-looking AI face on a stock-photo suit cut-out. Visible seams in the files: `avatar.hair.curly.png` has hard horizontal cuts at shoulder height; `avatar.body.blazer.png` has square shoulder cut-offs; `avatar.face.105.png` ends in a blurred skin rectangle for a neck. Greyscale hair multiplied by a flat colour looks dyed rather than natural.

`AvatarHead` (the round avatar in every list, line 147) renders the entire `HalfBodyAvatar` at 1.6x the row size and clips a circle out of it, so each small avatar composites up to 6 full 512x563 RGBA layers plus a mask gradient. `PlayerAvatar` is used in 14 files.

Dead: `PlayerAvatar.icon` is stored but never drawn (`AvatarCatalog.swift:145-198`), and `ItemArt(avatar:)` has no callers, so the 18 painted `avatar.av.*` icons (848 KB) are not shown anywhere.

Employees, managers and mail senders use the face sheets instead (`ThumbnailView.swift:73`, `Features/Inbox/InboxMailRow.swift:134`), which are a third person style: square passport headshots with backgrounds (casual sheet) or office corridors (managers).

## 4. Screens with and without real art

Files per feature folder that reference any picture path (ItemArt, ThumbnailView, StoreArt, avatars, backdrops, `Image("...")`):

| Folder | Files with art / total |
|---|---|
| Store | 16 / 20 (painted boxes, offers, packs, opening video) |
| Companies | 21 / 108 (equipment photos, premises, trade icons, used car yard) |
| Phone | 14 / 56 (TechPro, AirStay photos, marketplace) |
| Profile, Cosmetics | 4 / 8, 3 / 5 (avatar, backdrops, plates) |
| Start | 2 / 3 (onboarding photos) |
| Home | 2 / 9 (blurred lake backdrop) |
| Root, Online, Goals, Season, Inbox, Reports | 1-2 each |
| Market | 0 / 17 |
| World | 0 / 11 |
| Stats | 0 / 3 |
| Paywall | 0 / 3 |

Weather and news (`Features/Phone/NewsWeather.swift`) show no pictures although `world.*` has 16 weather and landmark stickers. `event.*` (8 seasonal banners), `city.*` (8 skyline banners) and 14 of 16 `icon.*` have no literal or built reference in Swift or engine JSON; only `icon.gift` and `icon.xpstar` are used (`Design/RewardThumb.swift:226-228`). Treat them as unused (~2.4 MB) unless the plan wires them in.

Game events (day close, week report, goal done, record, cash warning, celebrations, level-up) have **no illustrations**: they are text, numbers, SF Symbols and custom line glyphs.

## 5. Icon system

- Custom: 28 hand-written 24-unit SVG line glyphs in `Glyph` (`Design/NewLook.swift:39-67`), stroked by `GlyphView`/`LedgerGlyph`; about 720 references. This is the app's real icon language: thin, butt-capped, monoline.
- SF Symbols: 77 `systemName` call sites, plus every emblem fallback symbol (74 trade symbols in `trade_icons.json`, 18 avatar symbols, the `EmblemCatalog` symbols), Store chrome (`timer`, `info.circle.fill`, `heart.fill`).
- Painted icons: 16 `icon.*` (2 used).
So three icon languages coexist: thin custom line glyphs, filled SF Symbols (weight `.semibold`/`.bold`), and cartoon painted icons. The Settings "Sounds" and "Haptic feedback" rows both use `Glyph.phone` (`Features/Phone/SettingsView.swift:55-57`).

## 6. Typefaces

No bundled font: no `.ttf`/`.otf` in the app, no `UIAppFonts`, no `Font.custom`. Typography is system San Francisco plus `design: .serif` (New York) in 70 places, `.monospaced` 9, `.rounded` 3. The SF-Pro and NewYork TTFs under `native/design/polish/board/assets/fonts/apple/` belong to the design board, not the app.

## 7. Audio

`Design/SoundCues.swift` (37 lines) is the whole audio system:

| Cue | System sound ID | What iOS plays there | Where |
|---|---|---|---|
| dayClose | 1104 | keyboard "Tock" | `Core/GameStore.swift:484` |
| weekReport | 1057 | PIN "Tink" | `Core/GameStore.swift:484` |
| goal | 1025 | SMS tone "Fanfare" | `Core/GameStore.swift:477` |
| paymentOut | 1103 | keyboard "Tink" | `Core/GameStore.swift:738` |
| record | 1111 | voice-control confirm | `Features/Reports/WeekReportShell.swift:320,339` |
| unlock | 1117 | begin video recording | `Design/UnlockKit.swift:151` |
| warning | 1073 | telephony error tone | `Core/GameStore.swift:478` |

- No audio files of any kind in the repo (`.caf/.wav/.mp3/.m4a/.aiff`: none). No music, no ambience.
- Sounds are **off by default** (`SoundCues.swift:23`, `?? false`); a single on/off toggle in Settings > Feel (`SettingsView.swift:57`), no volume, no separate music/effects switches. Haptics are on and fire from ~920 call sites; sound from 7.
- `AudioServicesPlaySystemSound` with private UI sound IDs: these are undocumented iOS sounds that can change between releases and are recognisable as "the keyboard" and "the camera".
- The AVAudioSession `.ambient` setup (line 33) does not govern system sounds; it is a no-op for this API.
- The biggest game moments are silent: box opening clips are muted (`AnimatedArt.swift:99,237`), loot reveal, purchase, level up, season tier, rank up, store buys, onboarding.

## 8. Image loading and caching

- `ArtLibrary.droppedImage` and `ArtLibrary.image` read from disk with `UIImage(contentsOfFile:)` and call `preparingForDisplay()` synchronously, from inside SwiftUI `body` paths (ItemArt, ThumbnailView, AvatarArt, StoreArt). First display of each picture decodes **on the main thread**; a list of 20 new trade icons decodes 20 x 512x512 RGBA (1 MB each) during the scroll frame.
- Caches are plain `NSCache` with **no `countLimit` or `totalCostLimit`** (`ItemArt.swift:35-38`, `ArtLibrary.swift:16`); they grow until memory pressure, then drop everything.
- `FaceSheet` (`Design/FaceSheet.swift`) keeps whole sheets as lazily decoded `CGImage`s and crops sub-images that share the parent. Decoded sheets are 2576x1438 (~15 MB), 2048x2048 (~17 MB), 1696x2528 x2 (~17 MB each): up to ~65 MB if all four are touched. The per-face dictionary is unbounded and lives under a lock taken on the main thread. Crops draw with `.interpolation(.high)`.
- `AvatarArt.hasInk` redraws each hair layer into a 32x32 bitmap on first use, on the main thread.
- `ArtLibrary.animationURL` runs `FileManager.fileExists` on every body pass of every `ItemArt` 120 pt or larger; no `*.anim.mp4` exists, so the legendary loop feature (`AnimatedClip`) never plays and costs a file-system stat per redraw.
- `OneShotClip` runs a 12-filter Core Image chain per video frame (`ClipGrade.apply`) with `context: nil`; fine on modern devices, but it is GPU work during the most important 3 seconds of the store.
- Pictures are 512 px for slots drawn at 22-52 pt; no downsampling or thumbnail variants, so memory per decoded icon is 1 MB where ~100-250 KB would do.
- `ScreenBackdropFill` scales a 768x384 backdrop to ~1.25x screen width under a 62-68 % black scrim: soft, but the scrim hides it.

## 9. App size

- Bundled art ~160 MB uncompressed (157 MB `Resources` + 2.1 MB catalogue + 6.8 MB video inside that). Avatar layers 36 MB (outfits 32 MB alone), trade icons 21 MB, premises 19 MB, backdrops 13 MB, box art 12 MB.
- Waste: premises PNGs are opaque RGB photos (should be JPEG/HEIC); trade icons 280-460 KB each; dead sets (`store.band` 440 KB, `avatar.av` 848 KB, `event/city/world/icon` ~2.4 MB); two parallel premises sets (`premises.*` and `cells/premises`).
- Folder references (`type: folder` in `project.yml`) bypass asset-catalogue thinning and on-demand resources: every device downloads all of it.
- Art pipeline is not in the tree: `native/tools/add_art.py`, `make_app_icon.py`, `slice_sheets.py` were deleted (git history). No script regenerates or re-slices anything.

## 10. Stale documentation

- `MISSING.md:22` says trades, artifacts, backdrops, plates, flair, boxes, badges, gold and avatars are "SF Symbol emblems on gradients" and points at `Assets.xcassets/Art/...`; most of those categories now have files in `Content/art`, and the Art folders are empty.
- `MISSING.md:39-72` "Assets to draw ... Nothing below is drawn yet" lists 24 logos and 194 equipment pictures; `logo.*` (27) and `equipment.*` (206) exist.
- `docs/cosmetics_catalog.md` marks 203 items as `slot` (placeholder), including outfits like `outfit.blazer`, which have `avatar.body.blazer.png`.

## 11. Missing for a premium feel, ranked

1. **One art direction, re-rendered across categories.** Pick one (the painted, gold-trimmed "prop" style of boxes/flair/medals fits the gold-serif ledger chrome best) and redo the categories that break it: trade icons (75, the most visible clash), rival logos (309, cream flat), items cells (141, burned-in captions, real brands), equipment (206, full-background photos), AppPhotos (13), cartoon `icon/world`. Remove baked grey shadows; export RGBA PNG or HEIC with real alpha, not palette PNG.
2. **Event illustrations.** Nothing illustrates day close, week report, record, goal, rank up, level up, bankruptcy risk, new hire, premises opened, expansion, season tier, rival news, weather. Needs a set of hero vignettes (2:1 and square) in the chosen style.
3. **Sound effects.** Replace the 7 system IDs with an owned set (UI tap, coin in/out, ledger page turn, stamp/approve, goal fanfare, record sting, warning, chest creak + burst synced to `OpeningClip.lead/peak`, loot rarity stingers, level up). Default on (respecting the silent switch), split effects/music toggles, volume.
4. **Music.** None exists. A calm main loop, a store/opening cue, and short stingers for week report and records.
5. **Backdrops per screen family.** Home uses a 268 px blurred photo; Market, World, Stats, Paywall, Reports have nothing. Needs high-resolution (at least 1290 px wide) layered backdrops per area, optionally with parallax layers for motion.
6. **Avatars.** Either clean up the photo paper doll (hair cut lines, neck blur, flat-tint hair) or move to an illustrated avatar that matches item art. Pre-render the small round head instead of compositing 6 full layers per row.
7. **Custom icons.** Extend the 28-glyph line set to replace remaining SF Symbols in chrome and emblem fallbacks; drop or redraw cartoon `icon.*`; draw real phone app icons (`phoneicon.*` slots exist, no files).
8. **Typeface.** A licensed display face for numbers, titles and the Store would separate the game from a stock iOS app; today it is system SF + New York.
9. **App icon.** Replace the flat "L" placeholder with a painted icon in the chosen style.
10. **Pipeline and size.** Restore an art script in the repo (slice, downsample to 2x/3x display size, HEIC/JPEG for opaque, alpha PNG for cut-outs), bounded caches with background decode, delete dead sets, consider on-demand resources for event backdrops and box clips.
