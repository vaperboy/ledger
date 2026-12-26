import Foundation
import GameCore
import Businesses
import PlayerMarket
import Production

public struct SupplyLine: Equatable, Sendable, Identifiable {
    public var id: String { good.rawValue }
    public var good: GoodID
    public var name: String
    public var unitName: String
    public var sellerID: String?
    public var sellerName: String?
    public var perWeek: Int
    public var onHand: Int
    public var onTheWay: Int
    public var arrivesInDays: Int?
    public var runsOutInDays: Int
    public var leadDays: Int
    public var isShort: Bool
    public var orderUnits: Int

    public var orderByDays: Int { runsOutInDays - leadDays }
    public var isLate: Bool { isShort && orderByDays < 0 }
}

public struct SupplyOutlook: Equatable, Sendable, Identifiable {
    public var id: Int { companyID }
    public var companyID: Int
    public var companyName: String
    public var byHand: Bool
    public var lines: [SupplyLine]

    public var short: [SupplyLine] { lines.filter(\.isShort) }
    public var runsOutInDays: Int? { short.map(\.runsOutInDays).min() }
    public var lastOrderInDays: Int? { short.map(\.orderByDays).min() }
}

public struct SupplyOrderResult: Equatable, Sendable {
    public var orders: Int = 0
    public var units: Int = 0
    public var paid: Double = 0
    public var arrivesInDays: Int = 0
    public var refusal: String? = nil

    mutating func add(_ other: SupplyOrderResult) {
        orders += other.orders
        units += other.units
        paid += other.paid
        arrivesInDays = max(arrivesInDays, other.arrivesInDays)
        refusal = refusal ?? other.refusal
    }
}

enum SupplyOrders {
    static let ruleKey = "mso"
    static let ownGoodsKey = "mog"
    static let weeksNeeded = 2.0

    static func byHand(_ co: Company) -> Bool { !Delegation.hasManager(co) }

    static func leadDays(speed: DeliverySpeed, imported: Bool) -> Int {
        switch speed {
        case .cheap: return 2
        case .normal: return imported ? 2 : 1
        case .fast: return 1
        }
    }

    static func leadDays(_ s: GameState, sellerID: String?, good: GoodID) -> Int {
        guard let sellerID, !s.supplierIsExternal(sellerID) else { return 1 }
        let imported = s.supplierIsFiller(sellerID) && GoodsMarket.priceClass(of: good) != nil
        return leadDays(speed: DeliveryRules.speed(s, sellerID: sellerID), imported: imported)
    }

    static func daysToNextUse(_ s: GameState, _ co: Company) -> Int {
        let wait = (GameCalendar.slot(ofCompany: co.id) - s.day + 7) % 7
        return wait == 0 ? 7 : wait
    }

    static func outlook(_ s: GameState, _ co: Company, data: GameData) -> SupplyOutlook {
        let empty = SupplyOutlook(companyID: co.id, companyName: co.name, byHand: byHand(co), lines: [])
        guard co.status.isLive, GoodsFlow.plan(co) != nil, let bd = data.catalog[co.type] else { return empty }
        if co.status == .setup && SalesItems.listedCount(co, bd) == 0 { return empty }
        let catalog = MarketCatalog(state: s, data: data)
        let world = s.marketWorld
        let today = s.marketToday
        let next = daysToNextUse(s, co)
        let cover = GoodsFlow.coverWeeks(co)
        let uses = GoodsFlow.weeklyUnits(co, bd, World(state: s, data: data), headroom: false)
        let lines: [SupplyLine] = uses.compactMap { use -> SupplyLine? in
            guard use.good != OverheadShape.powerGood, !ServiceHelp.isService(use.good), use.quantity > 0.0001 else { return nil }
            let contract = SupplierBook.contracts(s, companyID: co.id, good: use.good).first
            let own = contract?.isOwn == true
            let held = own ? s.suppliedStockQuantity(good: use.good, countryCode: co.countryCode, forBusiness: co.id)
                : GoodsFlow.stockOnHand(s, co, good: use.good)
            let coming = world.deliveries.filter { $0.buyer == s.playerOwner && $0.forBusiness == co.id && $0.good == use.good && $0.assets.isEmpty }
            let onTheWay = coming.reduce(0) { $0 + $1.quantity }
            let inTime = coming.filter { $0.arrivesOnDay <= today + next }.reduce(0) { $0 + $1.quantity }
            let perWeek = max(1, Int(saturating: use.quantity.rounded(.up)))
            let onHand = Int(saturating: held.rounded(.down))
            let weeks = Int((held + Double(inTime)) / use.quantity + 0.000001)
            let good = catalog.production.good(use.good)
            return SupplyLine(good: use.good, name: good?.name ?? use.good.rawValue, unitName: good?.unit.marketName ?? "",
                              sellerID: contract?.sellerID, sellerName: contract?.sellerName, perWeek: perWeek, onHand: onHand, onTheWay: onTheWay,
                              arrivesInDays: coming.map { max(0, $0.arrivesOnDay - today) }.min(), runsOutInDays: weeks == 0 ? 0 : next + 7 * (weeks - 1),
                              leadDays: leadDays(s, sellerID: contract?.sellerID, good: use.good),
                              isShort: byHand(co) && held + Double(onTheWay) + 0.000001 < use.quantity * weeksNeeded,
                              orderUnits: max(1, Int(saturating: (use.quantity * (1 + cover) - held).rounded(.up)) - onTheWay))
        }
        var result = empty
        result.lines = lines.sorted { ($0.runsOutInDays, $0.name) < ($1.runsOutInDays, $1.name) }
        return result
    }

