import Countries
import Foundation
import GameCore
import Businesses
import Finance
import PlayerMarket
import Production

public enum SupplierSourceKind: Equatable, Sendable {
    case ownCompany
    case otherPlayer
    case government
}

public struct SupplierOffer: Equatable, Sendable, Identifiable {
    public var id: String { sellerID }
    public var sellerID: String
    public var sellerName: String
    public var sellerKind: SellerKind
    public var good: GoodID
    public var listedPrice: Double
    public var referencePrice: Double
    public var capacity: Int
    public var promised: Int
    public var freeCapacity: Int
    public var weeklyOrder: Int
    public var coverage: Double
    public var isFull: Bool
    public var deliveryDays: Int
    public var packUnits: Int
    public var packName: String
    public var source: SupplierSourceKind = .government
    public var companyID: Int? = nil
    public var isService: Bool = false
    public var quality: Double = 1
    public var clients: Int = 0
    public var clientLimit: Int? = nil
    public var reliability: Double? = nil
    public var history: [SupplierWeekRecord] = []
    public var character: String = ""
    public var orderText: String = ""
}

public enum SupplierPack {
    public static func units(_ unit: GoodUnit, weekly: Int) -> Int {
        let pack = units(unit)
        return weekly < pack ? 1 : pack
    }

    public static func word(_ unit: GoodUnit, count: Int) -> String {
        let one = count == 1
        switch unit {
        case .kilogram: return "kg"
        case .tonne: return one ? "tonne" : "tonnes"
        case .litre: return one ? "litre" : "litres"
        case .cubicMetre: return one ? "cubic metre" : "cubic metres"
        case .metre: return one ? "metre" : "metres"
        case .piece: return one ? "piece" : "pieces"
        case .buildUnit: return one ? "unit" : "units"
        case .hour: return one ? "hour" : "hours"
        case .megawattHour: return "MWh"
        }
    }

    public static func amount(_ unit: GoodUnit, _ count: Int) -> String { "\(count) \(word(unit, count: count))" }

    public static func name(_ unit: GoodUnit, weekly: Int) -> String {
        let n = units(unit, weekly: weekly)
        return n == 1 ? word(unit, count: 1) : amount(unit, n)
    }

    public static func units(_ unit: GoodUnit) -> Int {
        switch unit {
        case .kilogram: return 25
        case .litre: return 20
        case .piece, .metre, .hour, .megawattHour: return 10
        case .tonne, .cubicMetre, .buildUnit: return 1
        }
    }

    public static func name(_ unit: GoodUnit) -> String { name(unit, weekly: units(unit)) }
}

public struct SupplierContractRow: Equatable, Sendable, Identifiable {
    public var id: Int
    public var good: GoodID
    public var sellerID: String?
    public var sellerName: String
    public var isOwn: Bool
    public var unitPrice: Double
    public var unitsPerWeek: Int
    public var weeksLeft: Int
    public var delivered: Int
    public var saved: Double
    public var coverage: Double
    public var noticeWeeksLeft: Int? = nil
    public var isService: Bool = false
    public var amountText: String = ""
    public var weeklyCost: Double = 0
}

public struct SupplierGoodRow: Equatable, Sendable, Identifiable {
    public var id: String { good.rawValue }
    public var good: GoodID
    public var name: String
    public var unitName: String
    public var packUnits: Int
    public var packName: String
    public var weeklyUnits: Int
    public var onHand: Int
    public var inTransit: Int
    public var ownStock: Int
    public var contracts: [SupplierContractRow]
    public var isService: Bool = false
    public var daysOfStock: Int { weeklyUnits > 0 ? Int(saturating: (Double(onHand + inTransit) * 7 / Double(weeklyUnits)).rounded(.down)) : 0 }
    public var isCovered: Bool { !contracts.isEmpty }
}

public enum SupplierChoice: Equatable, Sendable {
    case signed(SupplierContractRow)
    case refused(String)
}

public enum SupplierResult: Equatable, Sendable {
    case done
    case refused(String)
    public var isRefused: Bool { if case .refused = self { return true } else { return false } }
}

