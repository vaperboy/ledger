import XCTest
import GameCore
import Countries
import Finance
import Businesses
import PlayerMarket
@testable import Simulation

final class EveryTradeCanOpenAndRunTests: XCTestCase {
    private func countryCodes() throws -> [String] {
        let all = try GameData.bundled().countries.countries.map(\.code)
        guard let only = ProcessInfo.processInfo.environment["LEDGER_TRADE_COUNTRIES"], !only.isEmpty else { return all }
        return all.filter { only.split(separator: ",").map(String.init).contains($0) }
    }

    private func machineKeys(_ spec: EquipmentSpec, trade: String) -> [String] {
        spec.vehicleModels.map { $0.map { ModelKey.vehicle(modelID: $0) } } ?? [ModelKey.equipment(trade: trade, equipmentID: spec.id)]
    }

    private func landing(_ rows: [MarketListingRow], spec: EquipmentSpec, trade: String) -> [MarketListingRow] {
        rows.filter { row in
            let parts = (row.good?.rawValue ?? "").split(separator: ".", maxSplits: 2).map(String.init)
            switch parts.count {
            case 3: return parts[1] == trade && parts[2] == spec.id
            case 2: return (spec.vehicleModels ?? []).contains(parts[1])
            default: return false
            }
        }
    }

    private func machineProblems(_ e: GameEngine, code: String, shoppers: [(trade: Trade, id: Int)]) -> [String] {
        let rows = e.marketListings(kind: .equipmentOrVehicle, countryCode: code).filter { !$0.isMine }
        var problems: [String] = []
        for (trade, _) in shoppers {
            for spec in trade.equipment where spec.cost > 0 && spec.id != "fit" {
                let matching = landing(rows, spec: spec, trade: trade.id)
                if matching.isEmpty { problems.append("\(code) \(trade.id).\(spec.id) not offered") }
                else if !matching.contains(where: { $0.unitPrice > 0 }) { problems.append("\(code) \(trade.id).\(spec.id) has no price") }
            }
        }
        return problems
    }

    private func standIns(_ e: GameEngine, code: String) -> [Company] {
        e.data.catalog.all.filter { SpecialFamilies.isStartable($0) && e.data.countries[code].map { CompanySetup.banReason($0.id, country: $0) == nil } ?? false }
            .map { Company(raw: ["type": .string($0.id), "country": .string(code), "st": "setup"]) }
    }

    func testEveryRequiredMachineHasABasePriceInEveryCountry() throws {
        let e = try MarketTestSupport.engine(country: "NO")
        let catalog = MarketCatalog(state: e.state, data: e.data)
        for code in try countryCodes() {
            for trade in e.data.catalog.all {
                for spec in trade.equipment where spec.cost > 0 && spec.id != "fit" {
                    for key in machineKeys(spec, trade: trade.id) {
                        let base = try XCTUnwrap(catalog.modelBase(key, countryCode: code), "\(code) \(key)")
                        XCTAssertGreaterThan(base, 0, "\(code) \(key)")
                    }
                }
            }
        }
    }

    func testTheGovernmentShopOffersEveryMachineOfEveryTradeInEveryCountry() throws {
        var problems: [String] = []
        for code in try countryCodes() {
            var e = try MarketTestSupport.engine(country: code)
            let shoppers = standIns(e, code: code)
            XCTAssertGreaterThan(shoppers.count, 50)
            e.update { s, d, _ in
                var world = s.marketWorld
                s.stockGovernmentMachineShop(for: shoppers, world: &world, catalog: MarketCatalog(state: s, data: d))
                s.marketWorld = world
            }
            let pairs = shoppers.compactMap { co in e.data.catalog[co.type].map { (trade: $0, id: 0) } }
            problems += machineProblems(e, code: code, shoppers: pairs)
        }
        XCTAssertEqual(Set(problems).sorted().prefix(40).joined(separator: "\n"), "", "\(Set(problems).count) problems")
    }

    func testAFoundedBusinessFindsItsMachinesInTheMarketAtOnceAndAfterEveryWeek() throws {
        var e = try MarketTestSupport.engine(country: "UK", funds: 50_000_000_000)
        guard let country = e.data.countries["UK"] else { return }
        var founded: [(trade: Trade, id: Int)] = []
        for id in ["cafe", "bakery", "carwash", "consult", "hairsalon", "taxi", "restaurant", "gym"] {
            guard let trade = e.data.catalog[id], case .success(let companyID) = e.startCompany(tradeID: id, cityID: country.cities[0].id, quickSetup: false) else { continue }
            founded.append((trade: trade, id: companyID))
        }
        XCTAssertGreaterThan(founded.count, 3)
        XCTAssertEqual(machineProblems(e, code: "UK", shoppers: founded), [])
        for _ in 0..<2 {
            e.update { s, d, _ in
                var world = s.marketWorld
                world.market.listings.removeAll { $0.kind == .equipmentOrVehicle && $0.seller == MarketFiller.owner }
                s.marketWorld = world
                PlayerMarketWeek.run(&s, data: d)
            }
            XCTAssertEqual(machineProblems(e, code: "UK", shoppers: founded), [])
        }
    }

