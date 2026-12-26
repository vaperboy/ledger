import Foundation
import GameCore
import Countries
import Businesses
import PlayerMarket

public struct SupplyDealTerm: Equatable, Sendable {
    public var dealID: String
    public var companyID: Int
    public var good: GoodID
    public var quantity: Int
    public var unitPrice: Double
    public var currency: String
    public var sellerName: String
    public var missed: Int

    public init(dealID: String, companyID: Int, good: GoodID, quantity: Int, unitPrice: Double, currency: String, sellerName: String, missed: Int = 0) {
        self.dealID = dealID
        self.companyID = companyID
        self.good = good
        self.quantity = quantity
        self.unitPrice = unitPrice
        self.currency = currency
        self.sellerName = sellerName
        self.missed = missed
    }
}

extension GameState {
    static let playerSellerPrefix = "pl-"
    static let dealsOpenKey = "pdo"

    var playerDealsOpen: Bool { rest[Self.dealsOpenKey]?.bool == true }
    static let toldMissKey = "sdm"

    func playerSellerListing(sellerID: String) -> Listing? {
        guard sellerID.hasPrefix(Self.playerSellerPrefix) else { return nil }
        let serverID = String(sellerID.dropFirst(Self.playerSellerPrefix.count))
        return serverGoodsMirror.localIDs[serverID].flatMap { marketWorld.market.listing($0) }
    }

    func playerSupplierName(sellerID: String) -> String? {
        if let contract = SupplierBook.contracts(self).first(where: { $0.sellerID == sellerID && $0.isPlayerDeal }) { return contract.sellerName }
        if case .player(let name)? = playerSellerListing(sellerID: sellerID)?.seller { return name }
        return nil
    }

    func playerSupplierOffers(good: GoodID, buyer co: Company, need: Double, data: GameData, catalog: MarketCatalog) -> [SupplierOffer] {
        guard !ServiceHelp.isService(good) else { return [] }
        let order = SupplierRules.weeklyOrder(need: need)
        let currency = data.countries[co.countryCode]?.currencyCode ?? ""
        let world = marketWorld
        let unit = catalog.production.good(good)?.unit
        let deals = SupplierBook.contracts(self, companyID: co.id, good: good).filter(\.isPlayerDeal)
        let held = deals.map { deal -> SupplierOffer in
            SupplierOffer(sellerID: deal.key, sellerName: deal.sellerName, sellerKind: .player, good: good, listedPrice: deal.unitPrice, referencePrice: deal.unitPrice,
                          capacity: deal.unitsPerWeek, promised: 0, freeCapacity: deal.unitsPerWeek, weeklyOrder: deal.unitsPerWeek,
                          coverage: min(1, Double(deal.unitsPerWeek) / Double(order)), isFull: false, deliveryDays: SupplyOrders.leadDays(speed: .normal, imported: false),
                          packUnits: unit.map { SupplierPack.units($0, weekly: order) } ?? 1, packName: unit.map { SupplierPack.name($0, weekly: order) } ?? "1",
                          source: .otherPlayer, orderText: unit.map { SupplierPack.amount($0, deal.unitsPerWeek) } ?? "\(deal.unitsPerWeek)")
        }
        guard playerDealsOpen else { return held }
        return held + serverGoodsMirror.localIDs.sorted { $0.key < $1.key }.compactMap { serverID, local -> SupplierOffer? in
            guard let listing = world.market.listing(local), listing.kind == .goods, listing.good == good, listing.countryCode == co.countryCode,
                  listing.seller != playerOwner, listing.quantity > 0, listing.unitPrice > 0, case .player(let name) = listing.seller,
                  !deals.contains(where: { $0.sellerName == name }) else { return nil }
            let price = SupplierRules.cents(listing.unitPrice * OnlineSettlements.gameRate(currency, self, data))
            return SupplierOffer(sellerID: Self.playerSellerPrefix + serverID, sellerName: name, sellerKind: .player, good: good, listedPrice: price,
                                 referencePrice: marketBasePrice(of: listing, catalog: catalog) ?? 0, capacity: listing.quantity, promised: 0, freeCapacity: listing.quantity,
                                 weeklyOrder: order, coverage: min(1, Double(listing.quantity) / Double(order)), isFull: false, deliveryDays: SupplyOrders.leadDays(speed: .normal, imported: false),
                                 packUnits: unit.map { SupplierPack.units($0, weekly: order) } ?? 1, packName: unit.map { SupplierPack.name($0, weekly: order) } ?? "1",
                                 source: .otherPlayer, orderText: unit.map { SupplierPack.amount($0, order) } ?? "\(order)")
        }
    }
}