public extension GameEngine {
    func supplierGoods(companyID: Int) -> [SupplierGoodRow] {
        guard let co = state.company(companyID) else { return [] }
        let catalog = MarketCatalog(state: state, data: data)
        let incoming = state.marketGoodsInTransit(to: state.playerOwner, world: state.marketWorld, forBusiness: companyID)
        return state.supplierNeeds(of: co, data: data).map { need in
            SupplierGoodRow(good: need.good, name: catalog.production.good(need.good)?.name ?? need.good.rawValue,
                            unitName: catalog.production.good(need.good)?.unit.marketName ?? "",
                            packUnits: catalog.production.good(need.good).map { SupplierPack.units($0.unit, weekly: SupplierRules.weeklyOrder(need: need.weekly)) } ?? 1,
                            packName: catalog.production.good(need.good).map { SupplierPack.name($0.unit, weekly: SupplierRules.weeklyOrder(need: need.weekly)) } ?? "1",
                            weeklyUnits: Int(saturating: need.weekly.rounded(.up)),
                            onHand: Int(saturating: state.marketStockQuantity(of: state.playerOwner, good: need.good, countryCode: co.countryCode, forBusiness: companyID).rounded(.down)),
                            inTransit: incoming[need.good] ?? 0, ownStock: Int(saturating: state.stockHeld(of: need.good).rounded(.down)),
                            contracts: SupplierBook.contracts(state, companyID: companyID, good: need.good).map { contractRow($0) },
                            isService: catalog.production.good(need.good)?.kind == .service)
        }
    }

    func supplierOffers(companyID: Int, good: GoodID) -> [SupplierOffer] {
        guard let co = state.company(companyID) else { return [] }
        let catalog = MarketCatalog(state: state, data: data)
        let need = state.supplierNeeds(of: co, data: data).first { $0.good == good }?.weekly ?? 1
        let market = state.supplierOfferListings(good: good, countryCode: co.countryCode, world: state.marketWorld).map {
            state.supplierOffer(listing: $0, company: co, need: need, catalog: catalog)
        }
        let external = state.supplierExternalOffers(good: good, buyer: co, data: data).map {
            state.supplierExternalOffer($0.seller, $0.offer, company: co, need: need, catalog: catalog)
        }
        let players = state.playerSupplierOffers(good: good, buyer: co, need: need, data: data, catalog: catalog)
        return (market + players + external).sorted { Self.listRank($0) < Self.listRank($1) }
    }

    static func averageSupplierPrice(_ offers: [SupplierOffer]) -> Double? {
        let prices = offers.filter { $0.listedPrice > 0 }.map(\.listedPrice)
        return prices.isEmpty ? nil : SupplierRules.cents(prices.reduce(0, +) / Double(prices.count))
    }

    internal static func listRank(_ o: SupplierOffer) -> (Int, Int, Double, String) {
        let group: Int
        switch o.source {
        case .ownCompany: group = 0
        case .otherPlayer: group = 1
        case .government: group = 2
        }
        return (group, o.sellerID == MarketFiller.owner.computerID ? 1 : 0, o.listedPrice, o.sellerID)
    }

    @discardableResult
    mutating func supplierChoose(companyID: Int, good: GoodID, sellerID: String) -> SupplierChoice {
        var result = SupplierChoice.refused("That supplier is not selling this right now.")
        update { s, d, _ in result = Self.choose(&s, data: d, companyID: companyID, good: good, sellerID: sellerID) }
        if case .signed = result { notePayoff(.supplier, companyID: companyID) }
        return result
    }

    internal static func choose(_ s: inout GameState, data d: GameData, companyID: Int, good: GoodID, sellerID: String) -> SupplierChoice {
        let gone = SupplierChoice.refused("That supplier is not selling this right now.")
        guard let co = s.company(companyID), co.status.isLive, GoodsFlow.uses(co, good: good) else { return .refused("This business does not use that good.") }
        if SupplierBook.contracts(s, companyID: companyID, good: good).contains(where: \.isPlayerDeal) { return .refused("End your supply deal for this good first.") }
        if sellerID.hasPrefix(GameState.playerSellerPrefix) { return .refused("A deal with another player is made online.") }
        let catalog = MarketCatalog(state: s, data: d)
        var world = s.marketWorld
        s.ensureComputerPlayers(world: &world, catalog: catalog)
        s.refreshImportOffers(world: &world, catalog: catalog, onlyCountry: co.countryCode)
        s.marketWorld = world
        let need = s.supplierNeeds(of: co, data: d).first { $0.good == good }?.weekly ?? 1
        let offer: SupplierOffer
        var price = 0.0
        if s.supplierIsExternal(sellerID) {
            guard let ext = s.supplierExternalOffer(sellerID: sellerID, good: good, buyer: co, data: d) else { return gone }
            offer = s.supplierExternalOffer(ext.seller, ext.offer, company: co, need: need, catalog: catalog)
            price = ext.offer.unitPrice
        } else {
            guard let listing = s.supplierListing(sellerID: sellerID, good: good, countryCode: co.countryCode, world: world) else { return gone }
            offer = s.supplierOffer(listing: listing, company: co, need: need, catalog: catalog)
            price = listing.unitPrice
        }
        guard !offer.isFull else { return .refused("\(offer.sellerName) is full and takes no more orders for this good.") }
        let order = offer.source == .ownCompany ? offer.weeklyOrder : min(offer.weeklyOrder, offer.freeCapacity)
        guard let row = sign(&s, company: co, good: good, source: .seller(sellerID), sellerName: offer.sellerName, price: price, order: order, coverage: offer.coverage) else { return gone }
        return .signed(row)
    }

