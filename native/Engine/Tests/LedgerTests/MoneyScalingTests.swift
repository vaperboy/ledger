import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation
@testable import Property

final class MoneyScalingTests: XCTestCase {
    func newGame(_ code: String) throws -> GameEngine { try GameEngine.newTestGame(countryCode: code, playerName: "T", seed: 7) }

    func testLimitsAreSensibleMultiplesOfTheLocalWageInEveryCountry() throws {
        let book = try CountryBook.bundled()
        XCTAssertEqual(book.countries.count, 23)
        for c in book.countries {
            var e = try newGame(c.code)
            let wage = c.medianMonthlyWage
            XCTAssertGreaterThan(wage, 0, c.code)
            let loanPerPriceLevel = c.startLoan / c.costIndex
            XCTAssertTrue((100_000...260_000).contains(loanPerPriceLevel), "\(c.code): start-up loan is \(loanPerPriceLevel) at the reference price level")
            e.update { s, _, _ in s.loans.removeAll() }
            let offer = e.loanOffer(kind: "cons", amount: 0)
            let months = offer.maximum / wage
            XCTAssertTrue((30...80).contains(months), "\(c.code): the unsecured loan offer is five times a median yearly income, here \(months) median monthly wages (\(e.homeCurrency.amount(offer.maximum)))")
            let od = e.state.overdraftLimit / wage
            XCTAssertTrue((0.1...6).contains(od), "\(c.code): overdraft limit is \(od) median wages")
            let big = Delegation.ownerOnlyAbove(e.state, data: e.data)
            let ref = 5_000_000.0
            XCTAssertEqual(big / ref, c.costIndex, accuracy: 0.05 * c.costIndex, "\(c.code): group threshold \(big)")
        }
    }

    func testLoanIncomeFloorFollowsTheMedianWage() throws {
        let book = try CountryBook.bundled()
        for c in book.countries {
            XCTAssertEqual(Banking.assumedIncomeMonths * c.medianMonthlyWage, 380_000 * c.wageLevel, accuracy: 1e-6, c.code)
            XCTAssertEqual(c.medianMonthlyWage, ReferenceEconomy.medianWage * c.wageLevel, accuracy: 1e-9)
        }
        let poor = try newGame("PL"), rich = try newGame("CH")
        let a = poor.loanOffer(kind: "cons", amount: 0).maximum / (try CountryBook.bundled()["PL"]!.medianMonthlyWage)
        let b = rich.loanOffer(kind: "cons", amount: 0).maximum / (try CountryBook.bundled()["CH"]!.medianMonthlyWage)
        XCTAssertEqual(a, b, accuracy: 0.6 * max(a, b), "offers should be comparable in months of wages: PL \(a), CH \(b)")
    }

    func testGaragePricesFollowTheCountrysPriceLevel() throws {
        let book = try CountryBook.bundled()
        let no = try newGame("NO"), us = try newGame("US")
        for look in GarageLook.allCases where look != .simple {
            let a = no.garageLookPrice(look, for: "none"), b = us.garageLookPrice(look, for: "none")
            XCTAssertNotEqual(a, b, look.rawValue)
            XCTAssertEqual(a / book["NO"]!.costIndex, look.basePrice, accuracy: look.basePrice * 0.05)
            XCTAssertEqual(b / book["US"]!.costIndex, look.basePrice, accuracy: look.basePrice * 0.05)
        }
        XCTAssertNotEqual(no.homeCurrency.scaledPrice(HomeParking.extensionBase), us.homeCurrency.scaledPrice(HomeParking.extensionBase))
    }

    func testTheFundingSaleExampleKeepsItsSizeInEveryCurrency() {
        func example(target: Int, land: Int) -> Int {
            CityFunding(fundingID: "f", kind: "mill", label: "Old mill", placeID: "p", target: target, minPledge: 10, raised: 0,
                        status: .open, expiresAt: 1, readyAt: nil, funders: [], stateShare: 0, owned: true, owner: nil, mine: false, audience: .open, ventureID: nil,
                        landValue: land).saleExample()
        }
        XCTAssertEqual(example(target: 300_000, land: 100_000), 500_000)
        XCTAssertEqual(example(target: 3_000_000, land: 1_000_000), 5_000_000)
        XCTAssertEqual(example(target: 300_000_000, land: 100_000_000), 500_000_000)
    }

    func testFinesAndThresholdsScaleWithThePriceLevel() throws {
        let book = try CountryBook.bundled()
        let ch = book["CH"]!, br = book["BR"]!
        XCTAssertGreaterThan(ch.costIndex, br.costIndex)
        let curCH = Currency(country: ch, rates: ExchangeRates()), curBR = Currency(country: br, rates: ExchangeRates())
        XCTAssertGreaterThan(curCH.scaledPrice(6000), curBR.scaledPrice(6000))
        XCTAssertEqual(curCH.scaledPrice(6000) / ch.costIndex, 6000, accuracy: 6000 * 0.05)
    }
}

