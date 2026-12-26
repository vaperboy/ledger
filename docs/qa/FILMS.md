# Films

## Movement repairs on claude/w-79-join (merged into claude/mac-films), 26 Dec

Debug build, iOS 27 simulator. Frame numbers are at 30 per second. The commits to take are the ones after "Merge claude/w-79-join into the films branch".

| Letter | Fault | State | Proof |
|---|---|---|---|
| a | Tapped tab holds, then jumps | Fixed. It now crosses over in about 100 ms (approved design: 34 pt cross-over, not a full slide). Drag is unchanged. | Tabs 1400 to 1411, 1686 to 1696, 2262 to 2269 |
| b | Report folds into Next day with cut words and a blank box | Fixed: the page fades as it folds. | Day turn 1142 to 1154, 1813 to 1821 |
| c | Company page arrives without its picture | Already fixed by join. No change. | Company 645 to 655 |
| d | Box heading cut off | Fixed: two lines. | Box 1307 onwards |
| e | "See the place" has an empty top third | Fixed. The art slot had an `EmptyView` fallback, measured 0 by 0 (logged), so it never loaded. With a sized slot the art still took about 4 s the first time, so it now starts when the map card opens. | Place page 2040 to 2070 |
| f | Launch shows "Level 1" and £0 | Already fixed by join. No change. | Company 421 to 426 |

For a: my earlier guess (`heading` not observed) was wrong. A log showed the right page was told to be on top, yet the screen kept the old one above. Why the stacking order is not followed is not known, so the fix no longer depends on it.

`MotionFlowTests` and `StoreWordsTests`: 19 tests, 0 failures. The tab test there was changed: it used to require the old page to stay fully visible.

### Not checked

- No real iPhone, and no Release build.
- `MotionFlowTests` passed again after the last changes to b and e; tabs, company and box were not filmed again after them.
- b was seen on the two report closes that lead to a question. A close back to Home by Continue did not occur.
- On the first of three days no report was visible before Home. I could not tell whether the recorder dropped it or the app did.
- e was checked on one rented building. Other places that use the same art slot were not looked at.

## next-build 99cd42ad8 (includes c14743864)

Debug build, iOS 27 simulator (iPhone 18 Pro), rich showcase game, 26 Dec. Films: day turn, tab switches, company open and close, a place on the map, opening a box. All five tests passed, with no crash report. Frame numbers are at 30 per second. Tab switches were recorded twice. Pictures are on the test Mac only.

### Faults

| Film | Frames | Fault |
|---|---|---|
| Tabs, both takes | Take 2: 1381 to 1390 (Home to Map), 1753 to 1764 (Phone to Store), 1847 to 1858 (Store to Phone) | Tapping a tab does not look like a slide. The old page shifts a little and stays on top, the new page shows only as a thin strip at one edge, then it replaces the old page in one frame, about a third of a second after the tap. The bar pill moves smoothly meanwhile. Drags slide correctly. In take 1 one switch (Home to Map, 1312) did fade in on top. |
| Day turn | 1816 to 1826 | Closing the report shrinks it into the Next day button as a hard-edged box: words cut in half over the bottom bar, "Decide" inside the button. Same as batch 44. |
| Company | 1381 to 1385 | The company page slides in with a blank brown band where its picture belongs. Same as batch 44. |
| Box | 1736 to 1990 | The heading is cut off: "You opened a Winter Gala Elite b..." Same as batch 44. |
| Map | 2070 | The "See the place" page (30 Walker Road) has an empty top third. A missing picture is my guess. Same as batch 44. |
| Map, Tabs | G 1250 to 1254 | A new message fades in over the company cards on Home and both texts show through. |
| Company | 1062 | At launch Home shows "Level 1" and "In the bank £0" before the real figures. |

Suspected cause of the tab fault, not proven: `Design/Components/MBTabHost.swift` `page(_:)` puts the incoming page on top with `zIndex(tab == travel.heading ...)`, and `heading` reads `target`, which `MBTabTravel.swift` marks `@ObservationIgnored`.