    @discardableResult
    mutating func supplierCancel(companyID: Int, good: GoodID) -> SupplierResult {
        var result = SupplierResult.refused("There is no supplier to cancel.")
        update { s, _, _ in
            guard let c = SupplierBook.contracts(s, companyID: companyID, good: good).first, let co = s.company(companyID) else { return }
            guard !c.isPlayerDeal else { result = .refused("This is a deal with another player. Stop it on the deal itself."); return }
            guard !c.isOnNotice else { result = .refused("Notice has already been given."); return }
            let end = s.week + SupplierRules.noticeWeeks
            SupplierBook.update(&s, companyID: companyID, good: good, key: c.key) { $0.noticeEndWeek = end }
            _ = s.addMessage(kind: "info", from: c.sellerName, title: "Notice given",
                             body: "The supply from \(c.sellerName) to \(co.name) ends in \(SupplierRules.noticeWeeks) week\(SupplierRules.noticeWeeks == 1 ? "" : "s").",
                             companyID: companyID, tone: "n")
            result = .done
        }
        return result
    }

    @discardableResult
    mutating func supplierSetOwn(companyID: Int, good: GoodID) -> SupplierResult {
        var result = SupplierResult.refused("This business does not use that good.")
        update { s, d, _ in
            guard let co = s.company(companyID), co.status.isLive, GoodsFlow.uses(co, good: good) else { return }
            if SupplierBook.contracts(s, companyID: companyID, good: good).contains(where: \.isPlayerDeal) { result = .refused("End your supply deal for this good first."); return }
            let held = Int(saturating: s.stockHeld(of: good).rounded(.down))
            guard held >= 1 else { result = .refused("Your farms and factories hold none of this good yet."); return }
            let need = s.supplierNeeds(of: co, data: d).first { $0.good == good }?.weekly ?? 1
            let wanted = SupplierRules.weeklyOrder(need: need)
            let free = max(0, held - SupplierBook.promisedOwn(s, good: good, excluding: companyID))
            let order = min(wanted, max(1, free))
            guard Self.sign(&s, company: co, good: good, source: .ownProduction, sellerName: "Your own production", price: 0, order: order, coverage: min(1, Double(order) / Double(wanted))) != nil else { return }
            s.notifyOwnProduction(good: good, buyer: co, order: order, capacity: held, catalog: MarketCatalog(state: s, data: d))
            result = .done
        }
        return result
    }

    @discardableResult
    mutating func supplierEnd(companyID: Int, good: GoodID, sellerID: String?) -> SupplierResult {
        var result = SupplierResult.refused("There is no supplier to end.")
        update { s, _, _ in
            guard let c = SupplierBook.contract(s, companyID: companyID, good: good, key: sellerID ?? "own"), let co = s.company(companyID) else { return }
            guard !c.isPlayerDeal else { result = .refused("This is a deal with another player. Stop it on the deal itself."); return }
            SupplierBook.remove(&s, companyID: companyID, good: good, key: c.key)
            _ = s.addMessage(kind: "info", from: c.sellerName, title: "Supply ended",
                             body: c.isOwn ? "\(co.name) no longer takes goods from your own production." : "You ended the supply from \(c.sellerName) to \(co.name).",
                             companyID: companyID, tone: "n")
            result = .done
        }
        return result
    }

    @discardableResult
    mutating func supplierOrderOnce(companyID: Int, good: GoodID, sellerID: String, quantity: Int) -> SupplierResult {
        var result = SupplierResult.refused("That supplier is not selling this right now.")
        update { s, d, _ in result = Self.orderOnce(&s, data: d, companyID: companyID, good: good, sellerID: sellerID, quantity: quantity) }
        return result
    }

