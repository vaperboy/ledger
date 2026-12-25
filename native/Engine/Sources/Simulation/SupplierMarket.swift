import Foundation
import GameCore
import Businesses
import PlayerMarket
import Production
import Finance

struct SupplierNeed {
    var good: GoodID
    var weekly: Double
    var target: Double
}

struct SupplierDelivery: Equatable {
    var units: Int
    var paid: Double
    var listedUnitPrice: Double
    var unitPrice: Double

    func adding(_ other: SupplierDelivery) -> SupplierDelivery {
        SupplierDelivery(units: units + other.units, paid: paid + other.paid, listedUnitPrice: listedUnitPrice, unitPrice: unitPrice)
    }
}

enum SupplierShortfall: Error, Equatable {
    case noOffer
    case notServed
    case refused(String)
}

extension GameState {
    func supplierSellerName(_ owner: OwnerRef, good: GoodID, catalog: MarketCatalog) -> String {
        let name = ComputerLandlords.isComputerPlayer(owner) ? ComputerLandlords.supplierName(owner, good: good, countries: catalog.data.countries)
            : marketSellerName(owner, role: .imports, catalog: catalog)
        return name.isEmpty ? "Market trader" : name
    }

    func supplierNeeds(of co: Company, data: GameData) -> [SupplierNeed] {
        guard GoodsFlow.plan(co) != nil, let bd = data.catalog[co.type] else { return [] }
        let w = World(state: self, data: data)
        let weeklyUnits = GoodsFlow.weeklyUnits(co, bd, w)
        let cover = GoodsFlow.coverWeeks(co)
        return weeklyUnits.filter { $0.good != OverheadShape.powerGood }.map { SupplierNeed(good: $0.good, weekly: $0.quantity, target: $0.quantity * cover) }.sorted { $0.good.rawValue < $1.good.rawValue }
    }

    func supplierOfferListings(good: GoodID, countryCode: String, world: MarketWorld) -> [Listing] {
        let today = marketToday
        let mirrored = Set(serverGoodsMirror.localIDs.values)
        var cheapest: [OwnerRef: Listing] = [:]
        for listing in world.market.listings where listing.kind == .goods && listing.good == good && listing.countryCode == countryCode
            && listing.seller != playerOwner && listing.isLive(on: today) && listing.unitPrice > 0 && !mirrored.contains(listing.id) {
            if let held = cheapest[listing.seller], (held.unitPrice, held.id) <= (listing.unitPrice, listing.id) { continue }
            cheapest[listing.seller] = listing
        }
        return cheapest.values.map(supplierStandingOrder).sorted { ($0.seller == MarketFiller.owner ? 1 : 0, $0.unitPrice, $0.id) < ($1.seller == MarketFiller.owner ? 1 : 0, $1.unitPrice, $1.id) }
    }

    func supplierStandingOrder(_ listing: Listing) -> Listing {
        guard listing.seller == MarketFiller.owner, let good = listing.good, GoodsMarket.priceClass(of: good) != nil else { return listing }
        var standing = listing
        standing.unitPrice = CentRounding.cents(listing.unitPrice * DeliveryRules.importFactor(self, countryCode: listing.countryCode))
        return standing
    }

    func supplierListing(sellerID: String, good: GoodID, countryCode: String, world: MarketWorld) -> Listing? {
        supplierOfferListings(good: good, countryCode: countryCode, world: world).first { $0.seller.computerID == sellerID }
    }

