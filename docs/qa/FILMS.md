# Films

## Batch 44 (origin/claude/mac-fixes 7bf0ed0a2, includes batch 41)

Debug build, iOS 27 simulator (iPhone 18 Pro), rich showcase game, 25 Dec. No crash in seven films or at launch. Frame numbers are at 30 per second in the film named. Pictures are on the test Mac only.

### Faults seen in the frames

| Film | Frames | Fault |
|---|---|---|
| A next day | 1992, 2030 | The day report is headed "Thursday 4 Feb". Home shows 2 Feb before it and 3 Feb after it, with the same bank balance as the report. |
| A next day | 2023 to 2036 | Closing the report shrinks it into the Next day button as a hard-edged box: words cut in half ("daily goals chang", "ns wants a specia"), drawn over the bottom bar, and "Decide" shows inside the button. |
| A next day | 2034 to 2045 | The question page slides in straight after the report closes, with no rest on Home. |
| E company | 1972 to 1985 | The company page slides in with a blank brown band where its picture belongs; the picture appears after the page has landed. |
| F store box | 2575 | The heading is cut off: "You opened a Winter Gala Elite b..." |
| L my look | 2922 | On Profile, the company name is cut at both ends ("lbionstone Caf"). |
| G map | 1642 to 1663 | A message fades in over the company cards on Home; both texts are readable through each other. |
| A, F, G | A 1941, F 1620, G 1559 | At launch Home first shows "Level 1" and "In the bank £0", then the real figures. |

### Seen, but the recorder dropped frames, so not proven

- Home to the day report (A 1985 to 1986) and Home to Map (G 1663 to 1664) look like hard cuts with no movement, and no date animation was captured. The report was on screen 3.6 s or more by the test log and 1.1 s in the film.
- Store to the box (F 2303 to 2310) goes through a black screen.

### Looked smooth

Home to Bank and back, the edge swipe back from Bank (K 1806 to 1812, 2064 to 2072, 2180 to 2200). Company page back to Home (E 2244 to 2252).

### Not filmed yet

Three days in a row (the test stopped after one: the report's controls changed), a company's Manage and Results, a place page from the Map and back, My look itself, edge swipe on five of the ten pages.

## Batch 39 (origin/claude/mac-fixes 28b0cc7e3)

**Blocker: the app crashes at launch, so no film and no way-back row exists for this build yet.**

- Debug build, iOS 27 simulator (iPhone 18 Pro), rich showcase game (`-showcase -showcase-rich -ui-coach-off -ui-no-prompts`).
- Six crash reports between 17:17 and 17:48 on 25 Dec, from the walk test and from launching by hand.
- All are `EXC_BAD_ACCESS`, `KERN_PROTECTION_FAILURE` on the stack guard: the main thread runs out of stack while SwiftUI builds the first screen (95 to 236 frames).
- Where it tips over differs. Three: `MBTabBar.homeItem`, `Design/Components/MBTabBar.swift` 212 to 222. One: `MBTabBar.swift` 179. Two: deeper in the view tree, with `CoachAnchorKey.reduce` (`TutorialTours.swift` 18) on the stack.
- So the likely cause is that the root view tree is too deeply nested as a whole, not one line. This is a reading of the stacks, not proven.
- Not known: whether a Release build or a real iPhone crashes too. Debug builds use more stack.

All five walk tests failed waiting for Home. The last complete walk is next-build b789dc565 in `WAY_BACK.md`.