public extension GameEngine {
    mutating func setPlayerDealsOpen(_ open: Bool) {
        guard state.playerDealsOpen != open else { return }
        update { s, _, _ in s.rest[GameState.dealsOpenKey] = open ? .bool(true) : nil }
    }

    func supplierServerListing(sellerID: String) -> String? {
        state.playerSellerListing(sellerID: sellerID) == nil ? nil : String(sellerID.dropFirst(GameState.playerSellerPrefix.count))
    }

    func supplyDealID(sellerID: String) -> String? {
        sellerID.hasPrefix(SupplierContract.dealPrefix) ? String(sellerID.dropFirst(SupplierContract.dealPrefix.count)) : nil
    }

    mutating func mirrorSupplyDeals(_ terms: [SupplyDealTerm]) {
        update { s, data, _ in
            var told = s.rest[GameState.toldMissKey]?.object ?? [:]
            var held: Set<String> = []
            for term in terms.sorted(by: { $0.dealID < $1.dealID }) {
                guard let co = s.company(term.companyID), co.status.isLive, GoodsFlow.uses(co, good: term.good), term.quantity > 0 else { continue }
                let key = SupplierContract.dealPrefix + term.dealID
                held.insert(key)
                let price = SupplierRules.cents(term.unitPrice * OnlineSettlements.gameRate(term.currency, s, data))
                if SupplierBook.contract(s, companyID: co.id, good: term.good, key: key) != nil {
                    SupplierBook.update(&s, companyID: co.id, good: term.good, key: key) {
                        $0.unitPrice = price
                        $0.unitsPerWeek = term.quantity
                        $0.sellerName = term.sellerName
                    }
                } else {
                    SupplierBook.put(&s, SupplierContract(id: s.makeID(), companyID: co.id, good: term.good, source: .seller(key), sellerName: term.sellerName,
                                                          unitPrice: price, unitsPerWeek: term.quantity, startWeek: s.week, endWeek: s.week + SupplierRules.termWeeks))
                }
                if term.missed > 0, told[key] == nil {
                    told[key] = .bool(true)
                    s.noteDealFallback(company: co, good: term.good, seller: term.sellerName, data: data, ended: false)
                } else if term.missed == 0 {
                    told[key] = nil
                }
            }
            for contract in SupplierBook.contracts(s) where contract.isPlayerDeal && !held.contains(contract.key) {
                guard let co = s.company(contract.companyID) else { continue }
                s.replaceWithImport(contract, company: co, data: data)
                if told[contract.key] == nil { s.noteDealFallback(company: co, good: contract.good, seller: contract.sellerName, data: data, ended: true) }
                told[contract.key] = nil
            }
            s.rest[GameState.toldMissKey] = told.isEmpty ? nil : .object(told)
        }
    }
}

extension GameState {
    mutating func replaceWithImport(_ contract: SupplierContract, company co: Company, data: GameData) {
        let catalog = MarketCatalog(state: self, data: data)
        var world = marketWorld
        refreshImportOffers(world: &world, catalog: catalog, onlyCountry: co.countryCode)
        marketWorld = world
        let price = supplierOfferListings(good: contract.good, countryCode: co.countryCode, world: world).first?.unitPrice ?? contract.unitPrice
        SupplierBook.put(&self, SupplierContract(id: makeID(), companyID: co.id, good: contract.good, source: .seller(DeliveryRules.importSeller),
                                                 sellerName: ComputerLandlords.governmentImportsName, unitPrice: price, unitsPerWeek: contract.unitsPerWeek,
                                                 startWeek: week, endWeek: week + SupplierRules.termWeeks))
    }

    mutating func noteDealFallback(company co: Company, good: GoodID, seller: String, data: GameData, ended: Bool) {
        let name = MarketCatalog(state: self, data: data).production.good(good)?.name.lowercased() ?? good.rawValue
        let cover = "The Government import covers what \(co.name) needs" + (SupplyOrders.byHand(co) ? " when you order it." : ".")
        _ = addMessage(kind: "info", from: seller, title: ended ? "Your supply deal ended" : "\(seller) did not deliver",
                       body: ended ? "The deal with \(seller) for \(name) has ended. \(cover)" : "No \(name) came from \(seller) this time. \(cover)",
                       companyID: co.id, tone: "bad")
    }
}
