# Mac compile log

`xcodebuild build-for-testing`, scheme Ledger (app, LedgerTests, LedgerUITests), iOS 27 simulator.

| next-build | Green | Errors fixed here |
|---|---|---|
| `40c3968d1` (batch 39) | yes, after the fixes below | 28 distinct |

## Fixes on top of `40c3968d1`

- `BuildingScreen`, `BuildingUseSheets`, `CityUseChangePage`: read `look.hue` and `look.mark`, which `BusinessLook` no longer has; now `look.banner` and no mark, as `BusinessPlacePage` does.
- `FoundCompanyScreen`: `firstChoices`, `choosingStarts`, `onlyFour` were private and are used from `FoundingTradeList`.
- `NavGroupHomeTests`: founding has no `.sign` step any more; the last step is `.ready`, one level back is `.look`.
- `NavCompanyBackTests`: called a helper that is private to another class; reads the file directly.
- `SupplierListModelTests`: `@testable import Simulation` to build `SupplyLine` and `SupplyOutlook`.
- `CityMapMenuTests`: one expression split with types so it type-checks in time.

## CRASH on `28b0cc7e3` (25 Dec 17:17, Mac clock), seen once, reproducing now

- Where: a save made by the current TestFlight build (`main` `b19506a26`: character made, founding not finished), then this build installed over it, launch, Continue.
- What: `EXC_BAD_ACCESS (SIGSEGV)`, `KERN_PROTECTION_FAILURE` in the main thread's stack guard: the stack overflowed.
- Top of stack: `swift_getTypeByMangledName` > `swift_getOpaqueTypeMetadata` > `MBTabBar.homeItem` (`MBTabBar.swift:222`, `216`, `215`, `212`) > `MBTabBar.content` (`:130`) > SwiftUI graph update > `CoachAnchorKey.reduce` (`TutorialTours.swift:18`) lower down.
- Simulator, Debug build. A deep SwiftUI type in a Debug build uses far more stack than a Release one, so whether TestFlight would do the same is not known.