    internal static func orderOnce(_ s: inout GameState, data d: GameData, companyID: Int, good: GoodID, sellerID: String, quantity: Int) -> SupplierResult {
        let gone = SupplierResult.refused("That supplier is not selling this right now.")
        if ServiceHelp.isService(good) { return .refused("Bought hours are paid for as they are used, so there is nothing to order.") }
        guard let co = s.company(companyID), co.status.isLive, quantity > 0 else { return gone }
        let catalog = MarketCatalog(state: s, data: d)
        var world = s.marketWorld
        s.ensureComputerPlayers(world: &world, catalog: catalog)
        guard let listing = s.supplierListing(sellerID: sellerID, good: good, countryCode: co.countryCode, world: world) else { return gone }
        let price = listing.unitPrice
        let units = min(quantity, listing.quantity, Int(s.cash / max(0.01, price)))
        guard units > 0 else {
            s.marketWorld = world
            return .refused("Not enough in the account for that order.")
        }
        var result = gone
        switch s.supplierBuy(listing: listing, quantity: units, unitPrice: price, companyID: companyID, buyerCountryCode: co.countryCode, world: &world, catalog: catalog, weather: d.balance.weather,
                             arrivalDays: SupplyOrders.byHand(co) ? SupplyOrders.leadDays(s, sellerID: sellerID, good: good) : nil) {
        case .success(let got):
            if let i = s.companyIndex(companyID) { s.companies[i].inventory += got.paid }
            result = .done
        case .failure(let why):
            if case .refused(let text) = why { result = .refused(text) }
        }
        s.marketWorld = world
        return result
    }

    @discardableResult
    mutating func supplierPickCheapest(companyID: Int) -> Int {
        var signed = 0
        update { s, d, _ in signed = Self.pickCheapest(&s, data: d, companyID: companyID) }
        if signed > 0 { notePayoff(.supplier, companyID: companyID) }
        return signed
    }

    @discardableResult
    internal static func pickCheapest(_ s: inout GameState, data d: GameData, companyID: Int) -> Int {
        guard let co = s.company(companyID), co.status.isLive, GoodsFlow.plan(co) != nil else { return 0 }
        let unsupplied = s.supplierNeeds(of: co, data: d).filter { !SupplierBook.hasSupplier(s, companyID: companyID, good: $0.good) }
        guard !unsupplied.isEmpty else { return 0 }
        let catalog = MarketCatalog(state: s, data: d)
        var world = s.marketWorld
        s.ensureComputerPlayers(world: &world, catalog: catalog)
        s.refreshImportOffers(world: &world, catalog: catalog, onlyCountry: co.countryCode)
        s.marketWorld = world
        var signed = 0
        for need in unsupplied {
            let offers = offersFor(s, data: d, company: co, good: need.good, need: need.weekly, catalog: catalog).filter { !$0.isFull }
            let rank: (SupplierOffer) -> (Int, Int, Double, String) = {
                ($0.sellerID == MarketFiller.owner.computerID ? 1 : 0, $0.coverage >= 0.999 ? 0 : 1, $0.listedPrice, $0.sellerID)
            }
            guard let best = offers.min(by: { rank($0) < rank($1) }) else { continue }
            let order = min(best.weeklyOrder, best.freeCapacity)
            if sign(&s, company: co, good: need.good, source: .seller(best.sellerID), sellerName: best.sellerName, price: best.listedPrice, order: order, coverage: best.coverage) != nil { signed += 1 }
        }
        return signed
    }

    @discardableResult
    internal static func pickOwn(_ s: inout GameState, data d: GameData, companyID: Int, replacing: Bool = false) -> Int {
        guard let co = s.company(companyID), co.status.isLive, SupplyOrders.byHand(co), !FarmFactory.handles(co.type), GoodsFlow.plan(co) != nil else { return 0 }
        let code = GroupChain.country(s, co)
        var signed = 0
        for need in s.supplierNeeds(of: co, data: d) where !ServiceHelp.isService(need.good) && GroupChain.isOn(s, companyID: co.id, good: need.good)
            && !GroupChain.makers(s, good: need.good, countryCode: code, excluding: co.id).isEmpty {
            let held = SupplierBook.contracts(s, companyID: co.id, good: need.good)
            let keeps = held.contains { $0.isOwn || $0.isPlayerDeal || $0.sellerID.map(s.supplierIsExternal) == true }
            if !held.isEmpty && (!replacing || keeps) { continue }
            for contract in held { SupplierBook.remove(&s, companyID: co.id, good: need.good, key: contract.key) }
            if sign(&s, company: co, good: need.good, source: .ownProduction, sellerName: "Your own production", price: 0,
                    order: SupplierRules.weeklyOrder(need: need.weekly), coverage: 1) != nil { signed += 1 }
        }
        return signed
    }

