# Ledger (native)

A native iPhone business simulation in SwiftUI (iOS 18 and later). Double-entry books, countries with their own tax and labour rules, companies, groups, hiring, banking and more.

## Folders

- `Engine/`: Swift package with all rules (pure Swift, no UI). Tests in `Engine/Tests`.
- `App/`: the SwiftUI app (`App/Ledger`, project generated from `App/project.yml` with xcodegen). Views are thin and read the engine through `GameStore`.

## Build and test

Engine tests (Linux or macOS, Swift 6):

```sh
cd native/Engine
swift test --skip BalanceProbe      # full run takes a long time; use --filter <Suite> for quick checks
```

App (macOS with Xcode only):

```sh
cd native/App && xcodegen generate
set -o pipefail && xcodebuild -scheme Ledger -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build | xcbeautify
```

## CI and release

- A push to `native-swiftui` runs the app build only (`.github/workflows/native-ios.yml`).
- `RELEASE_NOTES.md` at the repository root is written only when a build is about to go to players.
- `.github/workflows/native-testflight.yml` uploads to TestFlight when run by hand or on a push to `testflight-build`, and needs the App Store Connect secrets set in the repository.
- Manual runs of `native-ios.yml` take `which`: `build`, `launch`, `proof`, `popup`, `screens`. Feature tours run from `native-tours.yml`.
- The design guard (`native/tools/ci/design-guard.py`) runs first on every push and dispatch; it fails on a one-off font, colour, radius, spacing or a retired API. The build job then runs `native/tools/ci/legacy-names.py`, which fails if a retired design kit name comes back.

## Test hooks

Launch arguments for tests and the hidden gallery. Launch hooks act only together with `-showcase`.

| Argument | Effect |
|---|---|
| `-showcase` | Starts a pre-simulated demo game instead of the saved one; the game is cached on disk per build and flag set. |
| `-showcase-rich` | Demo game with a large cash balance. |
| `-showcase-board` | Demo game with a board of directors. |
| `-showcase-trades a,b` | Adds the named trades (ids) to the demo game. |
| `-showcase-level N` | Sets the player level to N. |
| `-showcase-gold` | Tops the gold balance up to 1,000 or more. |
| `-showcase-gameover` | Opens on the game-over screen. |
| `-showcase-empire` | Adds a chain, a franchise, a joint venture, a contract and a car dealer. |
| `-showcase-fresh` | Ignores the cached demo game and builds it again. |
| `-mock-admin` | The stand-in online service reports an admin account. |
| `-ui-calm` | Clears queued celebrations, rewards and alerts so Home opens clear. |
| `-ui-coach-off` | With `-showcase`, hides every coach bubble and the guided tutorial. |
| `-ui-coach-unpaced` | With `-showcase`, drops the 60 second gap between first-visit coach bubbles. |
| `-ui-signed-in` | Signs the stand-in online service in. |
| `-ui-open <route>` | Opens a screen at launch (routes below). |
| `-ui-event <name>` | Fires a game moment at launch (events below). |
| `-ui-event-delay <s>` | Real seconds to wait before the event (default 2). |
| `-ui-slow <1-20>` | Stretches every animation by this factor. |
| `-ui-reduce-motion YES\|NO` | Forces Reduce Motion on or off. |
| `-gallery` | Same as `-ui-open gallery`. |
| `-popupGallery` | Same as `-ui-open gallery:popups`. |

Routes (`-ui-open` and `ledger://test/open?route=`), split on `:`: `home`, `store`, `group`, `startups`, `phone`; `app:<PhoneApp>` (for example `app:bank`; `app:news`, `app:competition` and `app:auctions` open the Inbox, Rankings and Marketplace apps on the News, Reviews and Auctions tabs); `world:<donate|election|president|record|shadow>`; `company:<trade>[:<CompanySection>]` (for example `company:cafe:customers`); `hire:<trade>`; `entity:<index>[:<overview|boardroom|money>]`; `newCompany`, `market`, `suppliers`, `cabinet`, `customise`, `seasonPass`; `paywall`; `gallery[:<section>]`; `gameOver`.

Events (`-ui-event` and `/event?name=`): `day`, `week`, `celebration.trophy`, `celebration.milestone`, `celebration.goal`, `toast.good`, `toast.warn`, `unlock`, `reward`, `alert`, `gameOver`.

Test URLs (with `-showcase`): `ledger://test/open?route=`, `ledger://test/event?name=`, `ledger://test/slow?factor=`, `ledger://test/reduce?motion=on|off|system`, `ledger://test/calm`.

Gallery in a debug or TestFlight build: Settings, tap Version five times.

## CONTENT: add things without code

All game content is JSON. Edit the file, push, and CI checks it (`ContentValidationTests`). A wrong id, colour or reference fails CI with a plain message naming the file and the entry. Ids never change once players have them (saves use them); to retire an item, leave it in and do not hand it out.

Folders (paths below start at `native/`):
- `Engine/Sources/Simulation/Resources/Content/<kind>/`: boxes, cards, artifacts, cosmetics, season, progression, pricing.
- `App/Ledger/Resources/Content/<kind>/`: avatars (profile icons), trade_icons.
- `Engine/Sources/<Businesses|Countries|Events>/Resources/`: trades, countries, events, decisions, supplies, luxury and the other game-world files.

Pictures: drop a PNG named `<kind>.<id>.png` into `App/Ledger/Resources/Content/art/`. The app uses it when it exists and draws the symbol or colours when it does not. Kinds: `avatar`, `artifact`, `theme`, `backdrop`, `namePlate`, `tradePlate`, `flair`, `badge`, `box`, `trade`. Logos use the `asset` name in their entry (`logo.mark.png`), equipment uses `equipment.<id>.png`.