    static func place(_ s: inout GameState, data: GameData, companyID: Int, only good: GoodID?) -> SupplyOrderResult {
        var total = SupplyOrderResult()
        guard let co = s.company(companyID), co.status.isLive else { return SupplyOrderResult(refusal: "This company cannot order now.") }
        let lines = outlook(s, co, data: data).lines.filter { line in
            good == nil ? line.isShort : line.good == good
        }
        if good != nil, let line = lines.first, !line.isShort, line.onTheWay > 0 { return SupplyOrderResult(refusal: "That is already on the way.") }
        guard !lines.isEmpty else { return SupplyOrderResult(refusal: "Nothing needs ordering.") }
        if lines.contains(where: { $0.sellerName == nil }) {
            _ = GameEngine.pickOwn(&s, data: data, companyID: companyID)
            _ = GameEngine.pickCheapest(&s, data: data, companyID: companyID)
        }
        s.refreshImportWarehouses(data: data)
        let catalog = MarketCatalog(state: s, data: data)
        var world = s.marketWorld
        s.ensureComputerPlayers(world: &world, catalog: catalog)
        s.refreshImportOffers(world: &world, catalog: catalog, onlyCountry: co.countryCode)
        for line in lines { total.add(order(&s, data: data, company: co, line: line, world: &world, catalog: catalog)) }
        s.marketWorld = world
        if let i = s.companyIndex(companyID) { s.companies[i].inventory += total.paid }
        refreshOrdered(&s, companyID: companyID)
        if total.orders > 0 { total.refusal = nil }
        return total
    }

