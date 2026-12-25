# Computer-run companies: what exists, what is shared, what is not

25 December 2026. Branch `claude/w-t-townsfolk`. SQL tests and engine tests ran on Linux. The app is **not compiled**.

## Is the helper's report right?

Partly. The server already had one shared set; the save has a second one of its own.

## On the server before this work

| What | Where | Shared |
|---|---|---|
| 46 computer players, two per country, as real profiles (name, level, weekly run) | `private.computer_players`, 0111 to 0114, 0141 | yes |
| Their goods, machine and building listings; buying under reference price | `cp_run` | yes |
| Places on the city map, filled up to 45 percent | `private.city_fake`, `city_fill_one` | yes |
| One row each on the leaderboard (net worth only) | `leaderboard_entries` | yes |
| Old bots, bot companies, supplier fillers | 0017, 0071 to 0078, retired by 0115 | gone |
| Computer tenants, guests, buyers of player listings, job seekers | none on the server | - |

Filling Oslo never finished in a local test: every plot recounted every earlier company for every trade.

## In the save (engine), before and after

| What | Where the player sees it | Online now | Offline and guest |
|---|---|---|---|
| Rival companies in your trade and city (`Competitors`) | Market, rankings lines, customer share, events | **read from the server's shared list** | as before |
| Computer sellers, landlords, suppliers, buyers (shown as "Government") | Marketplace goods, premises, supplier list | per save | per save |
| Computer investors and share holders (ventures) | Pitch, shares | per save | per save |
| Tenants, guests and job seekers | AirStay, Team | per save | per save |
| City stand-in without a server | Map | not used | per save |

## Where each place reads from now

| Place | Townsfolk appear | Same for every player |
|---|---|---|
| Map | yes, up to the existing fill share | yes |
| Rankings | net worth and trading result | yes |
| Marketplace | the 46 traders only | yes |
| AirStay | rent published player homes | yes |
| Auctions and sealed bids | they do not bid | yes |
| Profile page | name, face, level, places, one line of trades | yes |
| Chat | never; no last seen | yes |
| Service jobs | post, bid, answer after 2 to 22 hours | yes |
| Goods orders offered to them | answered after the same delay, paid from their cash | yes |
| Customers on a street | places count as neighbours (`rememberCityNeighbours`, already fed by the map) | yes |
| Job market | no (staff are per save; `city_job_market` counts players only) | - |

## Limits (`city_rules`)

| Rule | Value |
|---|---|
| `townPerCountry` | 24 owners per country (2 traders, 22 townsfolk) |
| `townWeeklyAllowance` | 20 000 (game money) per townsfolk per week |
| `townCashCeiling` | no allowance above 200 000 held |
| `townPlayerWeekCap` | at most 30 000 a week from townsfolk to one player for jobs and goods |
| `townJobWaitHours` | players have 12 hours before townsfolk bid on a job |
| `townRentWaitHours` | a home is listed 24 hours before townsfolk rent it |

Renting: rent at most 1.1 times reference, three months in hand, one townsfolk tenant per landlord. Rent is taken from the tenant's cash.
Townsfolk never take government jobs, never buy places from players and never outbid a player in the last minute.

## Still two worlds or not the same as a player

- Everything marked "per save" above. My rival is now yours; my government seller, tenant and job seeker are not.
- Rivals update at the save's week turn, from the list fetched at start.
- The 46 traders keep their older money rules: a large starting cash and an emergency restock of a good nobody sells.
- Townsfolk pay no city rent on the places they hold.
- A friend request to one stays unanswered.
- Trader net worth on the board is in local currency, as before.
- `docs/terms.html` says it twice ("run by the game" and "computer-controlled players"). The owner asked for once; not edited.
- The terms line is also in the Rankings help.

## Before this goes live

Migrations 0475 to 0480 are not applied. The townsfolk are created by the hourly city job, only in countries where the computer players have been seeded. The first fill of a large city takes about a minute.
