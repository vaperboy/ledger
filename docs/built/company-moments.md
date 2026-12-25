# Company page moments (sheet company-page-moments)

The app was not compiled (no Mac here). No app tests, UI tests or screenshots were run. Large text and small phones were not checked.

## Screens

| Picture | State | Where |
|---|---|---|
| 0 More | built | `CompanySettingsScreen.swift`, `CompanySettings.swift` |
| 1, 1b Your companies | built | `CompanySwitchPage` |
| 2 to 2e New name | built | `CompanyRename.swift` (`CompanyNamePage`) |
| 3, 3b, 3c Close for good | built | `CompanyCloseForGood.swift` (`CompanyCloseConfirmPage`); the receipt page before it is unchanged |
| 4, 4b, 4c, 4d, 4f stopped companies | built | `CompanyStopped.swift` |
| 4e Manage while closed | built | `CompanyClosedManage` |
| 5 No longer exists | built | `MBStates.swift`, so every screen with that empty state gets it |
| 6 to 6d Research reports | built | `ResearchReportPaper.swift` |

## Rules in the engine
- "Open again" refuses an audit suspension.
- The end of a company is kept (kind, date, weeks owned, price, buyer, profit, last bill, fine, bans). Old saves have none, and those facts are left out.
- The reason for a closure is kept. A missing reason reads as the owner's own. An audit suspension already running in an old save cannot be told apart and can still be ended.
- Research reports keep their figures. Old reports show their text lines on the same paper.
- A rename can be checked without changing anything. "Price benchmark" is now "Your prices against others".

## Differences from the pictures
- More: "Needs you" (when more than one), contracts, partners and software stay under Grow for an open company. Tapping the name in "Let X decide" opens the manager page. With no manager the row says "No manager yet". The name row is inside "Name and owners".
- New name: the sign is the game's sign laid over the trade's picture, not painted on the building. The buttons scroll with the page.
- Close for good: the stamp is the game's seal. With kept machines the button says "Open the closing sale".
- Sold: no "The café is still open" line (the game does not know). The buyer row does not open a page (only a name is stored).
- Stopped pictures: the trade's building with a text plate, no shutter, tape or seal art.
- "Work there yourself" opens the company at the next week.
- Companies waiting for a buyer say so instead of "Sold".
- No longer exists: the picture is `moment.exit`, there is no shutter art.
- Research: still inside the Growth sheet, so it has the sheet's header. "Market price" is under the line. Rivals show the trade logo, not a face. Words are "players", "customers", "others", not "cafés" and "guests". The season has no named reason.

## Likely compile error places
`CompanyNamePage.content` (large view builder), `CompanyStoppedToday.closed`, `ResearchReportPaper.scale`, the optional store in `MBEmptyState`, `GameStore.switchFromMore`, `navigationDestination(item:)` on `CloseAsk`.

## Not done
`native/plans/OWNER_REQUESTS.md` was not updated; that belongs to the merge.
