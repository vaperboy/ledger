# Project context

Ledger: native SwiftUI business simulation for iOS 18+.

- Engine: `native/Engine` (pure Swift package, double-entry ledger, every game rule). Tests run on Linux.
- App: `native/App/Ledger` (thin SwiftUI views over `GameStore`). Compiles only on macOS CI (runner `xcode-27`).
- Server: Supabase project `ktcjbitrwuieuxthrqhu`, SQL in `supabase/migrations` (forward-only, never edit a deployed one), SQL tests in `supabase/tests`.
- Art: `native/App/Ledger/Resources` (product cells: `art/cells/products/manifest.json`; cosmetics: `Content/art/`).

Read only what the task needs. Start from:
- Rules and commands: `CLAUDE.md`
- Layout of the code: `ARCHITECTURE.md`, `native/README.md`
- Live state: `context/CURRENT_STATUS.md`, `context/TASK_BOARD.md`
- Why things are the way they are: `context/DECISIONS.md`
- Test levels and latest results: `context/TEST_STATUS.md`
- How to hand work over: `context/HANDOFF.md`
