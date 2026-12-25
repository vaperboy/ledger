# Golden save: why it changed

`native/Engine/Tests/LedgerTests/Golden/save_native_v26_cafe.ledgersave` is what the engine writes after twelve weeks with one cafe. It is only replaced when every value that differs is explained here.

## 25 Dec 2026, batch 42

307 values differ from the file of 9d0fc4429. Cash is the same to the last decimal (20001605726.96843), and so are the wages, sales, taxes and stock. The generator wrote the same file twice.

| What differs | Cause |
|---|---|
| "Filings and bookkeeping" is "Bookkeeping" in the bank list and the books | 3f08d6494, one cost had two names (docs/qa/screens34/bank-insurance-records.md) |
| "Marketplace purchase" is nine lines such as "Salmon bought"; six lines fewer, same sum | 3f08d6494, the bank list says what was bought |
| `miles/bp` is new: the best profit so far | 3f08d6494, records page |
| "No answer in time" is no longer a bad event, unless the question was serious; it leaves the period reports, which list good and bad events | f806a9149, quiet lapses |
| Special orders say "orders" instead of "units" | f806a9149, orders in plain words |
| World Bank is Meridian Union Bank | 1fc759dec, no real bank names |
| The index fund moves on the same day as the World Index: `pxH`, `fundH`, `fundPx` | 1fc759dec, listed fault 1 and 2 in docs/qa/screens34/invest-auctions-rentals.md |
| One day stamp of sold products: 84 instead of 77 | 7861c5562, product days counted one way |
| An empty list of shared rent is no longer kept | 903451b8f |
| The two sold-out counts `so` were already in the file | 7861c5562 and 9d0fc4429 |

## 25 Dec 2026, batch 38

1,447 values, all from the owner's rule that a company without a manager is not restocked by itself (b8219302c).
