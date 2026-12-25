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
