# Architecture

Ledger is a business simulation for iPhone. The player founds companies in countries with their own tax and labour rules, hires staff, sets prices, borrows, grows a group and plays against other players online. Every euro moves through a double-entry ledger.

## Three layers

1. **Engine** (`native/Engine`, Swift package `LedgerEngine`). Pure Swift, no UI. It owns the game state and every rule: the books (`Finance`), countries (`Countries`), staff (`Employees`), trades and companies (`Businesses`), investments, events and decisions (`Events`), saves (`SaveSystem`) and the day and week turn (`Simulation`, entry point `GameEngine`). Online rules shared with the server live in `OnlineLogic`. Content is JSON under each target's `Resources`. Tests run on Linux in `Engine/Tests`.
2. **GameStore** (`native/App/Ledger/Core/GameStore.swift` and its `GameStore+*.swift` extensions). One `@Observable` object holds the `GameEngine`, runs actions through `store.act { engine in ... }`, advances days (`GameStore+DayTurn`), saves (`SaveWriter`), routes navigation (`NavRoute`, `AppTab`) and posts game moments to `MBEventCenter`. Screens read engine data through small `ScreenSummary` structs built by the store and cached per day. Online services (Supabase clients and offline stand-ins) live in `Core/Online`.
3. **Screens** (`native/App/Ledger/Features`). Thin SwiftUI views that read summaries and call store actions. They draw only with the Midnight Brass kit in `native/App/Ledger/Design`: tokens (`MB`, `MBTextRole`, `MBMotion`), surfaces (`mbCard`, `mbGlass`), components (`MBRow`, `MBSheet`, `MBConfirm`, buttons, charts), presentation (`MBPopupHost`, `MBEventCenter`, `MBToast`, `MBMomentCard`, `MBAlarmCard`, `MBReceipt`), art (`MBArt`, `MBThumbnail`), feel (`MBFeel`, `MBHaptics`, `MBSound`) and chat (`MBChat*`, `MBTalkRouter`).

The root is `LedgerApp` → `RootView` (`Features/Root`), which hosts the tab shell, the popup and event layers, and the route destinations (`CompanyRouteDestinations.swift`).

## Where each screen lives

| Area | Folder under `native/App/Ledger/Features` |
|---|---|
| Launch, first run, founder setup | `Start`, `Root` (launch line, game over) |
| Home tab, day turn, decisions, coach tour | `Home` |
| Companies, group, staff, chains, franchises, joint ventures | `Companies` |
| Founding a company | `Founding` |
| Phone apps: bank, atlas, luxury, marketplace, startups, settings, news, desk | `Phone` |
| Market, exchange, investing | `Market` |
| Inbox and documents | `Inbox` |
| Reports and recaps | `Reports`, `Stats` |
| Goals and season pass | `Goals`, `Season` |
| Store, boxes, auctions, cabinet | `Store`, `Paywall` |
| Profile and looks | `Profile`, `Cosmetics` |
| Online play, accounts, admin | `Online`, `World` |
| Hidden design gallery | `Gallery` |

## Build and checks

The app project is generated from `native/App/project.yml` with XcodeGen and compiles only on macOS CI (`.github/workflows/native-ios.yml`). The build job first runs `native/tools/ci/legacy-names.py`, which fails if a name from the retired design kit comes back. `native/tools/parse-check.sh` syntax-checks app files on Linux. The server side is in `supabase/`.
