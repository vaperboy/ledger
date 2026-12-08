# Stage 1: one account, one set of books, one loan book, one tax

Owner rules: `PLAYER_IS_COMPANY.md` (F1, F5, F6 and the follow-up decisions). Data model: `PLAYER_COMPANY_MODEL.md`.

Each step runs on its own branch `engine/stage1-<topic>` cut from `engine/player-company` and is merged back when its engine tests are green. Every step removes its keys from `legacyKeysStillAllowed` in `CompanyModelContractTests`. The app must keep compiling: screens that read a removed field switch to the nearest new read (activity figures or player books) without redesign; the real screen work is stage 6.

## 1a. Books (branch engine/stage1-books)
- New `PlayerBooks` on `GameState`: week, month, year, last year, all time, by category. Every booking goes there.
- Each booking may carry a business tag. Per business the engine keeps `ActivityFigures` (same periods, same categories, units and customers). They are figures, never money: sales and estimated profit for F1 come from them.
- `Payments.companyPays` and `companyReceives` move money only on the player and book to `PlayerBooks` plus the tagged `ActivityFigures`. Monthly history moves to the player; per business keeps activity history.
- Delete: company `cash`, `retainedCash`, `transactions`, `AccountingLedger` per company, `mirrorCash`, `CashHolder.company`, the `pool` save flag.
- Contract keys removed: cash, sur, tx, led, bk, hist.

## 1b. Payables and receivables (branch engine/stage1-bills)
- Bills owed and money owed move to the player, tagged by business. Wage shortfall and unpaid months become player-level.
- Contract keys removed: pay, recv, f30, invb, wageShort, unpaid, negW.

## 1c. Loans (branch engine/stage1-loans)
- One loan book on the player. No business loans, no guarantees, no `companyID` on a loan. Lending limits come from the player's net worth and income.
- Contract keys removed: loanCall, eqL (equipment finance becomes a player loan secured on the unit).

## 1d. Tax (branch engine/stage1-tax)
- One yearly income tax on the player's profit at home-country rates; businesses abroad are taxed at home. Wealth tax stays where the home country has it. No corporate tax, no per-business loss carry-forward, no special trade rates on a business.
- Rates tuned so a typical player pays about the same total as before (BalanceProbe before and after).
- Contract keys removed: lossCarry, lc0, ytdP, taxAcc, taxDue, taxDueW, taxPrev.

## 1e. Failing to pay (branch engine/stage1-failure)
- A business never goes bust on its own. The player gets 4 weeks of grace when they cannot pay, then the bank sells idle things first (unused stock, equipment, empty buildings) and running businesses last, until the debt is paid.
- Delete company failure, creditors and `sellToCreditors`.

## Left for later stages
- own, capital, inj, ownNet, dp27: stage 8 (venture companies).
- mgrWage, mgrBonus: stage 2 (the manager becomes a staff contract).