    mutating func supplierOpenListing(sellerID: String, good: GoodID, countryCode: String, quantity: Int, price: Double, world: inout MarketWorld, catalog: MarketCatalog) -> Listing? {
        let owner = OwnerRef.player(sellerID)
        guard owner != playerOwner, !serverGoodsMirror.localIDs.keys.contains(sellerID), let base = catalog.goodBase(good, countryCode: countryCode) else { return nil }
        if owner == MarketFiller.owner, GoodsMarket.priceClass(of: good) != nil {
            refreshImportOffers(world: &world, catalog: catalog, onlyCountry: countryCode)
            return importListing(of: good, countryCode: countryCode, world: world).map(supplierStandingOrder)
        }
        let units = owner == MarketFiller.owner ? quantity : min(quantity, marketStock(of: owner, good: good, countryCode: countryCode))
        guard units > 0 else { return nil }
        let band = PriceBand.range(reference: world.market.referencePrice(countryCode: countryCode, subject: .good(good), basePrice: base, ageYears: 0))
        let listed = CentRounding.cents(min(max(price, (band.lowerBound * 100).rounded(.up) / 100), (band.upperBound * 100).rounded(.down) / 100))
        let request = ListingRequest(seller: owner, kind: .goods, countryCode: countryCode, good: good, quantity: units, unitPrice: listed)
        guard case .success(let id) = marketList(request, world: &world, catalog: catalog) else { return nil }
        return world.market.listing(id)
    }

    func supplierPrice(listed: Double, companyID: Int, good: GoodID) -> Double {
        let rate = SupplierBook.groupRate(self, companyID: companyID, good: good)
        return CentRounding.cents(listed * (1 - rate))
    }

    func supplierIsFiller(_ sellerID: String) -> Bool { sellerID == MarketFiller.owner.computerID }

    func supplierCapacity(sellerID: String, good: GoodID, countryCode: String) -> Int {
        supplierIsFiller(sellerID) ? Int.max / 4 : marketStock(of: OwnerRef.player(sellerID), good: good, countryCode: countryCode)
    }

    func supplierFreeCapacity(sellerID: String, good: GoodID, countryCode: String, excluding companyID: Int? = nil) -> Int {
        max(0, supplierCapacity(sellerID: sellerID, good: good, countryCode: countryCode) - SupplierBook.promised(self, sellerID: sellerID, good: good, excluding: companyID))
    }

    mutating func supplierBuy(listing: Listing, quantity: Int, unitPrice: Double, companyID: Int, buyerCountryCode: String,
                              world: inout MarketWorld, catalog: MarketCatalog, atOnce: Bool = false, weather: WeatherTables? = nil, arrivalDays: Int? = nil) -> Result<SupplierDelivery, SupplierShortfall> {
        guard quantity > 0, let index = world.market.listingIndex(listing.id) else { return .failure(.noOffer) }
        let listed = world.market.listings[index].unitPrice
        let carriedImport = listing.seller == MarketFiller.owner && listing.good.flatMap({ GoodsMarket.priceClass(of: $0) }) != nil
        let speed = DeliveryRules.speed(self, sellerID: listing.seller.computerID)
        var price = CentRounding.cents(unitPrice + DeliveryRules.feePerUnit(listing.good ?? GoodID(rawValue: ""), price: unitPrice, speed: speed, imported: carriedImport))
        let road = TrafficRules.deliveryLevel(self, companyID: companyID, sellerID: listing.seller.computerID)
        price = CentRounding.cents(price * TrafficRules.costFactor(level: road, night: TrafficRules.nightDelivery(self, companyID: companyID)))
        if let base = marketBasePrice(of: listing, catalog: catalog) {
            let band = PriceBand.range(reference: world.market.bandReference(for: listing, basePrice: base))
            price = min(max(price, CentRounding.cents((band.lowerBound * 100).rounded(.up) / 100)), CentRounding.cents((band.upperBound * 100).rounded(.down) / 100))
        }
        world.market.listings[index].unitPrice = price
        let cashBefore = cash
        let deliveriesBefore = world.deliveries.count
        let outcome = marketBuy(listingID: listing.id, buyer: playerOwner, quantity: quantity, buyerCountryCode: buyerCountryCode, world: &world, catalog: catalog)
        if let restored = world.market.listingIndex(listing.id) { world.market.listings[restored].unitPrice = listed }
        guard case .success = outcome else {
            if case .failure(let error) = outcome { return .failure(.refused(error.refusalText)) }
            return .failure(.notServed)
        }
        for k in world.deliveries.indices where k >= deliveriesBefore {
            if atOnce || !carriedImport { world.deliveries[k].arrivesOnDay = marketToday }
            if !atOnce && speed != .normal { world.deliveries[k].arrivesOnDay = marketToday + DeliveryRules.days(speed, imported: carriedImport) }
            if !atOnce { world.deliveries[k].arrivesOnDay += TrafficRules.extraDays(world.deliveries[k].arrivesOnDay - marketToday, level: road) }
            if !atOnce, let weather { world.deliveries[k].arrivesOnDay += weatherDelayDays(countryCode: buyerCountryCode, tables: weather) }
            if let arrivalDays { world.deliveries[k].arrivesOnDay = marketToday + arrivalDays }
            world.deliveries[k].forBusiness = companyID
        }
        arriveMarketDeliveries(world: &world)
        return .success(SupplierDelivery(units: quantity, paid: cashBefore - cash, listedUnitPrice: listed, unitPrice: price))
    }