| To add | Edit file | Fields to fill | Picture |
|---|---|---|---|
| Profile icon | `App/Ledger/Resources/Content/avatars/avatars.json` | id, title, tier, unlock (+ value), symbol, top, bottom, ink, motif | `avatar.<id>.png` |
| Trade picture | `App/Ledger/Resources/Content/trade_icons/trade_icons.json` | id (a trade id), symbol, family | `trade.<id>.png` |
| Artifact | `Engine/Sources/Simulation/Resources/Content/artifacts/artifacts.json` | id, name, collection, rarity, note, symbol | `artifact.<id>.png` |
| Artifact collection | same file, `collections` | id, name, blurb, reward (a cosmetic id), look | none |
| Profile or company card | `.../Content/cards/cards.json` | id (card.p.x or card.c.x), kind, name, rarity, colors, motion, logo (company) | `artifact.<id>.png` |
| Card given at a level | same file, `levelRewards` | level, card | none |
| Theme, name plate, backdrop, trade plate, flair, save slot | `.../Content/cosmetics/gold_cosmetics.json` | id, kind, title, detail, rarity, source (store, box, collection), colors | `<kind>.<id>.png` |
| Company badge or app colour theme | `.../Content/cosmetics/badges_themes.json` | badge: id, title, symbol, premium. theme: id, title, red, green, blue, premium | `badge.<id>.png` |
| Season pass reward | `.../Content/season/season_1.json` | id, tier (1 to 30), premium (true or false), kind, title, detail, colors; card: card; box or gold: amount | `<kind>.<id>.png` |
| Box odds, name | `.../Content/boxes/boxes.json` | title, rows (rarity, prize, weight, amount); weights add to 10000 | `box.<id>.png` |
| Any price (box, cosmetic, save slot, gold pack, service, store tier) | `.../Content/pricing/prices.json` | gold prices in gold (1 gold is about 1 NOK); App Store tiers in US cents; per-currency table | none |
| Feature unlock level | `Engine/Sources/Businesses/Unlocks.swift`, `FeatureUnlocks.table` | feature, level (one feature per level), title, gives | none |
| Company logo | `Engine/Sources/Businesses/Resources/logo_catalogue.json` | id, name, how (free, level:N, box:rarity), asset | the `asset` name plus `.png` |
| Country | `Engine/Sources/Countries/Resources/countries.json` | copy the `NO` block and change every value; then add the code to `city_market.json` and `country_traits.json` | none |
| Country news | `Engine/Sources/Events/Resources/country_events.json` | cc, head, text, fx, tone | none |
| Random event | `Engine/Sources/Events/Resources/events_pack.json` | area, tone, sev, w, t, b, cool, exp, fx; limits: tr, notTr, fam, cc | none |
| Decision (choice popup) | `Engine/Sources/Events/Resources/decisions.json` | t, b, opts (l, d, fx), w, def, tone; limits: fam, notTr | none |
| Trade (job or business type) | `Engine/Sources/Businesses/Resources/trades.json` | copy the nearest trade and add its id to `order`; then add it to `trade_icons.json`, `supply_map.json` (what it buys under `trades`, and the lines it supplies) and the item files that list the nearest trade | `trade.<id>.png` |
| Supplies a trade buys and who supplies them | `Engine/Sources/Businesses/Resources/supply_map.json` (the one map the engine, app and server read; regenerate `supabase/migrations` rows from it) | groups, lines, trades | none |
| Luxury item (car, watch, art, yacht, jet, home) | `Engine/Sources/Businesses/Resources/luxury.json` | id, name, detail, price, upkeep, growth, volatility | image set in `Assets.xcassets` |
| Equipment, items, jobs, rentals, recipes, courses, brokers | the matching file in `Engine/Sources/Businesses/Resources/` (each starts with an `about` line explaining its fields) | copy a neighbour entry | `equipment.<id>.png` |

Minimal entries (copy, paste, change):

```json
{"id": "av.rocket", "title": "Rocket", "tier": "rare", "unlock": "level", "value": "4", "symbol": "airplane", "top": "5C86C4", "bottom": "1F3866", "ink": "D7E5FB", "motif": "rays"}
{"id": "ledger", "name": "Brass ledger", "collection": "counting", "rarity": "common", "note": "Kept by hand.", "symbol": "book.fill"}
{"id": "card.p.dune", "kind": "profile", "name": "Dune card", "rarity": "common", "colors": ["C9A24A", "4A3812"], "motion": "none", "logo": ""}
{"id": "gold.plate.jade", "kind": "namePlate", "title": "Jade plate", "detail": "A green name plate.", "rarity": "rare", "source": "store", "colors": ["8FBF9F", "1F2E26"]}
{"id": "plate.new", "tier": 12, "premium": false, "kind": "namePlate", "title": "New plate", "detail": "A plain plate.", "colors": ["D6B889", "2A2A2C"]}
{"feature": "auctions", "level": 2, "title": "Auctions", "gives": "sell your artifacts"}
{"id": "phoenix", "name": "Phoenix", "how": "box:legendary", "asset": "logo.phoenix"}
```

Rules of thumb: colours are six hex digits without `#`; `symbol` is an SF Symbol name (Apple's icon names); `rarity` is common, rare, epic or legendary; keep a comma between entries and none after the last one.

Still in code (a new one needs a developer): trophies and achievements (`Events/Trophies*.swift`), a brand new box type or a new level-gated feature (the lists are data, the features are code), daily goals and the goal ladder (`PlayerGoals.swift`), career ranks (`Career.swift`), board and unlock rules (`Unlocks.swift`), staff face sheets (`FaceCatalog.swift`), and the store products (`App/Ledger/Core/Purchases`).