    internal static func offersFor(_ s: GameState, data: GameData, company co: Company, good: GoodID, need: Double, catalog: MarketCatalog) -> [SupplierOffer] {
        let market = s.supplierOfferListings(good: good, countryCode: co.countryCode, world: s.marketWorld).map { s.supplierOffer(listing: $0, company: co, need: need, catalog: catalog) }
        let external = s.supplierExternalOffers(good: good, buyer: co, data: data).map { s.supplierExternalOffer($0.seller, $0.offer, company: co, need: need, catalog: catalog) }
        return market + external
    }

    internal func contractRow(_ c: SupplierContract) -> SupplierContractRow {
        let wanted = state.company(c.companyID).flatMap { co in state.supplierNeeds(of: co, data: data).first { $0.good == c.good }?.weekly }.map { SupplierRules.weeklyOrder(need: $0) } ?? c.unitsPerWeek
        let live = c.sellerID.flatMap { id in state.company(c.companyID).flatMap { co in
            state.supplierIsExternal(id) ? state.supplierExternalOffer(sellerID: id, good: c.good, buyer: co, data: data)?.offer.unitPrice
                : state.supplierListing(sellerID: id, good: c.good, countryCode: co.countryCode, world: state.marketWorld)?.unitPrice } } ?? c.unitPrice
        var row = SupplierContractRow(id: c.id, good: c.good, sellerID: c.sellerID, sellerName: c.sellerName, isOwn: c.isOwn, unitPrice: live,
                                   unitsPerWeek: c.unitsPerWeek,
                                   weeksLeft: max(0, c.endWeek - state.week), delivered: c.delivered, saved: c.saved, coverage: min(1, Double(c.unitsPerWeek) / Double(max(1, wanted))),
                                   noticeWeeksLeft: c.isOnNotice ? max(0, c.noticeEndWeek - state.week) : nil)
        fillAmounts(&row, companyID: c.companyID)
        return row
    }

    internal func fillAmounts(_ row: inout SupplierContractRow, companyID: Int) {
        row.isService = ServiceHelp.isService(row.good)
        let need = state.company(companyID).flatMap { co in state.supplierNeeds(of: co, data: data).first { $0.good == row.good }?.weekly } ?? Double(row.unitsPerWeek)
        let used = row.isService ? min(need, Double(row.unitsPerWeek)) : Double(row.unitsPerWeek)
        let unit = MarketCatalog(state: state, data: data).production.good(row.good)?.unit
        row.amountText = unit.map { SupplierPack.amount($0, row.isService ? max(1, Int(saturating: used.rounded())) : row.unitsPerWeek) } ?? "\(row.unitsPerWeek)"
        row.weeklyCost = SupplierRules.cents(row.unitPrice * used)
    }

    private static func sign(_ s: inout GameState, company co: Company, good: GoodID, source: SupplierContract.Source, sellerName: String,
                             price: Double, order: Int, coverage: Double) -> SupplierContractRow? {
        guard order > 0 else { return nil }
        let contract = SupplierContract(id: s.makeID(), companyID: co.id, good: good, source: source, sellerName: sellerName, unitPrice: price,
                                        unitsPerWeek: order, startWeek: s.week, endWeek: s.week + SupplierRules.termWeeks)
        guard SupplierBook.put(&s, contract) else { return nil }
        return SupplierContractRow(id: contract.id, good: good, sellerID: contract.sellerID, sellerName: sellerName, isOwn: contract.isOwn, unitPrice: price,
                                   unitsPerWeek: order,
                                   weeksLeft: SupplierRules.termWeeks, delivered: 0, saved: 0, coverage: coverage)
    }
}