    private func neededGoods(_ e: inout GameEngine, code: String) -> [GoodID] {
        guard let country = e.data.countries[code] else { return [] }
        var goods = Set<GoodID>()
        for trade in e.data.catalog.all where SpecialFamilies.isStartable(trade) && CompanySetup.banReason(trade.id, country: country) == nil {
            guard case .success(let id) = e.startCompany(tradeID: trade.id, cityID: country.cities[0].id, quickSetup: false), let co = e.state.company(id) else { continue }
            goods.formUnion(e.state.supplierNeeds(of: co, data: e.data).map(\.good))
        }
        return goods.sorted { $0.rawValue < $1.rawValue }
    }

    private func supplierProblems(_ e: GameEngine, code: String, goods: [GoodID], state label: String) -> [String] {
        goods.compactMap { good in
            let offers = e.state.supplierOfferListings(good: good, countryCode: code, world: e.state.marketWorld)
            if offers.isEmpty { return "\(code) \(label) \(good.rawValue) has no supplier" }
            if !offers.contains(where: { e.state.sellerKind($0.seller) == .government }) { return "\(code) \(label) \(good.rawValue) has no government fallback" }
            return nil
        }
    }

    func testEveryInputEveryTradeNeedsHasASupplierAndAGovernmentFallbackInEveryCountry() throws {
        var home = try MarketTestSupport.engine(country: "NO", funds: 50_000_000_000)
        let goods = neededGoods(&home, code: "NO")
        XCTAssertGreaterThan(goods.count, 20)
        var problems: [String] = []
        for code in try countryCodes() {
            var e = try MarketTestSupport.engine(country: code)
            problems += supplierProblems(e, code: code, goods: goods, state: "seeded")
            e.update { s, d, _ in
                var world = s.marketWorld
                world.market.listings.removeAll { $0.kind == .goods && $0.countryCode == code }
                s.marketWorld = world
                PlayerMarketWeek.run(&s, data: d)
            }
            problems += supplierProblems(e, code: code, goods: goods, state: "after sell-out")
            e.update { s, d, _ in
                var mirror = s.serverGoodsMirror
                for listing in s.marketWorld.market.listings where listing.kind == .goods && listing.countryCode == code { mirror.localIDs["srv\(listing.id)"] = listing.id }
                s.serverGoodsMirror = mirror
                PlayerMarketWeek.run(&s, data: d)
            }
            problems += supplierProblems(e, code: code, goods: goods, state: "only server listings")
        }
        XCTAssertEqual(Set(problems).sorted().prefix(40).joined(separator: "\n"), "", "\(Set(problems).count) problems")
    }
}

final class GovernmentShopOnArrivalTests: XCTestCase {
    private func missing(_ e: GameEngine) -> [String] {
        guard let co = e.state.companies.first, let trade = e.data.catalog[co.type] else { return ["no company"] }
        let rows = e.marketListings(kind: .equipmentOrVehicle, countryCode: co.countryCode).filter { !$0.isMine }
        return trade.equipment.filter { $0.cost > 0 && $0.id != "fit" }.compactMap { spec in
            let found = rows.contains { row in
                let parts = (row.good?.rawValue ?? "").split(separator: ".", maxSplits: 2).map(String.init)
                return parts.count == 3 ? parts[1] == trade.id && parts[2] == spec.id : parts.count == 2 && (spec.vehicleModels ?? []).contains(parts[1])
            }
            return found ? nil : spec.id
        }
    }

    func testANewGameShopOffersEveryMachineOfTheFirstTradeAtOnce() throws {
        let e = try GameEngine.newGame(countryCode: "UK", playerName: "A", seed: 5, story: .fresh, tradeID: "cafe", companyName: "Test")
        XCTAssertEqual(missing(e), [])
    }

    func testALoadedGameShopIsFilledWithoutWaitingForTheWeek() throws {
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "A", seed: 5, story: .fresh, tradeID: "cafe", companyName: "Test")
        e.update { s, _, _ in
            var world = s.marketWorld
            world.market.listings.removeAll { $0.kind == .equipmentOrVehicle && $0.seller == MarketFiller.owner }
            s.marketWorld = world
        }
        XCTAssertFalse(missing(e).isEmpty)
        e.stockGovernmentMachineShop()
        XCTAssertEqual(missing(e), [])
    }
}

