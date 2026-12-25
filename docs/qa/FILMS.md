# Films

## Batch 39 (origin/claude/mac-fixes 28b0cc7e3)

**Blocker: the app crashes at launch, so no film and no way-back row exists for this build yet.**

- Debug build, iOS 27 simulator (iPhone 18 Pro), rich showcase game (`-showcase -showcase-rich -ui-coach-off -ui-no-prompts`).
- Six crash reports between 17:17 and 17:48 on 25 Dec, from the walk test and from launching by hand.
- All are `EXC_BAD_ACCESS`, `KERN_PROTECTION_FAILURE` on the stack guard: the main thread runs out of stack while SwiftUI builds the first screen (95 to 236 frames).
- Where it tips over differs. Three: `MBTabBar.homeItem`, `Design/Components/MBTabBar.swift` 212 to 222. One: `MBTabBar.swift` 179. Two: deeper in the view tree, with `CoachAnchorKey.reduce` (`TutorialTours.swift` 18) on the stack.
- So the likely cause is that the root view tree is too deeply nested as a whole, not one line. This is a reading of the stacks, not proven.
- Not known: whether a Release build or a real iPhone crashes too. Debug builds use more stack.

All five walk tests failed waiting for Home. The last complete walk is next-build b789dc565 in `WAY_BACK.md`.