final class MoneyLiteralLintTests: XCTestCase {
    static let allowed: [String: [String: String]] = [
        "Figures.swift": ["2212": "unicode escape of the minus sign, not money"],
        "ProductArt.swift": ["2019": "unicode escape of a typographic apostrophe, not money"],
        "SeasonPass.swift": ["100_000": "experience points, not money"],
        "PropertyInsurance.swift": ["1_000_003": "random seed mixing prime, not money", "7_919": "random seed mixing prime", "104_729": "random seed mixing prime"],
        "VentureFounding.swift": ["1_000_000": "number of founding shares, not money"],
        "Country.swift": ["56000": "ReferenceEconomy: the reference economy's own numbers", "2500": "ReferenceEconomy", "330000": "ReferenceEconomy"],
        "Currency.swift": ["1000": "rounding steps of nicePrice", "5000": "rounding steps", "10000": "rounding steps", "50000": "rounding steps", "100000": "rounding steps", "0142": "unicode escape of a currency sign, not money"],
        "TradeRoutes.swift": ["86_400": "seconds in a day, not money"],
        "Cover.swift": ["1_000": "city population in thousands, not money"],
        "LandRules.swift": ["16_000": "square metres of land per million people, not money", "160_000": "minimum square metres of a country, not money"],
        "ComputerLandlords.swift": ["1000": "hashed fraction turned into a small number for a name, not money", "1_000_000_000": "hashed fraction turned into a random seed, not money", "2166136261": "FNV-1a offset basis for a stable id prefix, not money", "16777619": "FNV-1a prime, not money"],
        "UsedVehicleSupply.swift": ["1000": "modulus of a stable draw, not money", "14_000": "kilometres a year, not money", "9_000": "kilometres of spread, not money"],
        "Wages.swift": ["80000": "wage elasticity against the role table's reference wage"],
        "TradeCatalog.swift": ["3400": "calibration of a trade at the reference economy"],
        "TradeTuning.swift": ["250000": "documentation example", "150000000": "documentation example"],
        "Markets.swift": ["980000": "crypto price in accounting units (global asset)", "36000": "crypto price", "1700": "crypto price"],
        "ManagerStore.swift": ["1500": "reference-level weekly ad budget, scaled with scaledPrice at the use"],
        "Demo.swift": ["3_400": "showcase data", "60_000_000": "showcase data", "4_000_000": "showcase data", "9_000_000": "showcase data"],
        "Banking.swift": ["80_000": "reference-economy base, divided by its median wage", "380_000": "reference-economy base, divided by its median wage", "1000": "rounding of the offer"],
        "StaffTalks.swift": ["70000": "compared with the role table's reference wage", "45000": "compared with the role table's reference wage", "50000": "fallback role wage at the reference level"],
        "StaffRoutine.swift": ["40000": "fallback role wage at the reference level"],
        "Hiring.swift": ["40000": "fallback role wage at the reference level (scaled by the city wage right after)"],
        "CompanySetup.swift": ["2_166_136_261": "hash arithmetic, not money", "16_777_619": "hash arithmetic, not money", "1000": "rounding step", "300000": "fallback vehicle price at the reference level", "40000": "fallback role wage at the reference level",
                               "220000": "inside scaledPrice", "50000": "inside scaledPrice", "25000": "inside scaledPrice", "8000": "inside scaledPrice", "3000": "inside scaledPrice"],
        "DailyTrade.swift": ["100000": "trade ticket class (reference level)", "20000": "trade ticket class", "1500": "trade ticket class"],
        "Marketing.swift": ["8000": "trade size at the reference level"],
        "Capacity.swift": ["50000": "times the wage level"],
        "EquipmentUnits.swift": ["600000": "kilometre wear"],
        "StaffExtras.swift": ["10000": "fine range, scaled in applyExtras", "40000": "fine range, scaled in applyExtras"],
        "EventEngine.swift": ["5_000_000": "fallback for imported saves; new games store a scaled value (GameEngine.newGame)"],
        "Providers.swift": ["1400": "number of reviews, not money"],
        "Marketplace.swift": ["90000": "kilometres a year (truck)", "4000": "kilometres a year (bike)", "18000": "kilometres a year (car)", "900_000": "kilometres at which a vehicle is fully worn"],
        "BusinessMarketOnline.swift": ["900_000_000": "first id for listings built locally from server rows"],
        "Currency.swift#unicode": ["2212": "the minus sign escape \\u{2212}"],
        "Balance.swift": ["1000": "rounding to three decimals"], "Demand.swift": ["1000": "rounding to three decimals"],
        "Satisfaction.swift": ["9999": "sentinel week number"], "GameEngine.swift": ["2147483647": "random seed range", "1000": "first id of the id counter"],
        "WorldWeek.swift": ["10000": "rounding of a rate to basis points"], "Demo.swift#seed": ["2026": "demo seed"],
        "SalmonModel.swift": ["1000": "kilograms per tonne / price per tonne in the market's own unit", "3500": "tonnes of a farm (quantity)"],
        "EnergyModel.swift": ["1000": "barrels per thousand barrels; per-barrel prices follow the global oil price", "10000": "stake size in thousand barrels (quantity)", "5000": "stake size (quantity)", "2000": "stake size (quantity)"],
        "FootballModel.swift": ["4294967296": "hash arithmetic", "2654435761": "hash arithmetic", "100000": "rounding step", "2000": "club value threshold in USD millions (converted by rate)", "1000": "hash buckets (the caretaker wage is scaled by the wage level)"],
        "RentalModel.swift": ["2654435761": "hash arithmetic", "4000": "square metres per commercial building (quantity)"],
        "FinanceModel.swift": ["30000": "policies (count)", "1000": "policies per noise step (count)"],
        "ProjectModel.swift": ["1500": "hour value at the reference level, multiplied by the wage level in use (differential-tested)", "1650": "hour value (same)", "1700": "hour value (same)", "2000": "job size class / hour value (hours, same)", "5000": "job size class (hours)", "1000": "job size class (hours) / default hour value", "2300": "solar hour value at the reference level, multiplied by the wage level in use"],
        "MonetisationCosmetics.swift": ["9999": "upper clamp of a parsed count, not money"],
        "OpeningChecklist.swift": ["300000": "fallback vehicle price at the reference level, multiplied by the inflation index"],
        "SetupFunding.swift": ["1000": "rounding step of a loan amount already in the company's currency"],
        "Advisers.swift": ["1400": "adviser fee at the reference level, multiplied by the market wage level (wage) and rounded in the currency", "3500": "adviser fee at the reference level, multiplied by the market wage level (wage) and rounded in the currency"],
        "MoneyProjectsReadModels.swift": ["1000": "rounding step of an amount already computed in the company's own currency (price, loan room), not a price"],
        "Suppliers.swift": ["120000": "order size divided by the country price index first (recordPurchase priceIndex), so these thresholds are at the reference level", "4000": "order size divided by the country price index first (recordPurchase priceIndex), so these thresholds are at the reference level"],
        "ManagerPeople.swift": ["40000": "reference manager pay, multiplied by the city wage and inflation index", "60000": "reference manager pay, multiplied by the city wage and inflation index", "2200": "reference manager pay, multiplied by the city wage and inflation index"],
        "ServicesJobs.swift": ["1000": "per-mille hash draw, not money"],
        "ServicesAgents.swift": ["1000": "per-mille sale fee divisor, not money"],
        "CityServicesReads.swift": ["3600": "seconds in an hour, not money"],
        "CityMarket.swift": ["1000": "thousand people per population unit (quantity)"],
        "SoftwareProducts.swift": ["10_000": "loop guard on weeks of building, not money", "15000": "list price passed through the scale closure of the caller / hash", "1200": "list price passed through the scale closure of the caller / hash", "5000": "list price passed through the scale closure of the caller / hash", "1_000_000_000": "list price passed through the scale closure of the caller / hash"],
        "StaffPerks.swift": ["5500": "perk cost a month at the reference level; scaled with scaledPrice in monthlyCost", "1500": "perk cost a month at the reference level; scaled with scaledPrice in monthlyCost"],
        "Luxury.swift": ["1000": "small floor on a luxury excess in accounting units"],
        "ManagerWeek.swift": ["3000": "reference-level fallback weekly revenue / ranking of candidates by asking wage per skill point (relative)", "1500": "reference-level fallback weekly revenue / ranking of candidates by asking wage per skill point (relative)"],
        "Franchising.swift": ["1000": "rounding step of a displayed price (to the nearest thousand), not an amount / fallback document cost, scaled with scaledPrice right after", "25000": "rounding step of a displayed price (to the nearest thousand), not an amount / fallback document cost, scaled with scaledPrice right after", "150_000": "entry fee at the reference level; scaled with scaledPrice where it is charged (ChainActions)"],
        "FirstYear.swift": ["100_000": "default start savings at the reference level (balance.json sets it); scaled with scaledPrice where it is paid (LifeStories)"],
        "PublicCompany.swift": ["30_000_000": "listing minimum at the reference level; scaled with scaledPrice in listingMinimum", "1000": "rounding step of a dividend (to the nearest thousand), not an amount"],
        "SalesWays.swift": ["1_000_000_000": "hash / seed arithmetic, not money"],
        "JointVenture.swift": ["3600": "seconds in an hour: real-time voting clock, not money"],
        "JointVentureRules.swift": ["3600": "seconds in an hour: real-time meeting clock, not money", "86400": "seconds in a day: real-time meeting clock, not money"],
        "WorldRecap.swift": ["86_400": "seconds in a day: real-time window, not money"],
        "BankReads.swift": ["4000": "how many bank lines to read (a count, not money)"],
        "FriendPlay.swift": ["10_000": "rounding of a growth ratio to four decimals, not an amount"],
        "DecisionAnswers.swift#unicode": ["2212": "unicode escape of the minus sign"],
        "DayMoves.swift#unicode": ["2212": "unicode escape of the minus sign"],
        "PriceMoves.swift": ["10000": "rounding of a price factor to 3 or 4 decimals", "1000": "rounding of a price factor to 3 or 4 decimals"],
        "Ambitions.swift": ["1500": "milestone targets at the reference level, scaled by K()/ms()", "300000": "milestone targets at the reference level, scaled by K()/ms()", "700000": "milestone targets at the reference level, scaled by K()/ms()"],
        "EquipmentMarket.swift": ["1800": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)", "1000": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)", "1500": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)", "5_000_000": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)", "3000": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)", "60000": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)", "90000": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)", "4000": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)", "18000": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)", "700000": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)", "500000": "review counts, rounding, kilometre wear, and comparison with catalogue costs (same reference unit)"],
        "Giving.swift": ["250000": "gift cost at the reference level; scaled with scaledPrice in cost()", "400000": "gift cost at the reference level; scaled with scaledPrice in cost()", "120000": "gift cost at the reference level; scaled with scaledPrice in cost()"],
        "LuxuryExtras.swift": ["2500000": "compared with list prices from luxury.json (same reference unit)", "1000000": "compared with list prices from luxury.json (same reference unit)"],
        "WorldAround.swift": ["25000": "favour cost at the reference level; scaled with scaledPrice when asked", "15000": "favour cost at the reference level; scaled with scaledPrice when asked"],
        "Cyber.swift": ["3500": "monthly fee at the reference level; scaled with scaledPrice in monthly()", "18000": "monthly fee at the reference level; scaled with scaledPrice in monthly()"],
        "FranchiseBrands.swift": ["2500": "units (count), hash arithmetic, rounding, week sentinel, base fee at the reference level scaled by fee()", "1000": "units (count), hash arithmetic, rounding, week sentinel, base fee at the reference level scaled by fee()", "150000": "units (count), hash arithmetic, rounding, week sentinel, base fee at the reference level scaled by fee()", "5000": "units (count), hash arithmetic, rounding, week sentinel, base fee at the reference level scaled by fee()", "9973": "units (count), hash arithmetic, rounding, week sentinel, base fee at the reference level scaled by fee()", "7919": "units (count), hash arithmetic, rounding, week sentinel, base fee at the reference level scaled by fee()"],
        "ManagerTeam.swift": ["50000": "manager pay / purchase price at the reference level; scaled with scaledPrice when hiring", "130000": "manager pay / purchase price at the reference level; scaled with scaledPrice when hiring", "95000": "manager pay / purchase price at the reference level; scaled with scaledPrice when hiring", "70000": "manager pay / purchase price at the reference level; scaled with scaledPrice when hiring", "58000": "manager pay / purchase price at the reference level; scaled with scaledPrice when hiring", "2_000_000": "manager pay / purchase price at the reference level; scaled with scaledPrice when hiring", "600_000": "manager pay / purchase price at the reference level; scaled with scaledPrice when hiring", "250_000": "manager pay / purchase price at the reference level; scaled with scaledPrice when hiring", "80_000": "manager pay / purchase price at the reference level; scaled with scaledPrice when hiring"],
        "Reviews.swift": ["1_000_000": "hash / seed arithmetic, not money", "1000": "hash / seed arithmetic, not money"],
        "StaffProfile.swift": ["40000": "fallback role wage at the reference level (scaled by the city wage right after)"],
        "CompanyRanking.swift": ["1500": "number of rivals and people per ticket (quantity)", "8000": "number of rivals and people per ticket (quantity)", "1000": "rounding step of a displayed price (to the nearest thousand), not an amount"],
        "RivalAbsorb.swift": ["1000": "rounding step of a displayed price (to the nearest thousand), not an amount"],
        "Lawsuits.swift": ["1000": "rounding step of a displayed price (to the nearest thousand), not an amount"],
        "MarketMap.swift": ["450_000": "per-capita market sizes multiplied by price level; fallback HQ wage; rounding and hash", "14_000": "per-capita market sizes multiplied by price level; fallback HQ wage; rounding and hash", "300_000": "per-capita market sizes multiplied by price level; fallback HQ wage; rounding and hash", "100_000": "per-capita market sizes multiplied by price level; fallback HQ wage; rounding and hash", "1_000_000_000": "per-capita market sizes multiplied by price level; fallback HQ wage; rounding and hash", "1000": "per-capita market sizes multiplied by price level; fallback HQ wage; rounding and hash", "10000": "per-capita market sizes multiplied by price level; fallback HQ wage; rounding and hash", "64000": "per-capita market sizes multiplied by price level; fallback HQ wage; rounding and hash", "160_000": "per-capita market sizes multiplied by price level; fallback HQ wage; rounding and hash"],
        "Stories.swift": ["40000": "fallback role wage at the reference level / en dash escape", "2013": "fallback role wage at the reference level / en dash escape"],
        "KeyAccounts.swift": ["1_000_000_000": "hash / seed arithmetic, not money"],
        "BrandPapers.swift": ["4200": "document cost at the reference level (scaled by Documents/country): trademark fee", "6000": "document cost at the reference level (scaled by Documents/country): chain registration fee", "18000":"document cost at the reference level (scaled by Documents/country) / rounding step of a displayed price (to the nearest thousand), not an amount", "25000": "document cost at the reference level (scaled by Documents/country) / rounding step of a displayed price (to the nearest thousand), not an amount", "1000": "document cost at the reference level (scaled by Documents/country) / rounding step of a displayed price (to the nearest thousand), not an amount"],
        "VolumeContracts.swift": ["1_000_000_000": "hash / seed arithmetic, not money"],
        "VentureQuotes.swift": ["10000": "rounding step of an investment amount (the minimum is scaled with scaledPrice), not an amount", "1000": "rounding step of a displayed price (to the nearest thousand), not an amount"],
        "GroupDeals.swift": ["1000": "rounding step of a displayed price (to the nearest thousand), not an amount"],
        "AccountSnapshot.swift": ["3000": "most holdings a snapshot carries (a count, not money)"],
        "MachineFinance.swift": ["1000": "rounding step of a loan amount already in the company's currency, not a price"],
        "PlayerBankReads.swift": ["1000": "rounding step of a loan amount already in the company's currency, not a price"],
        "SupplierActions.swift": ["1_000_000": "cap on a supplier's weekly capacity (a quantity in units, not money)"],
        "VentureWorldTrading.swift": ["1_000": "dust floor on a venture's cash in accounting units: below it no computer venture is seeded or votes a dividend, not a price"],
        "PitchWeek.swift": ["30_000": "computer pitch goals at the reference level; scaled with scaledPrice where the goal is set", "60_000": "computer pitch goals at the reference level; scaled with scaledPrice where the goal is set", "120_000": "computer pitch goals at the reference level; scaled with scaledPrice where the goal is set", "250_000": "computer pitch goals at the reference level; scaled with scaledPrice where the goal is set"],
        "VentureWorldWeek.swift": ["1_000": "rounding step of a computer investor's seed cash in accounting units, not a price"],
        "PitchStyle.swift": ["1_500": "cost at the reference level; scaled with scaledPrice in PitchScale", "3_000": "cost at the reference level; scaled with scaledPrice in PitchScale", "8_000": "cost at the reference level; scaled with scaledPrice in PitchScale", "5_000": "cost at the reference level; scaled with scaledPrice in PitchScale", "17_000": "cost at the reference level; scaled with scaledPrice in PitchScale"],
        "PitchRules.swift": ["10_000": "least goal at the reference level; scaled with scaledPrice in PitchScale.leastGoal"],
        "PitchBackerChoice.swift": ["14_695_981_039_346_656_037": "FNV-1a offset basis, not money", "1_099_511_628_211": "FNV-1a prime, not money", "1_000_000": "hash modulus of a stable roll, not money"],
        "Trophies.swift": ["1000": "job counts, not money", "5000": "job counts, not money", "10000": "job counts, not money"],
        "Misconduct.swift": ["150_000": "amounts at the reference level, each passed through scaledC / the floor of politics() which is scaled by scaledC", "6000": "amounts at the reference level, each passed through scaledC / the floor of politics() which is scaled by scaledC", "3000": "amounts at the reference level, each passed through scaledC / the floor of politics() which is scaled by scaledC", "12000": "amounts at the reference level, each passed through scaledC / the floor of politics() which is scaled by scaledC", "8000": "amounts at the reference level, each passed through scaledC / the floor of politics() which is scaled by scaledC", "15000": "amounts at the reference level, each passed through scaledC / the floor of politics() which is scaled by scaledC", "100_000": "amounts at the reference level, each passed through scaledC / the floor of politics() which is scaled by scaledC", "20_000": "amounts at the reference level, each passed through scaledC / the floor of politics() which is scaled by scaledC", "30_000": "amounts at the reference level, each passed through scaledC / the floor of politics() which is scaled by scaledC"],
        "StrategicDecisionsCorporate.swift": ["500_000": "amounts at the reference level passed through scaled(); rounding", "1000": "amounts at the reference level passed through scaled(); rounding", "60000": "amounts at the reference level passed through scaled(); rounding", "150000": "amounts at the reference level passed through scaled(); rounding"],
        "Funding.swift": ["1000": "listing minimum and fee are scaled with scaledPrice at the use; rounding", "30_000_000": "listing minimum and fee are scaled with scaledPrice at the use; rounding", "1_500_000": "listing minimum and fee are scaled with scaledPrice at the use; rounding"],
        "Awards.swift": ["1_000_000": "rank sentinel"],
        "LuxuryAccess.swift": ["10_000_000": "the entry threshold is 10 million US dollars or euros by design, converted to local money with the exchange rates"],
        "StrategicDecisions.swift": ["1000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer", "12000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer", "3000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer", "2000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer", "10000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer", "150000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer", "40000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer", "8000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer", "20000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer", "25000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer", "60000": "amounts at the reference level passed through x.kc() (scaledPrice); rounding; probe amount for Banking.offer"],
        "CompanySale.swift": ["1000": "rounding step of a displayed price (to the nearest thousand), not an amount"],
        "Shareholders.swift": ["1000": "rounding step of a displayed price (to the nearest thousand), not an amount", "2000": "rounding step of a displayed price (to the nearest thousand), not an amount"],
        "ComputerPlayerWorld.swift": ["4_000_000": "starting cash of a computer player at the reference level; scaled by the country cost index and inflation where seeded", "1_000_000": "starting cash of the filler at the reference level; scaled by the country cost index where seeded"],
        "PlayerMarketCatalog.swift": ["2000": "weekly town spending per million people at the reference level; scaled by the country cost index where used"],
        "Aftermath.swift": ["4000": "event data in the events.json shape: costs are scaled by EventEngine with the company country cost index", "6000": "event data in the events.json shape: costs are scaled by EventEngine with the company country cost index", "2000": "event data in the events.json shape: costs are scaled by EventEngine with the company country cost index", "3000": "event data in the events.json shape: costs are scaled by EventEngine with the company country cost index", "1500": "event data in the events.json shape: costs are scaled by EventEngine with the company country cost index", "15000": "event data in the events.json shape: costs are scaled by EventEngine with the company country cost index", "12000": "event data in the events.json shape: costs are scaled by EventEngine with the company country cost index", "5000": "event data in the events.json shape: costs are scaled by EventEngine with the company country cost index"],
        "CompanyWeek.swift": ["1000": "week sentinel: a retention receivable is due 1000 weeks ahead, i.e. held until the job is done (a duration, not money)"],
        "Monetisation.swift": ["3600": "seconds in an hour: real-time durations of passes and cooldowns, not money"],
        "SessionHooks.swift": ["3600": "seconds in an hour: reminder delays in real time, not money", "86400": "seconds in a day: reminder delay in real time, not money"],
        "LifeStories.swift": ["1000": "rounding step of the starting cash (up to the next thousand), not an amount"],
        "UsedCarWeek.swift": ["15000": "kilometres a year used to turn odometer km into a car age: not money"],
        "DealerAddons.swift": ["10000": "ratio: the file's benchmark per 10 000 of the trade's ticket, scaled with the ticket (accounting units) and scaledPrice"],
        "FinanceItemBases.swift": ["1000": "unit conversion: thousand barrels / thousand policies to units, not money"],
        "CommodityMarket.swift": ["30_000_000": "world volume of a raw material (a quantity, not money)", "20_000_000": "world volume (quantity)", "10_000_000": "world volume (quantity)"],
        "EnergyMarket.swift": ["400_000":"weekly MWh of the world's grid (a quantity, not money)", "1_000": "week sentinel for no alert yet (a duration, not money)"],
        "TradeAssociations.swift": ["1000": "rounding of a discount rate to a tenth of a percent, not an amount"],
        "GroupReview.swift": ["1000": "rounding of a target ratio to three decimals, not an amount"],
        "GoldBoxes.swift": ["10_000": "drop weights out of 10 000 (odds, not money)", "1500": "drop weights out of 10 000 (odds, not money)", "3500": "drop weights out of 10 000 (odds, not money)", "3000": "drop weights out of 10 000 (odds, not money)", "2800": "drop weights out of 10 000 (odds, not money)", "1400": "drop weights out of 10 000 (odds, not money)", "1000": "drop weights out of 10 000 (odds, not money)", "2500": "drop weights out of 10 000 (odds, not money)", "2000": "drop weights out of 10 000 (odds, not money)", "3450": "drop weights out of 10 000 (odds, not money)", "1_000": "cash prize at the reference level; scaled to the player's currency when it is paid", "2_000": "cash prize at the reference level; scaled to the player's currency when it is paid", "5_000": "cash prize at the reference level / its cap; scaled to the player's currency when it is paid", "1300": "drop weights out of 10 000 (odds, not money)", "1900": "drop weights out of 10 000 (odds, not money)"],
        "ClockWords.swift": ["3_600": "seconds in an hour (real-time words, not money)", "86_400": "seconds in a day", "172_800": "seconds in two days", "1_800": "seconds a server deadline stays fresh"],
        "AuctionRules.swift": ["3_600": "seconds in an hour: real-time auction length", "86_400": "seconds in a day: real-time catch-up limit", "1_200": "artifact value at the reference level; multiplied by the player's price level (priceLevel) when a listing is made", "4_000": "artifact value at the reference level; multiplied by the player's price level (priceLevel) when a listing is made", "15_000": "artifact value at the reference level; multiplied by the player's price level (priceLevel) when a listing is made"],
        "Artifacts.swift": ["5_000": "gold value of an artifact, not game money", "1_500": "gold value of an artifact, not game money"],
        "PlayerRhythm.swift": ["3600": "seconds in an hour (clock arithmetic, not money)", "86400": "seconds in a day", "2400": "seconds of waking jitter (40 minutes)"],
        "TransportCost.swift": ["8000": "kilometres between unknown countries (distance, not money)", "6371": "earth radius in kilometres", "4500": "kilometres at which a shipment stops going by road", "2500": "fixed fee at the reference price level, multiplied by the price level where used", "1500": "fixed fee at the reference price level, multiplied by the price level where used", "1200": "fixed customs fee at the reference price level, multiplied by the price level in use", "1000": "per 1 000 km (distance unit, not money)"],
        "Competitors.swift": ["1_000_000_000": "scale of a hashed fraction turned into an id or seed, not money", "1000": "rounding of a factor to three decimals and the rounding step of a displayed price (to the nearest thousand), not an amount"],
        "BusinessBids.swift": ["2_654_435_761": "hash arithmetic, not money", "40_503": "hash arithmetic, not money", "1000": "resolution of a hashed draw between 0 and 1, not money"],
        "CompanySaleSettlement.swift": ["10000": "ratio: a share of ownership as a percent with two decimals, not an amount"],
        "PlayerDeals.swift": ["1000": "rounding step of a counter offer in the deal's own currency, not an amount"],
        
        "CountryTraits.swift": ["6371": "earth radius in kilometres"],
        "ClubSquad.swift": ["2654435761": "hash multiplier of a squad's random seed, not money"],
        "FieldRules.swift": ["1_000_000_000": "hashed fraction turned into a random seed, not money"],
        "BusinessRequests.swift": ["1000": "rounding of a ratio to three decimals, not money"],
        "CityFootfall.swift": ["50_000": "riders at a transport stop (people), not money", "1000": "per mille divisor and rounding of a factor to three decimals, not money"],
        "PlotDressing.swift": ["1_000_000": "resolution of a hashed draw between two sizes, not money"],
        "HomeParking.swift": ["60_000": "garage price at the reference level; scaled with scaledPrice where shown and charged", "95_000": "garage price at the reference level; scaled with scaledPrice where shown and charged", "180_000": "garage price at the reference level; scaled with scaledPrice where shown and charged", "220_000": "garage price at the reference level; scaled with scaledPrice where shown and charged"],
        "CityJobs.swift": ["2000": "tram passengers (people), not money", "1000": "per mille tax rate divisor, not money"],
        "CityReachReads.swift": ["1000": "metres in a kilometre, not money"],
        "FranchiseReads.swift": ["2001": "modulus of a hashed bias between -1 and 1, not money", "1000": "divisor of the same hashed bias, not money"],
        "CityLocalRules.swift": ["100_000": "tile key of a map cell, not money", "1000": "city rent level held as per mille, not money"],
        "AreaRisk.swift": ["1000": "per mille draws and divisors, not amounts"],
        "AreaInputs.swift": ["1_000_003": "random seed mixing prime, not money", "7_919": "random seed mixing prime, not money", "104_729": "random seed mixing prime, not money", "1000": "per mille scale of a draw and of nearness, not money"],
        "TogetherCentre.swift": ["1000": "per mille base of a footfall factor, not money"],
        "AreaEnvironment.swift": ["100_000": "per mille and percent divisor of noise and smoke, not money", "1000": "per mille divisor, not money", "10_000": "percent divisor of a power quantity per square metre, not money"],
        "TogetherVenture.swift": ["86_400": "seconds in a day, not money"],
        "AreaCrowds.swift": ["100_000": "per mille and percent divisor of a crowd, not money"],
        "TogetherFunding.swift": ["1000": "per mille share of pledges, not money"],
        "LateState.swift": ["1000": "rounding of a rate to a tenth of a percent, not money"],
        "CityMapReads.swift": ["1_000_003": "modulus of a hash that picks a picture, not money", "1000": "unit conversion of per mille and ppm into fractions, not money", "100_000_000": "unit conversion of per mille and ppm into fractions, not money"],
        "CityPlace.swift": ["1000": "city rent level held as per mille, not money", "100_000": "percent and per mille divisor of the land value shared with the server", "100_000_000": "percent and per mille divisor of the land value shared with the server"],
        "CityDeeds.swift": ["1000": "penalty that ranks places of a refusing zone last, not money"],
        "CityZones.swift": ["1000": "city rent level held as per mille, not money"],
        "CityStreets.swift": ["8000": "reach of a crossing in thousandths of a map cell, not money", "4096": "tile key stride of the street grid, not money", "100_000": "street geometry in thousandths of a map cell and the hash offset of its points, not money", "1000": "street geometry in thousandths of a map cell, not money", "1100": "street geometry in thousandths of a map cell, not money", "1200": "street geometry in thousandths of a map cell, not money", "1400": "street geometry in thousandths of a map cell, not money", "1500": "street geometry in thousandths of a map cell, not money", "1600": "street geometry in thousandths of a map cell, not money", "2000": "street geometry in thousandths of a map cell, not money", "2500": "street geometry in thousandths of a map cell, not money", "2600": "street geometry in thousandths of a map cell, not money", "3000": "street geometry in thousandths of a map cell, not money", "5000": "street geometry in thousandths of a map cell, not money", "24_000": "street geometry in thousandths of a map cell, not money", "16_000": "street geometry in thousandths of a map cell, not money", "12_500": "street geometry in thousandths of a map cell, not money", "4_000_000": "key multiplier that tells street points apart, not money", "11_000": "street geometry in thousandths of a map cell, not money", "17_000": "street geometry in thousandths of a map cell, not money", "13_000": "street geometry in thousandths of a map cell, not money", "12_000": "street geometry in thousandths of a map cell, not money", "15_000": "street geometry in thousandths of a map cell, not money", "2200": "street geometry in thousandths of a map cell, not money", "80_000": "street geometry in thousandths of a map cell, not money", "1800": "street geometry in thousandths of a map cell, not money", "1499": "street geometry in thousandths of a map cell, not money", "1700": "street geometry in thousandths of a map cell, not money", "4500": "street geometry in thousandths of a map cell, not money"],
        "CityMaker.swift": ["1200": "count of plot sites in the city plan, not money", "1500": "count of plot sites in the city plan, not money", "100_003": "hash multiplier of the site buckets, not money"],
        "CityLayout.swift": ["100_000_000": "percent and per mille divisor of the layout price shared with the server", "2_147_483_647": "hash arithmetic, per mille and percent divisors and price rounding of the layout shared with the server", "48271": "hash arithmetic, per mille and percent divisors and price rounding of the layout shared with the server", "1000": "hash arithmetic, per mille and percent divisors and price rounding of the layout shared with the server", "100_000": "hash arithmetic, per mille and percent divisors and price rounding of the layout shared with the server", "1_200_000": "hash arithmetic, per mille and percent divisors and price rounding of the layout shared with the server", "10_000": "people per step of the town size percent, not money", "2850": "people per step of the town size percent, not money"],
        "CityHoldingRules.swift": ["1000": "per mille, ppm and percent divisors, not amounts", "1_200_000_000": "per mille, ppm and percent divisors, not amounts"],
        "GroupNaming.swift": ["2019": "curly apostrophe escape, not money"],
        "GoodsMarket.swift": ["1_000_000_000": "units ceiling of a weekly report", "10_000": "four decimals of a unit count"],
        "IllegalRoutes.swift": ["20_000": "cost at the reference level; scaled with scaledPrice where charged", "30_000": "cost at the reference level; scaled with scaledPrice where charged", "60_000": "cost at the reference level; scaled with scaledPrice where charged"],
        "GovernmentMachineShop.swift": ["1_000_000_000": "first id of the machine shops a government creates, an id range, not money"],
        "GovernmentBridge.swift": ["1_000_000_000": "fallback money supply of a government created on the spot, the reference economy's billion"],
        "OnlineSettlements.swift": ["5000": "number of settlement ids remembered (a count, not money)"],
        "Government.swift": ["2_000": "length of the audit log (a count, not money)"],
        "Politics.swift": ["500_000": "candidacy fee at the reference level; scaled with scaledPrice where quoted", "1_000": "week sentinel for no cycle yet (a duration, not money)"],
        "StartEstimate.swift": ["7919": "hash arithmetic", "20_000_000_000": "funds of a throwaway trial game, large enough never to bind (not a price)", "1_000_000": "upper bound on a payback time in weeks (a duration, not money)"],
        "GoalClaims.swift": ["1_000": "goal cash at the reference level; scaled with scaledPrice where it is paid", "3_000": "goal cash at the reference level; scaled with scaledPrice where it is paid", "10_000": "goal cash at the reference level; scaled with scaledPrice where it is paid"],
        "Claims.swift": ["100_000": "cover floor at the reference level; scaled with scaledPrice where the insured amount is worked out", "250_000": "cover floor at the reference level; scaled with scaledPrice where the insured amount is worked out"],
        "Banking.swift#annuity": ["100000": "ratio: instalment per 100 000 borrowed, any currency"],
        "Unlocks.swift": ["300_000": "compared with a trade's opening cost from trades.json, which is at the reference level", "1_500_000": "compared with a trade's opening cost from trades.json, which is at the reference level"],
        "Milestones.swift": ["100_000": "net worth mark at the reference level; turned into the player's money by Trophies.netWorthMark or Currency.scaledPrice"],
        "ClockWords.swift": ["3_600": "seconds in an hour (clock words, not money)", "86_400": "seconds in a day (clock words, not money)"],
        "PlayMissions.swift": ["86400": "seconds in a day (clock arithmetic, not money)"],
        "TradeGauge.swift": ["2013": "en dash escape, not money"],
        "Backoff.swift": ["1001": "URL error code, not money", "1003": "URL error code, not money", "1004": "URL error code, not money", "1005": "URL error code, not money", "1009": "URL error code, not money"],
        "StartChoices.swift": ["86_400": "seconds in a day (clock arithmetic, not money)"],
        "TradeSupply.swift": ["1000": "city population is kept in thousands of people, not money"],
        "FranchiseCompare.swift": ["104_729": "hash arithmetic, not money", "20_000_000_000": "funds of a throwaway trial game, large enough never to bind (not a price)"],
        "WriteQueue.swift": ["3600": "seconds in an hour: queue time to live, not money", "3_600": "seconds in an hour: queue time to live, not money", "86_400": "seconds in a day: queue time to live, not money", "21_600": "seconds in six hours: queue time to live, not money"],
        "HomeGarage.swift": ["10_007": "hash arithmetic, not money", "30_000_000": "compared with a Luxury catalogue price, which is at the reference level", "7_000_000": "compared with a Luxury catalogue price, which is at the reference level", "2_500_000": "compared with a Luxury catalogue price, which is at the reference level"],
        "HomeCatalog.swift": ["1_000": "square metres of a design plot, not money", "1_100": "square metres of a design plot, not money", "1_500": "square metres of a design plot, not money", "2_000": "square metres of a design plot, not money", "3_000": "square metres of a design plot, not money", "1_200": "square metres, not money", "480_000": "design building cost at the reference level, converted by the country costIndex", "900_000": "design building cost at the reference level, converted by the country costIndex", "1_700_000": "design building cost at the reference level, converted by the country costIndex", "2_900_000": "design building cost at the reference level, converted by the country costIndex", "7_600_000": "design building cost at the reference level, converted by the country costIndex", "4_300_000": "design building cost at the reference level, converted by the country costIndex", "520_000": "design building cost at the reference level, converted by the country costIndex", "950_000": "design building cost at the reference level, converted by the country costIndex", "1_800_000": "design building cost at the reference level, converted by the country costIndex", "3_100_000": "design building cost at the reference level, converted by the country costIndex", "8_200_000": "design building cost at the reference level, converted by the country costIndex", "4_100_000": "design building cost at the reference level, converted by the country costIndex", "460_000": "design building cost at the reference level, converted by the country costIndex", "880_000": "design building cost at the reference level, converted by the country costIndex", "1_650_000": "design building cost at the reference level, converted by the country costIndex", "2_800_000": "design building cost at the reference level, converted by the country costIndex", "7_000_000": "design building cost at the reference level, converted by the country costIndex", "4_200_000": "design building cost at the reference level, converted by the country costIndex", "420_000": "design building cost at the reference level, converted by the country costIndex", "820_000": "design building cost at the reference level, converted by the country costIndex", "1_550_000": "design building cost at the reference level, converted by the country costIndex", "2_700_000": "design building cost at the reference level, converted by the country costIndex", "6_600_000": "design building cost at the reference level, converted by the country costIndex", "3_900_000": "design building cost at the reference level, converted by the country costIndex", "18_000": "base price, converted by Currency.scaledPrice where used", "42_000": "base price, converted by Currency.scaledPrice where used", "150_000": "base price, converted by Currency.scaledPrice where used", "8_000": "base price, converted by Currency.scaledPrice where used", "12_000": "base price, converted by Currency.scaledPrice where used", "35_000": "base price, converted by Currency.scaledPrice where used", "90_000": "base price, converted by Currency.scaledPrice where used", "140_000": "base price, converted by Currency.scaledPrice where used", "450_000": "base price, converted by Currency.scaledPrice where used", "6_000": "base price, converted by Currency.scaledPrice where used", "15_000": "base price, converted by Currency.scaledPrice where used", "2_500": "base price, converted by Currency.scaledPrice where used", "22_000": "base price, converted by Currency.scaledPrice where used", "60_000": "base price, converted by Currency.scaledPrice where used", "180_000": "base price, converted by Currency.scaledPrice where used", "500_000": "base price, converted by Currency.scaledPrice where used"],
        "BrandActions.swift": ["90_000": "campaign cost at the reference level; scaled with scaledPrice where it is used", "6_000": "campaign cost at the reference level; scaled with scaledPrice where it is used"],
        "StorePlans.swift": ["1_000_000_000_000": "funds of a throwaway trial game, large enough never to bind (not a price)"],
        "BoardQuestions.swift": ["1_000": "smallest payout at the reference level; scaled with scaledPrice where it is used", "2_000": "equipment cost worth asking about at the reference level; scaled with scaledPrice where it is used"],
        "GroupYearGoals.swift": ["2009": "thin space escape, not money"],
        "Milestones.swift": ["100_000": "net worth mark at the reference level; scaled with scaledPrice where it is used"],
        "PlayerMarketServerGoods.swift": ["10_000": "days until a listing ends on the own clock (a duration, not money)"],
        "DayReportLines.swift": ["2019": "curly apostrophe escape, not money"],
        "CityLots.swift": ["100_003": "tile key stride of the lot grid, not money"],
    ]
    static let skipFiles: Set<String> = ["GameCalendar.swift", "LZString.swift", "JSONValue.swift", "HashedRandom.swift", "DeterministicRandom.swift", "FaceCatalog.swift", "FaceTraits.swift"]
    static let scalingMarkers = ["scaledPrice(", "medianMonthlyWage", "roundedStep(", "step:", ".tidy(", "wageLevel", "costIndex", "ReferenceEconomy", "Balance"]

    func testNoUnscaledMoneyLiteralsInTheEngine() throws {
        let sources = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Sources")
        guard let walker = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil) else { throw XCTSkip("sources not available") }
        let re = try NSRegularExpression(pattern: #"(?<![A-Za-z0-9_.\"$])(\d{1,3}(?:_\d{3})+|\d{4,})(?:\.\d+)?(?![A-Za-z0-9_\"%])"#)
        var violations: [String] = []
        var scanned = 0
        for case let url as URL in walker where url.pathExtension == "swift" {
            scanned += 1
            let name = url.lastPathComponent
            if Self.skipFiles.contains(name) { continue }
            let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
            for (n, raw) in lines.enumerated() {
                let line = raw.trimmingCharacters(in: .whitespaces)
                if line.hasPrefix("//") { continue }
                let code = line.components(separatedBy: " // ").first ?? line
                for m in re.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
                    let lit = String(code[Range(m.range(at: 1), in: code)!])
                    if Self.allowed[name]?[lit] != nil || Self.allowed[name + "#unicode"]?[lit] != nil || Self.allowed[name + "#seed"]?[lit] != nil || Self.allowed[name + "#annuity"]?[lit] != nil { continue }
                    if Self.scalingMarkers.contains(where: { code.contains($0) }) { continue }
                    violations.append("\(name):\(n + 1): \(lit)  \(line.prefix(110))")
                }
            }
        }
        if scanned == 0 { throw XCTSkip("sources not available") }
        XCTAssertTrue(violations.isEmpty, "Unscaled money-sized literal(s). Scale them with Currency.scaledPrice / Country.medianMonthlyWage, or list them in MoneyLiteralLintTests.allowed with the reason:\n" + violations.joined(separator: "\n"))
    }
}