final class MachineLandingTests: XCTestCase {
    private let owner = [("mktg", "lap"), ("mktg", "tools"), ("insbroker", "crm"), ("insbroker", "cmp")]

    private func emptyShop(_ e: inout GameEngine) {
        e.update { s, _, _ in
            var world = s.marketWorld
            world.market.listings.removeAll { $0.kind == .equipmentOrVehicle && $0.seller == MarketFiller.owner }
            s.marketWorld = world
        }
    }

    private func buyFirst(_ e: inout GameEngine, trade: String, item: String, code: String) throws -> [String] {
        var problems: [String] = []
        let offers = e.machineOffers(tradeID: trade, equipmentID: item, countryCode: code)
        guard let offer = offers.first else { return ["\(code) \(trade).\(item) no offer"] }
        let spec = try XCTUnwrap(e.data.catalog[trade]?.allEquipment.first { $0.id == item })
        let catalog = MarketCatalog(state: e.state, data: e.data)
        let key = spec.vehicleModels?.first.map { ModelKey.vehicle(modelID: $0) } ?? ModelKey.equipment(trade: trade, equipmentID: item)
        let base = try XCTUnwrap(catalog.modelBase(key, countryCode: code))
        let reference = CentRounding.cents(e.state.marketWorld.market.referencePrice(countryCode: code, subject: .model(key), basePrice: base, ageYears: 0))
        if offer.sellerKind == .government, abs(offer.unitPrice - reference) > 1 { problems.append("\(code) \(trade).\(item) price \(offer.unitPrice) vs \(reference)") }
        let cashBefore = e.state.cash
        var result = MarketActionResult.refused("x")
        e.update { s, d, _ in
            let catalog = MarketCatalog(state: s, data: d)
            var world = s.marketWorld
            s.ensureComputerPlayers(world: &world, catalog: catalog)
            if case .failure(let error) = s.marketBuy(listingID: offer.id, buyer: s.playerOwner, quantity: 1, buyerCountryCode: code, world: &world, catalog: catalog) { result = .refused(error.refusalText) } else { result = .done(listingID: offer.id) }
            s.marketWorld = world
        }
        if case .refused(let why) = result { problems.append("\(code) \(trade).\(item) refused \(why)") }
        else if e.state.cash >= cashBefore { problems.append("\(code) \(trade).\(item) not charged") }
        return problems
    }

    func testFoundingBeforeAnyCompanyOfTheTradeExists() throws {
        var e = try MarketTestSupport.engine(country: "NO", funds: 50_000_000_000)
        emptyShop(&e)
        var problems: [String] = []
        for (trade, item) in owner { problems += try buyFirst(&e, trade: trade, item: item, code: "NO") }
        XCTAssertEqual(problems, [])
    }

    func testALoadedGameWithAnEmptyShopStillOffersTheItem() throws {
        var e = try MarketTestSupport.engine(country: "NO", funds: 50_000_000_000)
        let city = try XCTUnwrap(e.data.countries["NO"]?.cities.first?.id)
        for trade in ["mktg", "insbroker"] { guard case .success = e.startCompany(tradeID: trade, cityID: city, quickSetup: false) else { return XCTFail(trade) } }
        emptyShop(&e)
        var problems: [String] = []
        for (trade, item) in owner { problems += try buyFirst(&e, trade: trade, item: item, code: "NO") }
        XCTAssertEqual(problems, [])
    }

    func testEveryTradeEveryItemHasAnOfferInThreeCountries() throws {
        var problems: [String] = []
        for code in ["NO", "UK", "US"] where ProcessInfo.processInfo.environment["LEDGER_TRADE_COUNTRIES"].map({ $0.split(separator: ",").map(String.init).contains(code) }) ?? true {
            var e = try MarketTestSupport.engine(country: code, funds: 50_000_000_000)
            emptyShop(&e)
            for trade in e.data.catalog.all where SpecialFamilies.isStartable(trade) {
                for spec in trade.equipment where spec.cost > 0 && spec.id != "fit" {
                    if e.machineOffers(tradeID: trade.id, equipmentID: spec.id, countryCode: code).isEmpty { problems.append("\(code) \(trade.id).\(spec.id)") }
                }
            }
        }
        XCTAssertEqual(problems.prefix(40).joined(separator: "\n"), "", "\(problems.count) problems")
    }
}
