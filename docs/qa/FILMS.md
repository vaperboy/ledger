# Films

## Batch 39 (origin/claude/mac-fixes 28b0cc7e3)

**Blocker: the app crashes at launch, so no film and no way-back row exists for this build yet.**

- Debug build, iOS 27 simulator (iPhone 18 Pro), rich showcase game (`-showcase -showcase-rich -ui-coach-off -ui-no-prompts`).
- Five crash reports: four from the walk test (17:17 to 17:38 on 25 Dec) and one from launching by hand (17:47).
- `EXC_BAD_ACCESS`, `KERN_PROTECTION_FAILURE` on the stack guard, about 100 frames: the stack runs out while Swift works out a view type (`swift_getTypeByMangledName`).
- App frames on the stack: `MBTabBar.homeItem(width:raised:lit:shades:)`, `native/App/Ledger/Design/Components/MBTabBar.swift` lines 212 to 222, called from `MBTabBar.content(width:)` line 130.
- Not known: whether a Release build or a real iPhone crashes too. Debug builds use more stack.
- Likely fix (not tried): split `homeItem` into separate `View` structs so each type is shallower.

All five walk tests failed waiting for Home. The last complete walk is next-build b789dc565 in `WAY_BACK.md`.
