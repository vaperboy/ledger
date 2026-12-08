# Player is the company: data model

The decisions behind this page are in `PLAYER_IS_COMPANY.md` ("Decided by the owner").

## Owners
- **Player**: one account. Holds cash, the loan book, payables, receivables, the books (week, month, year, last year, all time), the tax year, and every asset.
- **Computer player**: a player. Same record, same actions, same rules, run by a policy driver. Not marked anywhere a player can see.
- **Venture company** (F12): an owner with its own account, owned by players through shares. Same record as a player, plus a cap table. The only owner that is not a person.

Every money movement names one owner. Nothing else holds money.

## Assets (owned by exactly one owner)
| Kind | Holds | Used by |
|---|---|---|
| Building | country, city, size, value, condition | at most one business, or rented out |
| Equipment unit | model, condition, value | at most one business |
| Vehicle | model, condition, value | at most one business |
| Stock lot | good, quantity, unit cost | a business, or listed for sale |
| Employment contract | person, role, wage, start week | one business, or head office |

An asset has an `owner` and an optional `usedBy` business. A business never owns.

## Business (a label)
- id, owner, trade, name, brand, status (setup, open, closed), prices, opening hours, settings.
- Points to the buildings, equipment, vehicles, stock lots and contracts it uses.
- Capacity, quality and demand are computed from what it uses.
- A chain is one business with several buildings (F11).
- Activity figures: customers, units sold, sales, and an estimated profit (F1). The estimate is read from the owner's books for entries tagged with the business. It is never stored as money on the business.

## Books and tax
- Every booking: owner, week, category, amount, and an optional business tag.
- One income tax per year on the owner's profit at home-country rates (F5). Businesses abroad are taxed at home.
- Venture companies follow the same tax rule under their own home country.

## Contracts between owners
| Contract | Parties | Rules |
|---|---|---|
| Listing | seller, item, price | price within a band around the market price, small sales fee (F9) |
| Sale | seller, buyer, items | assets change owner; a business sale moves its contracts and lease (F3, F4); loans stay with the seller |
| Lease | landlord, tenant, building | monthly rent, fixed term, one month notice, eviction after two missed payments, no sub-letting (F10) |
| Franchise | brand owner, franchisee | royalty share, brand standards (F11) |
| Share | venture, holder, percent | dividends paid from the venture's account (F12) |

## Failing to pay
Grace period of a few weeks, then the bank sells the owner's assets until the debt is paid (F6).

## Scores
Levels, rankings, goals and the season pass use net worth: assets at market value plus cash, minus debts (F14).

## Finish line
`CompanyModelContractTests` lists the money and owned-asset keys a business may still carry. Each stage removes keys from that list. The rebuild is done when the list is empty.
