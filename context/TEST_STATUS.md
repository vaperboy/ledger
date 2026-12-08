# Test levels and status

## Levels

| Level | What | Where | Who |
|---|---|---|---|
| 1 | `native/tools/parse-check.sh`, `python3 native/tools/ci/design-guard.py`, SQL syntax | Linux, seconds | every agent, before every push |
| 2 | Engine suites touched (`swift test --filter <Suite>`), SQL tests for changed migrations (`supabase/tests`), one Mac compile (`which=build`), at most one targeted Mac run (`only=<methods>`) | Linux + 1 Mac job | feature agent |
| 3 | Full proof (unit tests, accessibility audit, films), screens, all tour shards | Mac queue | integration owner only, on an integration ref |

The gate `native/tools/ci/level3_gate.py` refuses level 3 on other refs. Refs allowed: `native/tools/ci/level3-refs.txt`.

## Latest level 3

- Base `claude/sleepy-albattani-bibb6n` proof 47824926540: unit tests pass, audit 0 counted issues.
- Known: the audit only counts "Contrast failed" issues it can map to an element. The base has 180 unmapped ones; night/dayturn makes them mappable (367 counted). Cause not found yet.
- night/integ 326b3930 (main + access, navanim, productart, dashboard, cards, cosmetics, dayturn, home, supply, boxes, personas): build 47903222839 passed; screens 47905625344 passed; proof 47905614803: 371 unit tests pass, audit fails on 32 screens (Contrast failed/nearly passed, plus 78 "Element has no description" full-screen lines from the screen background picture, one page timed out), audit took 91 min so the 140 min job timed out before the films; tours 47905619840: all six shards fail (Startups tab gone from the bar, Group People and Home cut checks against the raised round button, factory beyond the first three Home rows, goals pill gone, Bank Home button, Store plans below the headline, T12 term sheet empty, T18 box Skip). Tour and accessibility fixes after 326b3930 are not run yet.
- night/integ 697b7f7f: screens 47942564857 pass; tours 47963836985 all shards pass; engine 256/0 (Linux); proof still fails on the contrast audit (owner chose to ship build 16 without it).

## Reading results

- Failure lines: `gh api repos/vaperboy/ledger/actions/jobs/<id>/logs | grep -E "error:|Z FAIL |steps: |Executed"`
- Measure CI waste: `python3 native/tools/ops/ci_report.py --since <date>`
