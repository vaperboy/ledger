# Company pages from the 24 December sheets (D121, D122)

Not checked: the app was not compiled and no app test or UI tour was run (no Mac here). Run: parse-check against the start commit, design-guard, keep-guard against the start commit, file_map check. The engine was not touched.

| Picture | State | What differs, and why |
|---|---|---|
| 9 Customers | built | Ring shows people and businesses, not office, neighbour and tourist shares: the engine has no such split of buyers. Nearby, regulars, performance and sales by customer stay below the drawn rows. |
| 10 Reviews and complaints | built | The three answers are the engine's: refund, apologise, ignore. The rating breakdown stays below. |
| 11 Business customers | built | Rows say trade and relationship, not the weekly order. The "N of M" header is gone; the Customers row shows it. Contracts stay below. |
| 16 Licences | built | No court picture with a foreign flag; two licences needed together are named; one count. |
| 17 Brand and research | built | Stays a sheet with a close button, not a pushed page. Brand strength, its four parts and the links to marketing, customers and look stay below. |
| 18 Franchising | built | "places", not the trade word. Master franchise and the map stay below. |
| 19 Meet the applicant | built | No warm colour behind the portrait. Chance of a yes is three steps with a word, not a percentage: the engine gives no number. Other terms moved below the two buttons. |
| 20 Expand abroad | built | Country facts (tax, pay, currency, readiness) are now on the page. Not built: setting up a head-office desk from here, because no rule or screen hires a country desk (`cd_` roles are not in `HQ_ROLES`). |
| 21 Settings | built | Titled Settings. Grow, Switch company and Send feedback stay below the drawn rows. Look row says "Logo, banner and building" (no Colour tab). Name moved here from the owners page. |
| 22 Close for a while | already built | Weeks are 2, 4, 8, 13, 26 (engine choices). Extra rows: other costs, no sales, give up the rent. |
| 23 Close for good | already built | Receipt lines are the engine's: things sold, loans, bills, other owners. |
| 24 Sell the company | built | The market strip, share picker and listing length of the shared listing editor stay. Worth parts moved under it. Go public stays last. |
| 25 Before opening day | built | Header art is the trade's building, not a room. The middle figure says "earliest opening". |

## Also fixed
`MBFact` was declared twice (`MBMoreLine.swift`, `MBPageParts.swift`), which would stop the app compiling. The one in `MBPageParts.swift` is now `MBPageFact`.

## For the integrator
- The company look is opened from the brush on Today (picture 1) and from the Look row in Settings (picture 21). Both are drawn on 24 December; D122 asks for one way in.
- UI tours that press `abroad-more` (none found) or expect the title "More" need the new page.