    func weatherDelayDays(countryCode: String, tables: WeatherTables) -> Int {
        return Weather.day(country: countryCode, week: week, day: day, seed: seed, tables: tables).deliveriesLate ? 1 : 0
    }

    mutating func supplierOwnSupply(good: GoodID, quantity: Int, companyID: Int, countryCode: String, regions: RegionTable, stockNow: Bool = true) -> SupplierDelivery? {
        let whole = min(quantity, Int(stockHeld(of: good).rounded(.down)))
        guard whole > 0 else { return nil }
        let carriage = ownCarriage(good: good, quantity: Double(whole), to: countryCode, regions: regions)
        if carriage > 0 {
            Payments.companyPays(&self, companyID: companyID, amount: carriage, category: "cogs", label: "Freight and customs on your own goods")
        }
        let moved = consumeStock(good: good, quantity: Double(whole))
        let units = moved.taken.reduce(0) { $0 + $1.quantity }
        let cost = moved.taken.reduce(0) { $0 + $1.quantity * $1.unitCost }
        let count = Int(units.rounded(.down))
        guard count > 0 else { return nil }
        let unit = cost / max(1, units)
        if stockNow { addMarketStock(owner: playerOwner, good: good, quantity: count, unitCost: unit, countryCode: countryCode, forBusiness: companyID) }
        return SupplierDelivery(units: count, paid: 0, listedUnitPrice: unit, unitPrice: unit)
    }
}

extension GameState {
    func supplierIsExternal(_ sellerID: String) -> Bool { sellerID.hasPrefix(Self.externalPrefix) }

    func supplierExternalOffers(good: GoodID, buyer co: Company, data: GameData) -> [(seller: Company, offer: ExternalSupply.Offer)] {
        let w = World(state: self, data: data)
        return companies.compactMap { seller -> (seller: Company, offer: ExternalSupply.Offer)? in
            guard seller.id != co.id, seller.countryCode == co.countryCode, ExternalSupply.good(of: seller.type) == good, let bd = data.catalog[seller.type],
                  let offer = ExternalSupply.offer(self, seller, bd, w), offer.good == good else { return nil }
            return (seller: seller, offer: offer)
        }.sorted { ($0.offer.unitPrice, $0.seller.id) < ($1.offer.unitPrice, $1.seller.id) }
    }

    func supplierExternalOffer(sellerID: String, good: GoodID, buyer co: Company, data: GameData) -> (seller: Company, offer: ExternalSupply.Offer)? {
        supplierExternalOffers(good: good, buyer: co, data: data).first { Self.externalPrefix + String($0.seller.id) == sellerID }
    }