### Looked right

Next day: Home fades to the day picture, the date turns (2 to 3, 3 to 4 Feb), the report grows out of the button. Company page closes with a clean slide. Map card to "See the place" slides in (about 330 ms). Box: closed chest, card, then the prize page.

## Batch 44 (origin/claude/mac-fixes 7bf0ed0a2, includes batch 41)

Debug build, iOS 27 simulator (iPhone 18 Pro), rich showcase game, 25 Dec. No crash in eleven recordings or at launch. Frame numbers are at 30 per second. A, E, G and L were recorded twice; "A2", "G2", "L2" mean the second take. Pictures are on the test Mac only.

**Correction:** an earlier version of this file said the day report was dated one day ahead. That was wrong. The first take of film A lost a whole day to dropped frames. In the second take the date animation and the report dates agree (3, 4, 5 Feb).

### Faults

| Film | Frames | Fault |
|---|---|---|
| A, A2 | A 2023 to 2036, A2 1724 to 1737 | Closing the report shrinks it into the Next day button as a hard-edged box: words cut in half, drawn over the bottom bar, "Decide" showing inside the button. Seen in both takes. |
| E company | 1972 to 1985 | The company page slides in with a blank brown band where its picture belongs; the picture appears after the page has landed. |
| F store box | 2575 | The heading is cut off: "You opened a Winter Gala Elite b..." |
| L, L2 | L 2922, L2 1922 | On Profile, the company name is cut at both ends ("lbionstone Caf"). |
| L2 | 1783, 1866, 2041 | A message covers the second row of app icons on the Phone, and rows on Profile and My look. |
| G2 map | 2199 to 2259 | The page behind "See the place" (30 Walker Road) keeps its top third empty for the whole visit. A missing picture is my guess. |
| G, E2 | G 1642 to 1663, G2 1195 | A message fades in over the company cards on Home; both texts show through each other. |
| A, A2, F, G | A2 1211, F 1620 | At launch Home can first show "Level 1" and "In the bank £0", then the real figures. |

### Looked right

Next day: Home fades to the day picture, the date turns, the report fades in (A2 1512 to 1620). Home to Bank and back, edge swipe from Bank (K). Company page Today, Manage, Results and back (E2). Map card, "See the place" and Back, which lands on the card (G2). My look and edge swipe back to Profile (L2).

### Not proven or not filmed

- Home to Map looked like a one-frame cut (G 1663 to 1664) and Store to the box goes through black (F 2303 to 2310). The recorder drops frames when the Mac is busy, so both need a second take.
- Edge swipe was checked on five of the ten pages; the other five were not reached by the test.

## Batch 39 (origin/claude/mac-fixes 28b0cc7e3)

**Blocker: the app crashes at launch, so no film and no way-back row exists for this build yet.**

- Debug build, iOS 27 simulator (iPhone 18 Pro), rich showcase game (`-showcase -showcase-rich -ui-coach-off -ui-no-prompts`).
- Six crash reports between 17:17 and 17:48 on 25 Dec, from the walk test and from launching by hand.
- All are `EXC_BAD_ACCESS`, `KERN_PROTECTION_FAILURE` on the stack guard: the main thread runs out of stack while SwiftUI builds the first screen (95 to 236 frames).
- Where it tips over differs. Three: `MBTabBar.homeItem`, `Design/Components/MBTabBar.swift` 212 to 222. One: `MBTabBar.swift` 179. Two: deeper in the view tree, with `CoachAnchorKey.reduce` (`TutorialTours.swift` 18) on the stack.
- So the likely cause is that the root view tree is too deeply nested as a whole, not one line. This is a reading of the stacks, not proven.
- Not known: whether a Release build or a real iPhone crashes too. Debug builds use more stack.

All five walk tests failed waiting for Home. The last complete walk is next-build b789dc565 in `WAY_BACK.md`.
