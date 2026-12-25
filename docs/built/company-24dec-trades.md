# Trade pages, 24 Dec pictures

The app was not compiled and no app test or UI tour was run. Engine not touched. The shared shape is `Design/Components/MBTradeSheet.swift` (`TradeHead`, `TradeSentence`, `TradeRow`, `TradeMeter`, `FactBox`, `TradeButtons`).

| Picture | State | Differs, or why not |
|---|---|---|
| 26 Power plant | built | MW stepper and price per MW kept; fixing the price is a button |
| 27 Oil and gas fields | built | buying a stake and how to sell kept as extra rows; money per field is a year |
| 28 Fish pens | built | the two automatic switches stay under the buttons |
| 29 Football club | built | league and tier line, last match and form kept; manager and sponsors rows below |
| 30 Squad and tickets | partly | three best paid players, then the rest behind one row; ticket price stays on the Tickets tab so it has one home; wage budget, signing and window stay below Save |
| 31 Renting out property | built | rent is a week, as the game has it; renovate, sell and tenants kept |
| 32 Car showroom | built | supplier block kept below |
| 33 Used cars | built | places and stock line and the buyers block kept |
| 34 Sale extras | partly | no Save button because every change applies at once; the car price preview choice sits above the figures |
| 35 Software | partly | "a month if all stay" is not a number the game has, so it shows sales in the last 7 days; model and share choices and Code yourself kept |
| 36 Factory line | built | power, selling, workers and listing kept below |
| 37 Farm | partly | no "Plan spring" in the game: the button is Production plan; weather and soil stay on each field's line, no separate rain row |
| 12 Jobs | not built | stopped before it (usage low) |
| 13 Bid | not built | stopped before it |
| 14 Development | not built | stopped before it |

Where a compile error is most likely: `MBTradeSheet.swift`, `CompanyEnergy.swift`, `CompanySoftware.swift`, `FactoryScreen.swift`, `CompanyClub.swift`.

Behaviour moved: night shift and buying a factory machine are now the two buttons under the three figures.
