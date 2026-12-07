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
- night/integ: pending (run ids go here).

## Reading results

- Failure lines: `gh api repos/vaperboy/ledger/actions/jobs/<id>/logs | grep -E "error:|Z FAIL |steps: |Executed"`
- Measure CI waste: `python3 native/tools/ops/ci_report.py --since <date>`