    mutating func supplierExternalDeliver(seller: Company, offer: ExternalSupply.Offer, quantity: Int, companyID: Int, countryCode: String, catalog: MarketCatalog, stockNow: Bool = true) -> SupplierDelivery? {
        let capacity = Int(offer.unitsPerWeek)
        let order = max(1, SupplierBook.contracts(self, companyID: companyID, good: offer.good).first?.unitsPerWeek ?? quantity)
        let clients = SupplierBook.clients(self, sellerID: Self.externalPrefix + String(seller.id))
        let share = SupplierRules.overbookedShare(limit: SupplierRules.clientLimit(capacity: capacity, order: order), clients: clients)
        let units = Int((Double(min(quantity, capacity)) * share).rounded(.down))
        guard units > 0 else { return nil }
        let price = supplierPrice(listed: offer.unitPrice, companyID: companyID, good: offer.good)
        let paid = CentRounding.cents(price * Double(units))
        let name = catalog.production.good(offer.good)?.name ?? offer.good.rawValue
        Ledger.moveRaw(&self, -paid, businessID: companyID)
        Payments.companyReceives(&self, companyID: seller.id, amount: paid, category: "rev", label: "Supplies of \(name.lowercased()) to a business of yours")
        GoodsMarket.bought(&self, offer.good, countryCode, units: Double(units))
        GoodsMarket.offered(&self, offer.good, countryCode, units: Double(units))
        if stockNow { addMarketStock(owner: playerOwner, good: offer.good, quantity: units, unitCost: price, countryCode: countryCode, forBusiness: companyID) }
        return SupplierDelivery(units: units, paid: paid, listedUnitPrice: offer.unitPrice, unitPrice: price)
    }
}

enum SupplierRestock {
    static func run(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        guard s.companies.indices.contains(i), s.companies[i].status == .open, GoodsFlow.plan(s.companies[i]) != nil else { return }
        let co = s.companies[i]
        endExpired(&s, co)
        let first = SupplierBook.contracts(s, companyID: co.id).isEmpty
        if first { GameEngine.pickCheapest(&s, data: data, companyID: co.id) }
        let contracts = SupplierBook.contracts(s, companyID: co.id)
        warnAboutMissingSuppliers(&s, companyIndex: i, contracts: contracts, data: data)
        guard !contracts.isEmpty else { return }
        s.companies[i].inventory += purchase(&s, companyIndex: i, data: data, budget: GoodsFlow.restockBudget(s, s.companies[i], data: data), openingTargets: nil, atOnce: first)
    }

    static func buyOpeningStock(_ s: inout GameState, businessID: Int, data: GameData) -> Double {
        guard let i = s.companyIndex(businessID), let bd = data.catalog[s.companies[i].type], let plan = GoodsFlow.plan(s.companies[i]) else { return 0 }
        GameEngine.pickCheapest(&s, data: data, companyID: businessID)
        let co = s.companies[i]
        let w = World(state: s, data: data)
        let value = GoodsFlow.openingValue(co, bd, w) * OpeningChecklist.openingStockShare(co)
        var targets: [GoodID: Double] = [:]
        for need in GoodsFlow.stockNeeds(valueAtReference: value, plan: plan, co, w) { targets[need.good, default: 0] += need.quantity }
        return purchase(&s, companyIndex: i, data: data, budget: GoodsFlow.openingBudget(s, data: data), openingTargets: targets, atOnce: true)
    }

