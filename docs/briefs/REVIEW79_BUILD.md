# Building the owner's review (build 79)

The owner called build 77 garbage because pages were guessed, half made and drawn twice. They reviewed the game page by page. You build exactly what they picked, in your part only.

Read first: docs/HOW_MAGNATE_MUST_BE.md (the owner's rules on one page: they win over drawings and code), CLAUDE.md, docs/DESIGN_DECISIONS.md D121 to D132 (git show origin/claude/ecstatic-brahmagupta-454xy4:docs/DESIGN_DECISIONS.md), native/plans/GAME_MAP.md, native/plans/FILE_MAP.md for your files.
From the branch claude/ecstatic-brahmagupta-454xy4 (git fetch it, read with git show, or check the folders out without committing them): docs/qa/OWNER_BOOK_ANSWERS.md, docs/qa/REVIEW_GAPS.md (differences and work per page), docs/mockups/owner-review/ (the picked drawings: open every one of your pages and look at it).

Order of truth: the owner's words, then their pick, then D131/D132, then REVIEW_GAPS. Where a drawing shows something the owner removed, leave it out.

Rules
- One page and one way in per feature. When a page replaces another, delete the old page, its route and its strings, and log it in native/plans/REMOVALS.md. Never drop a working function: move it where the decision says, or behind one row on the same page. Hidden features go through LaterFeatures.
- Real rules only: every number, name and button works against the engine. No invented people, offers or placeholder text. No button that does nothing.
- Use the shared components in native/App/Ledger/Design. Colours follow the player's backdrop through MBInk and mbText, never a fixed surface. Nothing wider than the phone, nothing cut off at large text, no empty halves.
- Plain words a 10-year-old knows. No code comments. Files over 600 lines are split when you work in them.
- Old saves must open and keep money, things and running deals. Every engine rule change gets a test that fails before and passes after. Weaken or delete no test.
- Database changes: write the next free migration in supabase/migrations with a test in supabase/tests. Never apply it, never touch the live server.
- Stay inside your part's files. If you need a shared file (GameStore, routes, MBIcon, LaterFeatures), make the smallest possible addition.
- Not yours: starting a company and Battle Pass (drawings are not approved yet), the character art, uploads, main.

Finish
- Compile through GitHub: gh workflow run native-ios.yml --ref <your branch> -f which=build. One background watcher, no polling loop. If a job says it was not acquired by a runner, re-run it. Do not start picture, film or full test runs; the coordinator does.
- Engine tests on Linux: native/tools/install-swift.sh, then only the suites you touched, plus golden and old save suites if you changed the engine.
- Before every push: python3 native/tools/ci/design-guard.py, native/tools/parse-check.sh, python3 native/tools/ops/file_map.py.
- Commit after every finished page and push to your own branch (no force push). Merge origin/claude/next-build before your last compile.
- Write docs/built/review-<part>.md: per page: done as drawn, or what differs and why, what was removed, what is not checked. Say nothing works unless a test or compile showed it.
- Commit messages end with:
Co-Authored-By: Claude Opus 5.6 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01NCfzHWMfwnYRYTVRfQcaa4