extension GameState {
    func supplierOffer(listing: Listing, company co: Company, need: Double, catalog: MarketCatalog) -> SupplierOffer {
        let id = listing.seller.computerID
        let good = listing.good ?? GoodID(rawValue: "")
        let capacity = supplierCapacity(sellerID: id, good: good, countryCode: co.countryCode)
        let promised = SupplierBook.promised(self, sellerID: id, good: good, excluding: co.id)
        let free = max(0, capacity - promised)
        let order = SupplierRules.weeklyOrder(need: need)
        let governs = listing.seller == MarketFiller.owner
        let service = ServiceHelp.isService(good)
        return SupplierOffer(sellerID: id, sellerName: supplierSellerName(listing.seller, good: good, catalog: catalog), sellerKind: governs ? .government : .player, good: good, listedPrice: listing.unitPrice,
                              referencePrice: marketBasePrice(of: listing, catalog: catalog) ?? 0,
                             capacity: min(capacity, 1_000_000), promised: promised, freeCapacity: min(free, 1_000_000), weeklyOrder: order,
                             coverage: min(1, Double(free) / Double(order)), isFull: free < 1, deliveryDays: service ? 0 : supplierDays(co, sellerID: id, good: good),
                             packUnits: catalog.production.good(good).map { SupplierPack.units($0.unit, weekly: order) } ?? 1,
                             packName: catalog.production.good(good).map { SupplierPack.name($0.unit, weekly: order) } ?? "1",
                             source: governs ? .government : .otherPlayer, isService: service,
                             clients: SupplierBook.customers(self, sellerID: id, good: good),
                             reliability: SupplierBook.standing(self, sellerID: id).reliability, history: SupplierBook.standing(self, sellerID: id).history,
                             orderText: catalog.production.good(good).map { SupplierPack.amount($0.unit, order) } ?? "\(order)")
    }

    func supplierExternalOffer(_ seller: Company, _ offer: ExternalSupply.Offer, company co: Company, need: Double, catalog: MarketCatalog) -> SupplierOffer {
        let id = Self.externalPrefix + String(seller.id)
        let capacity = Int(offer.unitsPerWeek)
        let promised = SupplierBook.promised(self, sellerID: id, good: offer.good, excluding: co.id)
        let free = max(0, capacity - promised)
        let order = SupplierRules.weeklyOrder(need: need)
        let others = Set(SupplierBook.contracts(self).filter { $0.sellerID == id && $0.companyID != co.id }.map(\.companyID)).count
        let limit = SupplierRules.clientLimit(capacity: capacity, order: order)
        let share = SupplierRules.overbookedShare(limit: limit, clients: others + 1)
        return SupplierOffer(sellerID: id, sellerName: seller.name, sellerKind: .player, good: offer.good, listedPrice: offer.unitPrice,
                              referencePrice: offer.unitPrice, capacity: capacity, promised: promised,
                             freeCapacity: free, weeklyOrder: order, coverage: min(1, Double(free) / Double(order)), isFull: false, deliveryDays: ServiceHelp.isService(offer.good) ? 0 : SupplyOrders.byHand(co) ? SupplyOrders.leadDays(self, sellerID: id, good: offer.good) : 1,
                             packUnits: catalog.production.good(offer.good).map { SupplierPack.units($0.unit, weekly: order) } ?? 1,
                             packName: catalog.production.good(offer.good).map { SupplierPack.name($0.unit, weekly: order) } ?? "1",
                             source: .ownCompany, companyID: seller.id, isService: catalog.production.good(offer.good)?.kind == .service,
                             quality: supplierBaseQuality(seller) * share, clients: others, clientLimit: limit,
                             reliability: SupplierBook.standing(self, sellerID: id).reliability, history: SupplierBook.standing(self, sellerID: id).history,
                             orderText: catalog.production.good(offer.good).map { SupplierPack.amount($0.unit, order) } ?? "\(order)")
    }

    func supplierBaseQuality(_ seller: Company) -> Double { min(1, max(0, Reviews.rating(seller) / 5)) }

    mutating func notifyOwnProduction(good: GoodID, buyer: Company, order: Int, capacity: Int, catalog: MarketCatalog) {
        let name = catalog.production.good(good)?.name.lowercased() ?? good.rawValue
        let used = min(100, Int((Double(SupplierBook.promisedOwn(self, good: good)) / Double(max(1, capacity)) * 100).rounded()))
        let nearlyFull = Double(used) >= SupplierRules.nearlyFullShare * 100
        _ = addMessage(kind: "info", from: buyer.name, title: "\(buyer.name) is a new business customer for \(name)",
                       body: "It orders \(order) a week. Your production holds \(capacity) and about \(Figures.percentPoints(Double(used), decimals: 0)) is promised." + (nearlyFull ? " It is nearly full. Expand, or open another location in the same chain, to take more customers." : ""),
                       companyID: buyer.id, tone: "n")
    }
}
