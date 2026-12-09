# Stage 2: the player owns every building, machine, vehicle and contract

Starts when step 1a (books) is merged, because both touch `GameState` and `Company`. Owner rules: `PLAYER_IS_COMPANY.md`. Data model: `PLAYER_COMPANY_MODEL.md`.

## 2a. Holdings registry (branch engine/stage2-holdings)
- `Holdings` on `GameState`: plots, buildings (`Property.Building`), equipment units, vehicles, stock lots (`Production.StockLot`), employment contracts. Each has an id, an `OwnerRef` and an optional `usedBy` business id.
- Read helpers: what a business uses; what is idle (nothing uses it); net worth (assets at market value plus cash minus debts).
- No business stores an asset. A business only points to what it uses.

## 2b. Premises (branch engine/stage2-premises)
- Each business's `prem` becomes a building in Holdings, owned by the player or leased from another owner (`PlayerMarket.Lease`).
- The generated places-to-rent list and made-up landlord names are deleted; until stage 4 wiring, a new business takes premises from a computer player's rent listing.
- Contract keys removed: prem.

## 2c. Equipment and vehicles (branch engine/stage2-equipment)
- `eq`, `units`, `lease`, `veh`, `stk` move to Holdings. Capacity and quality read what the business uses.
- Equipment finance became a player loan in stage 1c.
- Contract keys removed: eq, units, lease, veh, stk.

## 2d. Staff (branch engine/stage2-staff)
- Every employee is an employment contract held by the player and assigned to a business or to head office. Payroll is one player payroll.
- The manager becomes a staff contract with a role; one manager per business; board and group delegation levels are deleted.
- Selling a business moves its contracts to the buyer.
- Contract keys removed: staff, mgrWage, mgrBonus.

## Order
2a first. Then 2b, 2c and 2d in parallel on separate branches, since they touch different keys; each rebases onto the latest engine/player-company before merging.

## 2e. Delegation levels (branch engine/stage2-delegation)
- Remove the board and group delegation levels above a business manager: ManagerBoards, ChainHierarchy, HierarchyHiring, CEO and director ranks, decisionChain, TeamOverview and their screens. One manager per business stays.
- Their tests go together with the removed feature.