    private static func order(_ s: inout GameState, data: GameData, company co: Company, line: SupplyLine, world: inout MarketWorld, catalog: MarketCatalog) -> SupplyOrderResult {
        let good = line.good
        let contracts = SupplierBook.contracts(s, companyID: co.id, good: good)
        guard !contracts.isEmpty else { return SupplyOrderResult(refusal: "Nobody sells \(line.name.lowercased()) right now.") }
        var result = SupplyOrderResult()
        var missing = line.orderUnits
        var short: String? = nil
        for contract in contracts where missing > 0 {
            let lead = leadDays(s, sellerID: contract.sellerID, good: good)
            var got: SupplierDelivery?
            if contract.isOwn {
                got = s.supplierOwnSupply(good: good, quantity: missing, companyID: co.id, countryCode: co.countryCode, regions: catalog.regions, stockNow: false)
                if let got { world.deliveries.append(Delivery(buyer: s.playerOwner, good: good, quantity: got.units, from: co, unitCost: got.unitPrice, arrivesOnDay: s.marketToday + lead)) }
                if got == nil { short = "Your own production holds none of this now." }
            } else if contract.isPlayerDeal {
                continue
            } else if let sellerID = contract.sellerID, s.supplierIsExternal(sellerID) {
                if let ext = s.supplierExternalOffer(sellerID: sellerID, good: good, buyer: co, data: data) {
                    let price = ext.offer.unitPrice
                    let affordable = min(missing, Int(s.cash / max(0.01, price)))
                    if affordable > 0 {
                        got = s.supplierExternalDeliver(seller: ext.seller, offer: ext.offer, quantity: affordable, companyID: co.id, countryCode: co.countryCode, catalog: catalog, stockNow: false)
                        if let got { world.deliveries.append(Delivery(buyer: s.playerOwner, good: good, quantity: got.units, from: co, unitCost: got.unitPrice, arrivesOnDay: s.marketToday + lead)) }
                    } else {
                        short = "Not enough in the account for that order."
                    }
                }
            } else if let sellerID = contract.sellerID {
                got = buy(&s, data: data, company: co, sellerID: sellerID, good: good, quantity: missing, price: contract.unitPrice, lead: lead, world: &world, catalog: catalog, short: &short)
            }
            guard let got else {
                if !contract.isOwn, short == nil {
                    SupplierRestock.noteMiss(&s, contract)
                    s.marketWorld = world
                    if SupplierFailure.ask(&s, data: data, company: co, contract: contract, missing: missing) {
                        return SupplyOrderResult(refusal: "\(contract.sellerName) could not deliver. Choose what to do.")
                    }
                }
                continue
            }
            SupplierRestock.record(&s, co.id, contract, got)
            missing -= got.units
            result.units += got.units
            result.paid += got.paid
            result.arrivesInDays = max(result.arrivesInDays, lead)
        }
        if missing > 0, GoodsMarket.priceClass(of: good) != nil, contracts.contains(where: { !$0.isOwn && $0.sellerID.map(s.supplierIsFiller) != true }),
           let listing = s.importListing(of: good, countryCode: co.countryCode, world: world).map(s.supplierStandingOrder) {
            let lead = line.leadDays
            let price = listing.unitPrice
            let units = min(missing, Int(s.cash / max(0.01, price)))
            if units > 0, case .success(let got) = s.supplierBuy(listing: listing, quantity: units, unitPrice: price, companyID: co.id, buyerCountryCode: co.countryCode,
                                                                 world: &world, catalog: catalog, arrivalDays: lead) {
                missing -= got.units
                result.units += got.units
                result.paid += got.paid
                result.arrivesInDays = max(result.arrivesInDays, lead)
            }
        }
        if result.units > 0 { result.orders = 1 } else { result.refusal = short ?? "Nobody can deliver \(line.name.lowercased()) right now." }
        return result
    }

    private static func buy(_ s: inout GameState, data: GameData, company co: Company, sellerID: String, good: GoodID, quantity: Int, price: Double, lead: Int,
                            world: inout MarketWorld, catalog: MarketCatalog, short: inout String?) -> SupplierDelivery? {
        var remaining = quantity
        var got: SupplierDelivery?
        var rounds = 0
        while remaining > 0, rounds < 4 {
            rounds += 1
            guard let listing = s.supplierListing(sellerID: sellerID, good: good, countryCode: co.countryCode, world: world) else { break }
            let unit = listing.unitPrice
            let imports = s.supplierIsFiller(sellerID) && GoodsMarket.priceClass(of: good) != nil
            let units = min(remaining, imports ? remaining : listing.quantity, Int(s.cash / max(0.01, unit)))
            guard units > 0 else {
                if s.cash < unit { short = "Not enough in the account for that order." }
                break
            }
            guard case .success(let bought) = s.supplierBuy(listing: listing, quantity: units, unitPrice: unit, companyID: co.id, buyerCountryCode: co.countryCode,
                                                            world: &world, catalog: catalog, arrivalDays: lead) else { break }
            remaining -= bought.units
            got = got.map { $0.adding(bought) } ?? bought
        }
        return got
    }

    static func keepDeals(_ s: inout GameState, companyIndex i: Int, data: GameData) {
        guard s.companies.indices.contains(i), s.companies[i].status == .open, GoodsFlow.plan(s.companies[i]) != nil else { return }
        let co = s.companies[i]
        SupplierRestock.endExpired(&s, co)
        if SupplierBook.contracts(s, companyID: co.id).isEmpty {
            GameEngine.pickOwn(&s, data: data, companyID: co.id)
            GameEngine.pickCheapest(&s, data: data, companyID: co.id)
        }
        let contracts = SupplierBook.contracts(s, companyID: co.id)
        SupplierRestock.warnAboutMissingSuppliers(&s, companyIndex: i, contracts: contracts, data: data)
        let world = s.marketWorld
        for contract in contracts where ServiceHelp.isService(contract.good) { SupplierRestock.agreeHelp(&s, company: co, contract: contract, world: world, data: data) }
        let covered = outlook(s, co, data: data).lines.filter { $0.onHand + $0.onTheWay >= $0.perWeek && $0.sellerName != nil }.map(\.good.rawValue)
        s.companies[i].set(GoodsFlow.coveredKey, covered.isEmpty ? .null : .array(covered.map { .string($0) }))
        refreshOrdered(&s, companyID: co.id)
    }