    private static func purchase(_ s: inout GameState, companyIndex i: Int, data: GameData, budget startingBudget: Double, openingTargets: [GoodID: Double]?, atOnce: Bool) -> Double {
        s.refreshImportWarehouses(data: data)
        let co = s.companies[i]
        let contracts = SupplierBook.contracts(s, companyID: co.id)
        guard !contracts.isEmpty else { return 0 }
        let catalog = MarketCatalog(state: s, data: data)
        var world = s.marketWorld
        s.ensureComputerPlayers(world: &world, catalog: catalog)
        s.refreshImportOffers(world: &world, catalog: catalog, onlyCountry: co.countryCode)
        var budget = startingBudget
        var spent = 0.0
        let needs = s.supplierNeeds(of: co, data: data)
        let incoming = s.marketGoodsInTransit(to: s.playerOwner, world: world, forBusiness: co.id)
        var covered: [String] = []
        for good in Set(contracts.map(\.good)).sorted(by: { $0.rawValue < $1.rawValue }) {
            let list = SupplierBook.contracts(s, companyID: co.id, good: good)
            guard var need = needs.first(where: { $0.good == good }) else { continue }
            if ServiceHelp.isService(good) {
                for contract in list { agreeHelp(&s, company: co, contract: contract, world: world, data: data) }
                continue
            }
            let peakKey = "supPk:" + good.rawValue
            let peak = max(need.weekly, s.companies[i].num(peakKey) * recentPeakFade)
            if let targets = openingTargets {
                need.target = targets[good] ?? 0
            } else {
                s.companies[i].set(peakKey, .number(peak))
                need.target = max(need.target, peak * GoodsFlow.coverWeeks(co))
                if GoodsFlow.weeklyValue(co) > 0, let seller = list.first(where: { $0.sellerID != nil })?.sellerID, !s.supplierIsExternal(seller), GoodsMarket.priceClass(of: good) != nil {
                    let days = DeliveryRules.days(DeliveryRules.speed(s, sellerID: seller), imported: s.supplierIsFiller(seller))
                    need.target += need.weekly * Double(days) / 7
                }
            }
            let own = list.contains { $0.isOwn }
            let stored = own ? s.suppliedStockQuantity(good: good, countryCode: co.countryCode, forBusiness: co.id)
                : s.marketStockQuantity(of: s.playerOwner, good: good, countryCode: co.countryCode, forBusiness: co.id)
            let held = stored + Double(incoming[good] ?? 0)
            var missing = Int((need.target - held).rounded(.up))
            var failed: [(contract: SupplierContract, missing: Int)] = []
            for contract in list {
                var cap = contract.unitsPerWeek
                let wanted = SupplierRules.weeklyOrder(need: peak)
                if wanted > cap {
                    let room = contract.sellerID.map { id in s.supplierIsExternal(id) ? Int(s.supplierExternalOffer(sellerID: id, good: good, buyer: co, data: data)?.offer.unitsPerWeek ?? 0) - SupplierBook.promised(s, sellerID: id, good: good, excluding: co.id) : s.supplierFreeCapacity(sellerID: id, good: good, countryCode: co.countryCode, excluding: co.id) } ?? wanted
                    cap = max(cap, min(wanted, room))
                    if cap != contract.unitsPerWeek { SupplierBook.update(&s, companyID: co.id, good: good, key: contract.key) { $0.unitsPerWeek = cap } }
                }
                guard missing > 0 else { markServed(&s, co.id, contract); continue }
                let imports = contract.sellerID.map(s.supplierIsFiller) == true && GoodsMarket.priceClass(of: good) != nil
                let amount = openingTargets != nil || imports ? missing : min(cap, missing)
                var got: SupplierDelivery?
                if contract.isOwn {
                    got = s.supplierOwnSupply(good: good, quantity: amount, companyID: co.id, countryCode: co.countryCode, regions: catalog.regions)
                } else if let sellerID = contract.sellerID, s.supplierIsExternal(sellerID) {
                    if let ext = s.supplierExternalOffer(sellerID: sellerID, good: good, buyer: co, data: data) {
                        got = s.supplierExternalDeliver(seller: ext.seller, offer: ext.offer, quantity: amount, companyID: co.id, countryCode: co.countryCode, catalog: catalog)
                    }
                } else if let sellerID = contract.sellerID {
                    var remaining = amount
                    var rounds = 0
                    var blockedByBudget = false
                    while remaining > 0, rounds < 4 {
                        rounds += 1
                        guard let listing = s.supplierListing(sellerID: sellerID, good: good, countryCode: co.countryCode, world: world)
                                ?? s.supplierOpenListing(sellerID: sellerID, good: good, countryCode: co.countryCode, quantity: remaining, price: contract.unitPrice, world: &world, catalog: catalog) else { break }
                        let price = s.supplierPrice(listed: listing.unitPrice, companyID: co.id, good: good)
                        let units = min(remaining, imports ? remaining : listing.quantity, Int(budget / max(0.01, price)))
                        if units <= 0 { blockedByBudget = budget <= 0; break }
                        guard case .success(let bought) = s.supplierBuy(listing: listing, quantity: units, unitPrice: price, companyID: co.id,
                                                                        buyerCountryCode: co.countryCode, world: &world, catalog: catalog, atOnce: atOnce, weather: data.balance.weather) else { break }
                        budget -= bought.paid
                        remaining -= bought.units
                        got = got.map { $0.adding(bought) } ?? bought
                    }
                    if got == nil && blockedByBudget { markServed(&s, co.id, contract); continue }
                }
                guard let got else {
                    noteMiss(&s, contract)
                    fail(&s, co, contract)
                    if openingTargets == nil { failed.append((contract, amount)) }
                    continue
                }
                spent += contract.isOwn ? got.unitPrice * Double(got.units) : got.paid
                record(&s, co.id, contract, got)
                missing -= got.units
            }
            var asked = false
            if !failed.isEmpty {
                s.marketWorld = world
                for miss in failed where SupplierFailure.ask(&s, data: data, company: co, contract: miss.contract, missing: miss.missing) { asked = true }
            }
            if !asked, missing > 0, list.contains(where: { !$0.isOwn && $0.sellerID.map(s.supplierIsFiller) != true }),
               GoodsMarket.priceClass(of: good) != nil, let listing = s.importListing(of: good, countryCode: co.countryCode, world: world).map(s.supplierStandingOrder) {
                let price = s.supplierPrice(listed: listing.unitPrice, companyID: co.id, good: good)
                let units = min(missing, Int(budget / max(0.01, price)))
                if units > 0, case .success(let bought) = s.supplierBuy(listing: listing, quantity: units, unitPrice: price, companyID: co.id,
                                                                       buyerCountryCode: co.countryCode, world: &world, catalog: catalog, atOnce: atOnce, weather: data.balance.weather) {
                    budget -= bought.paid
                    spent += bought.paid
                    missing -= bought.units
                }
            }
            if missing <= 0 { covered.append(good.rawValue) }
        }
        s.companies[i].set(GoodsFlow.coveredKey, covered.isEmpty ? .null : .array(covered.map { .string($0) }))
        s.marketWorld = world
        let ordered = s.marketGoodsInTransit(to: s.playerOwner, world: world, forBusiness: co.id)
        s.companies[i].set(GoodsFlow.orderedKey, ordered.isEmpty ? .null : .object(Dictionary(uniqueKeysWithValues: ordered.map { ($0.key.rawValue, JSONValue.number(Double($0.value))) })))
        return spent
    }

