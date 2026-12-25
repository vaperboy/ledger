# World economy

## What read the per-save economy before (audit, 24 Dec)

| Value | Thrown in | Read by | Online now |
|---|---|---|---|
| phase, weeks left | `WorldWeek.economy` | news, commodity boom demand | server |
| demand | `WorldWeek.economy` | company demand, wages, lending losses, late payers, property vacancy, franchise, brokers, stocks, private equity, rivals | server: home value in `state.economy.demand`; company sales and new wages use the company's country |
| inflation, price index | `WorldWeek.economy`, state money (`GovernmentBridge`) | nearly every price | rate from the server, the index still compounds per save |
| policy rate | `WorldWeek.economy`, month end | loans, overdraft, savings, credit demand, stocks, property | server (home country) |
| exchange rate | `MonthEnd` drift | `ExchangeRates` in prices, wages, luxury, perks, football, franchise | server, held within 0.9 to 1.1 per currency |
| fuel | `CommodityMarket` | vehicle running, trades with the fuel trait | server goods price of fuel in the home country |
| oil, salmon, materials, power | `CommodityMarket`, `EnergyMarket` | energy, fish farms, construction | still per save |
| freight, housing | `WorldWeek`, `SpecialEvents` | shipping trades, property | still per save |
| city rivals (`mk`) | `WorldWeek.competitors` | competition in every city | still per save computer companies |

## Server (migration 0280)
- One row per country in `private.economy`, one step a day (job `economy`). A step is read as one game week.
- Phases: boom, steady, slowdown, recession. The next phase is chosen 14 steps ahead; recession only follows slowdown. Spending moves at most 1 point a step, between 0.85 and 1.08; recession aims at 0.875.
- Player and fake player activity: goods sales (server trades), wages (employment contracts held on the server), buildings (holding registrations). Per linked account capped a week, at least 5 accounts, at most 3 points of pull. Lending is not counted: the server holds no verified loans.
- World events: drought, strike, shortage. They cut the computer supply in the goods market for that country.
- Goods market: the same price system. Its household demand follows spending and wages in the country; a made good's price follows its inputs and fuel.
- Read: `world_economy()`.

## Game
- The first online refresh switches the save to the shared values (`SharedEconomy`); the dice for phase, spending, inflation, interest and exchange rates stop. With no server answer it keeps the last value, or starts steady.
- World page: country rows show the mood and one reason; the country page shows the economy, reasons, events and the biggest price moves.

## Trade between countries
- Built for selling abroad (migration 0281, `TradeRoutes`, `ExportSales`); rules in MARKET_RULES.md.
- Words about time are real time: one server step is one real day.

## Recession by trade
- Demand falls by the trade's sensitivity (`SENS` in balance.json, a trade entry overrides its family) times 12.5%: 5.6% (grocery, dental) to 15% (nightclub, casino, travel, fun, car dealer). Tested in `RecessionSalesTests`.
- Sales fall less or not at all while a trade turns customers away because it is full.

## Not built
- Imports priced from the shared freight and duty table (they keep the import markup).
- City rivals replaced by fake players.
- "What it means for you" in money, the Trade and News tabs of the mockup.