    static func refreshOrdered(_ s: inout GameState) {
        for co in s.companies where byHand(co) && !co.value(GoodsFlow.orderedKey).isNull { refreshOrdered(&s, companyID: co.id) }
    }

    static func refreshOrdered(_ s: inout GameState, companyID: Int) {
        guard let i = s.companyIndex(companyID) else { return }
        let ordered = s.marketGoodsInTransit(to: s.playerOwner, world: s.marketWorld, forBusiness: companyID)
        s.companies[i].set(GoodsFlow.orderedKey, ordered.isEmpty ? .null : .object(Dictionary(uniqueKeysWithValues: ordered.map { ($0.key.rawValue, JSONValue.number(Double($0.value))) })))
    }

    static func orderOwnGoodsByHand(_ s: inout GameState, data: GameData) {
        guard s.rest[ownGoodsKey] == nil else { return }
        s.rest[ownGoodsKey] = .bool(true)
        for id in s.companies.filter({ $0.status.isLive }).map(\.id).sorted() { GameEngine.pickOwn(&s, data: data, companyID: id, replacing: true) }
    }

    static func noteRuleChange(_ s: inout GameState) {
        guard s.rest[ruleKey] == nil else { return }
        s.rest[ruleKey] = .bool(true)
        let affected = s.companies.filter { $0.status.isLive && byHand($0) && GoodsFlow.plan($0) != nil && !$0.value("slotRun").isNull
            && !SupplierBook.contracts(s, companyID: $0.id).isEmpty }
        guard let first = affected.first else { return }
        let names = affected.map(\.name).joined(separator: ", ")
        _ = s.addMessage(kind: "info", from: "Supplies", title: "You now order supplies yourself",
                         body: "Goods come by themselves only when a company has a hired manager. \(names) kept its stock and suppliers. Order on the Supplies page one or two days before goods run out, or hire a manager.",
                         companyID: first.id, tone: "n")
    }
}

extension Delivery {
    init(buyer: OwnerRef, good: GoodID, quantity: Int, from co: Company, unitCost: Double, arrivesOnDay: Int) {
        self.init(buyer: buyer, good: good, quantity: quantity, fromCountryCode: co.countryCode, toCountryCode: co.countryCode, unitCost: unitCost, arrivesOnDay: arrivesOnDay)
        forBusiness = co.id
    }
}

public extension GameEngine {
    func supplyOutlook(companyID: Int) -> SupplyOutlook? {
        state.company(companyID).map { SupplyOrders.outlook(state, $0, data: data) }
    }

    func supplyAlerts() -> [SupplyOutlook] {
        state.companies.filter { $0.status.isLive && SupplyOrders.byHand($0) }
            .map { SupplyOrders.outlook(state, $0, data: data) }
            .filter { !$0.short.isEmpty }
            .sorted { ($0.lastOrderInDays ?? 0, $0.companyID) < ($1.lastOrderInDays ?? 0, $1.companyID) }
    }

    func shortSupplyCost(companyID: Int) -> Double {
        var trial = self
        return trial.orderShortSupplies(companyID: companyID).paid
    }

    func supplyOrderCost(companyID: Int, good: GoodID) -> Double {
        var trial = self
        return trial.orderSupply(companyID: companyID, good: good).paid
    }

    @discardableResult
    mutating func orderShortSupplies(companyID: Int) -> SupplyOrderResult {
        var result = SupplyOrderResult()
        update { s, d, _ in result = SupplyOrders.place(&s, data: d, companyID: companyID, only: nil) }
        return result
    }

    @discardableResult
    mutating func orderSupply(companyID: Int, good: GoodID) -> SupplyOrderResult {
        var result = SupplyOrderResult()
        update { s, d, _ in result = SupplyOrders.place(&s, data: d, companyID: companyID, only: good) }
        return result
    }
}