    static func agreeHelp(_ s: inout GameState, company co: Company, contract: SupplierContract, world: MarketWorld, data: GameData) {
        guard let seller = contract.sellerID else { return }
        var price: Double?
        if s.supplierIsExternal(seller) {
            price = s.supplierExternalOffer(sellerID: seller, good: contract.good, buyer: co, data: data)?.offer.unitPrice
            if price == nil {
                noteMiss(&s, contract)
                fail(&s, co, contract)
                return
            }
        } else {
            price = s.supplierListing(sellerID: seller, good: contract.good, countryCode: co.countryCode, world: world)?.unitPrice
        }
        guard let price, price != contract.unitPrice else { return }
        SupplierBook.update(&s, companyID: co.id, good: contract.good, key: contract.key) { $0.unitPrice = price }
    }

    static let noticeEveryWeeks = 4
    static let recentPeakFade = 0.85

    static func warnAboutMissingSuppliers(_ s: inout GameState, companyIndex i: Int, contracts: [SupplierContract], data: GameData) {
        let co = s.companies[i]
        guard s.week - co.int("supNote", -noticeEveryWeeks) >= noticeEveryWeeks else { return }
        let served = Set(contracts.map(\.good))
        let catalog = MarketCatalog(state: s, data: data)
        let short = s.supplierNeeds(of: co, data: data).filter { need in
            catalog.production.good(need.good)?.kind != .service && !served.contains(need.good) && s.marketStockQuantity(of: s.playerOwner, good: need.good, countryCode: co.countryCode, forBusiness: co.id) < need.weekly * 0.5
        }.compactMap { catalog.production.good($0.good)?.name.lowercased() }
        guard !short.isEmpty else { return }
        s.companies[i].set("supNote", s.week)
        _ = s.addMessage(kind: "info", from: co.name, title: "\(co.name) has no supplier for \(short.prefix(3).joined(separator: ", "))",
                         body: "\(co.name) buys nothing of these goods until you pick a supplier. Open its Suppliers page and pick one for each good.", companyID: co.id, tone: "bad")
    }

