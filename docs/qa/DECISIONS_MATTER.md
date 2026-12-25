# Do decisions matter, and can a first company earn?

Engine probes only (Linux, release build). Nothing here was compiled or run on a Mac.

## First company, 26 weeks

UK, six seeds, founded the way the app founds a first company (savings start, default choices).

- Default: the founding choices, staff who leave are replaced, the owner attends daily.
- Careful: default, plus flyers and mail, plus every item the team can sell.
- Careless: price 30% high, the full standard team, heavy marketing, no attention.

Each cell: profit over 26 weeks / profit over the last three months (seeds that were profitable in those months). Money is in the engine's base unit.

| Trade | Default | Careful | Careless |
|---|---|---|---|
| bakery | -90k / -59k (0/6) | -92k / -86k (0/6) | -209k / -209k (0/6) |
| barber | -33k / -35k (0/6) | -41k / -35k (0/6) | -50k / -37k (0/6) |
| boutique | -110k / -64k (0/6) | -107k / -52k (0/6) | -129k / -97k (0/6) |
| cafe | -66k / -53k (0/6) | -50k / -35k (0/6) | -58k / -54k (0/6) |
| carclean | -23k / -16k (0/6) | -28k / -20k (0/6) | -3k / -10k (1/6) |
| cleaning | -125k / -92k (0/6) | -105k / -75k (0/6) | -171k / -141k (0/6) |
| cons | -6k / -12k (0/6) | -13k / -15k (0/6) | -20k / -16k (0/6) |
| foodtruck | -46k / -22k (0/6) | -56k / -45k (0/6) | -102k / -102k (0/6) |
| handy | +12k / -4k (3/6) | +16k / -10k (1/6) | -14k / -5k (0/6) |
| kiosk | -26k / -12k (0/6) | -24k / -8k (0/6) | -81k / -41k (0/6) |
| mktg | -49k / -34k (0/6) | -50k / -31k (0/6) | -63k / -44k (0/6) |
| pets | -25k / -21k (0/6) | -36k / -43k (0/6) | -107k / -68k (0/6) |
| photo | +9k / +1k (3/6) | -15k / -13k (0/6) | +0k / -6k (1/6) |
| tutor | +3k / -4k (3/6) | +9k / -5k (2/6) | -41k / -1k (3/6) |
| webdev | +9k / -4k (1/6) | +26k / +2k (4/6) | -21k / -12k (3/6) |
| webshop | -63k / -71k (0/6) | -64k / -73k (0/6) | -119k / -77k (0/6) |

**The aim is not met.** Default play loses in most trades, and careful play is not clearly better.

## Why bakery loses

1. The founding opens the business with only its first item on sale. For bakery that cuts demand to about 54%.
2. A new shop's awareness is about 10 of 100, which multiplies demand by about 0.32. It grows over a year.
3. With the minimum team the owner works alone. Demand is scaled down again for the missing counter staff, and capacity is what one person can do (about 116 to 130 items a week).
4. Rent and fixed overhead are charged in full from week one. Rent alone is about half of takings.

Tried on copies of the data files, none of which made bakery profitable (26-week profit, default play):

| Change | Bakery | Cafe |
|---|---|---|
| As it is | -90k | -66k |
| Every sellable item on sale | -86k | -58k |
| First-year demand boost 2.0 instead of 1.25 | -79k | -49k |
| First-year demand boost 2.6 | -75k | -49k |
| Bakery floor space 70 m2 instead of 100 (items on) | -61k | |
| Bakery floor space 45 m2 (items on) | -35k | |

No fix is in the code. It needs demand, capacity and fixed costs tuned together, with the starter and balance guards re-run at each step.

## Decision rules on this branch

One commit each, so any one can be left out:

| Commit subject | Effect |
|---|---|
| Rule: the spot changes how price sensitive customers are | Prime spot: price sensitivity x0.81, reference price x1.13. Poor spot: x1.11, x0.93 |
| Rule: premium suits a prime spot and cheap a poor one | Positioning at 1.6 times the ticket: demand x1.28 prime, x0.88 poor |
| Rule: staff paid under the going rate and their ask get less done | Down to x0.8 output |
| Rule: project jobs are valued at the owner's price | Electrician low/fair/high price was 1.96M/1.83M/1.63M, after 1.17M/2.05M/3.01M |

A before-and-after table over all trades does not exist yet. The full table in the session report was measured with the rules on, before the merge of claude/next-build and claude/w-x-balance. "Before" runs cover 15 trades only.

## Run it again

- `LEDGER_FIRST_OUT=<file> swift test -c release --filter FirstCompanyProbeTests`
- `LEDGER_DECISIONS_OUT=<file> swift test -c release --filter DecisionsMatterTests/testPrintDecisionTable`

## Guards on the merged branch

- Pass: BalanceGuardCityTradesTests, StarterBalanceTests, StaffPayYearTests and the decision tests.
- Fail: `BalanceGuardTests.testCapitalHeavyTradesEarnModestReturns`. Boutique loses 11.9% a year; the limit is 10%.
- The boutique result is seed-for-seed the same with the four decision rules removed. It was -9% before claude/next-build and claude/w-x-balance were merged in, so it came with the merge. It is not fixed here.
