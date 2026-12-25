# Movement (claude/w-m-motion)

Reference: `docs/mockups/approved-2026-12-25/MOTION.md` (D115). How to use it: `docs/built/MOTION_HOW.md`.
Not compiled, not seen on a phone or simulator. Checked: parse-check, import-check, design-guard, keep-guard, file_map.

## Coordinator's list (25 Dec)
| Item | State |
|---|---|
| Pages from Group light Home in the drawings (CLICKER motion 1) | No change needed: the bar keeps today's rule, the current tab stays lit and Back returns within it |
| Home dot against Phone number (CLICKER motion 2) | No change: today's single count stays; the dot follows the Home notes (home builder) |
| Move 8: answer must not fold into a Home row | Done: nothing folds into a row; decision popups already fade; `.mbRise` now fades on close. The choice and offer pages and their Back are the home builder's (`MOTION_HOW.md`) |
| Move 9: progress `/4`, not `/5` | Not built here (founding screen is the start builder's); written in `MOTION_HOW.md` |
| Fault 116, question mark beside a company's decision | Fixed, `MotionFlowTests.testADecisionCardNeverShowsABareQuestionMarkBesideItsSender` |
| Faults 193 and 234, Home lit on company pages | Not mine: company builder |
| Fault 247, soft building pictures | Not mine: looks builder |

## Built
| What | Where |
|---|---|
| What is pressed grows into the page and shrinks back | `Design/Motion/MBZoom.swift`, shared button styles, `CompanyRouteDestinations`, `mbScreen` |
| Closes from the left edge only; swipe-down and pinch off; step pages go one step | `Design/Navigation/SwipeBack.swift` (`ZoomGesture`) |
| Tapped tabs cross over 34 pt in their direction, no empty moment; dragged tabs as before | `MBTabHost` |
| The lit tab never goes dark halfway | `MBTabBar` |
| Day report grows out of the Next day button and folds back | `MBRise.swift`, `DayReportScreen` |
| Numbers count only when changed | `MBCountUp` |
| Tap lock after a move 0.25 s to 0.15 s | `MBInputGate` |
| Reduce Motion: routes not animated, short fade, Back not animated | `MBDepthFade`, `GameStore.setStack`, `MBHeader` |

The date turning on Next day is untouched.

## Fault package (docs/qa/screens34)
- Costs card and complaints keep the hidden list's height (company-overview-phone): fixed in `MBFold`, test `MotionFlowTests.testAFoldedAwayListTakesNoRoom`. The one-line rule "show all lines when only one is hidden" is the company builder's.
- No other movement fault found there.

## Changed rule
design-guard `drag-dismiss` now allows zoom in `Design/Motion/MBZoom.swift` only. It was added on 13 Dec when zooms were removed; D115 asks for them back.

## Differs from MOTION.md
- The pages use the iOS zoom, so the header grows with the page and the title does not travel on its own. Only the bottom bar stays still during a push.
- Not built: the map house lift (4), the shelf-to-stage picture (6), the founding push and progress line (9), the decision page folding into its row (8), placeholders (10). They live inside single screens.
- `NextDayCover` stays; the report's rise starts where its fade started.

## Not checked, check on the Mac
- Swipe-down and pinch are switched off by the names iOS gives its zoom gestures (`com.apple.UIKit.ZoomInteractiveDismiss…`). If a name differs, a grown page can be dragged shut.
- Edge swipe on a grown page with steps (company segment, manager page).
- Reduce Motion for pages a screen pushes itself: the push side still slides.
- Frame rate, and the report's grow over the date film.
- `MotionFlowTests` have not run.

## Most likely compile errors
`MBZoom.swift` (`matchedTransitionSource` configuration closure), `ZoomEdgeDelegate` in `SwipeBack.swift`.