    static func markServed(_ s: inout GameState, _ companyID: Int, _ c: SupplierContract) {
        let week = s.week
        SupplierBook.update(&s, companyID: companyID, good: c.good, key: c.key) { $0.lastDeliveryWeek = week }
    }

    static func noteMiss(_ s: inout GameState, _ c: SupplierContract) {
        guard let id = c.sellerID else { return }
        let week = s.week
        SupplierBook.updateStanding(&s, sellerID: id) { $0.weeksMissed += 1; $0.lastMissWeek = week; $0.record(week: week, onTime: false) }
    }

    static func record(_ s: inout GameState, _ companyID: Int, _ c: SupplierContract, _ got: SupplierDelivery) {
        SupplierBook.noteDelivery(&s, c, units: got.units)
        let week = s.week
        SupplierBook.update(&s, companyID: companyID, good: c.good, key: c.key) {
            $0.lastDeliveryWeek = week
            $0.unitPrice = got.unitPrice
            $0.delivered += got.units
            $0.spent += got.paid
            $0.saved += max(0, got.listedUnitPrice - got.unitPrice) * Double(got.units)
        }
    }

    static func fail(_ s: inout GameState, _ co: Company, _ c: SupplierContract) {
        guard s.week - c.lastDeliveryWeek >= SupplierRules.silentWeeksLimit else { return }
        SupplierBook.remove(&s, companyID: co.id, good: c.good, key: c.key)
        _ = s.addMessage(kind: "info", from: c.sellerName, title: "Your supplier stopped delivering",
                         body: "\(c.sellerName) has \(ServiceHelp.isService(c.good) ? "not helped" : "not delivered") for \(SupplierRules.silentWeeksLimit) weeks, so the supply for \(co.name) has ended. Pick a new supplier for this good.",
                         companyID: co.id, tone: "bad")
    }

    static func endExpired(_ s: inout GameState, _ co: Company) {
        for c in SupplierBook.contracts(s, companyID: co.id) where c.isOnNotice && c.noticeEndWeek <= s.week {
            SupplierBook.remove(&s, companyID: co.id, good: c.good, key: c.key)
            _ = s.addMessage(kind: "info", from: c.sellerName, title: "Supply ended",
                             body: "The notice ran out, so \(c.sellerName) no longer supplies \(co.name).", companyID: co.id, tone: "n")
        }
        for c in SupplierBook.contracts(s, companyID: co.id) where !c.isOnNotice && c.endWeek <= s.week {
            let length = max(1, c.endWeek - c.startWeek)
            let week = s.week
            SupplierBook.update(&s, companyID: co.id, good: c.good, key: c.key) { $0.startWeek = week; $0.endWeek = week + length }
            _ = s.addMessage(kind: "info", from: c.sellerName, title: "A supply contract was renewed",
                             body: "The supply of this good from \(c.sellerName) to \(co.name) ran its length and continues on the same terms. End it on the Suppliers page if you want to stop.",
                             companyID: co.id, tone: "n")
        }
    }
}
