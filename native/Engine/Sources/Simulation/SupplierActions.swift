import Foundation
import GameCore
import Businesses
import Finance
import PlayerMarket
import Production

public struct SupplierOffer: Equatable, Sendable, Identifiable {
    public var id: String { sellerID }
    public var sellerID: String
    public var sellerName: String
    public var good: GoodID
    public var listedPrice: Double
    public var referencePrice: Double
    public var available: Int
    public var deliveryDays: Int
    public var packUnits: Int
    public var packName: String
}

public struct SupplierSellPrices: Equatable, Sendable {
    public var reference: Double
    public var low: Double
    public var high: Double
    public var packUnits: Int
    public var packName: String
}

public enum SupplierPack {
    public static func units(_ unit: GoodUnit) -> Int {
        switch unit {
        case .kilogram: return 25
        case .litre: return 20
        case .piece, .metre: return 10
        case .tonne, .cubicMetre, .buildUnit: return 1
        }
    }

    public static func name(_ unit: GoodUnit) -> String {
        let n = units(unit)
        if n == 1 { return unit == .buildUnit ? "1 unit" : "1 \(unit.marketName)" }
        return "\(n) \(unit.marketName)"
    }
}

public struct SupplierContractRow: Equatable, Sendable, Identifiable {
    public var id: Int
    public var good: GoodID
    public var sellerID: String?
    public var sellerName: String
    public var isOwn: Bool
    public var unitPrice: Double
    public var priceAfterGroup: Double
    public var groupRate: Double
    public var leadDays: Int
    public var unitsPerWeek: Int
    public var generosity: SupplyGenerosity
    public var weeksLeft: Int
    public var delivered: Int
    public var saved: Double
    public var cancelFee: Double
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
    public var isCovered: Bool { !contracts.isEmpty }
}

public struct SupplierTalkView: Equatable, Sendable {
    public var sellerID: String
    public var sellerName: String
    public var good: GoodID
    public var listedPrice: Double
    public var asking: Double
    public var askingAfterGroup: Double
    public var groupRate: Double
    public var rounds: Int
    public var lastCounter: Double
    public var isClosed: Bool
}

public enum SupplierReply: Equatable, Sendable {
    case signed(SupplierContractRow)
    case counter(price: Double, isFinal: Bool)
    case refused
    case walkedAway
    case blocked(String)
}

public enum SupplierResult: Equatable, Sendable {
    case done
    case refused(String)
    public var isRefused: Bool { if case .refused = self { return true } else { return false } }
}

public extension GameEngine {
    var suppliersOpen: Bool { SupplierRules.isActive(state) }

    var supplierLeadChoices: [SupplierRules.Lead] { SupplierRules.leads }

    var supplierLengthChoices: [SupplierRules.Length] { SupplierRules.lengths }

    func supplierGoods(companyID: Int) -> [SupplierGoodRow] {
        guard let co = state.company(companyID) else { return [] }
        let catalog = MarketCatalog(state: state, data: data)
        let incoming = state.marketGoodsInTransit(to: state.playerOwner, world: state.marketWorld, forBusiness: companyID)
        return state.supplierNeeds(of: co, data: data).map { need in
            SupplierGoodRow(good: need.good, name: catalog.production.good(need.good)?.name ?? need.good.rawValue,
                            unitName: catalog.production.good(need.good)?.unit.marketName ?? "",
                            packUnits: catalog.production.good(need.good).map { SupplierPack.units($0.unit) } ?? 1,
                            packName: catalog.production.good(need.good).map { SupplierPack.name($0.unit) } ?? "1",
                            weeklyUnits: Int(need.weekly.rounded(.up)),
                            onHand: Int(state.marketStockQuantity(of: state.playerOwner, good: need.good, countryCode: co.countryCode, forBusiness: companyID).rounded(.down)),
                            inTransit: incoming[need.good] ?? 0, ownStock: Int(state.stockHeld(of: need.good).rounded(.down)),
                            contracts: SupplierBook.contracts(state, companyID: companyID, good: need.good).map { contractRow($0) })
        }
    }

    func supplierStepDone(companyID: Int) -> Bool {
        let rows = supplierGoods(companyID: companyID)
        return !rows.isEmpty && rows.allSatisfy(\.isCovered)
    }

    func supplierOffers(companyID: Int, good: GoodID) -> [SupplierOffer] {
        guard let co = state.company(companyID) else { return [] }
        let catalog = MarketCatalog(state: state, data: data)
        return state.supplierOfferListings(good: good, countryCode: co.countryCode, world: state.marketWorld).map {
            SupplierOffer(sellerID: $0.seller.computerID, sellerName: state.supplierSellerName($0.seller, catalog: catalog), good: good, listedPrice: $0.unitPrice,
                          referencePrice: state.marketBasePrice(of: $0, catalog: catalog) ?? 0,
                          available: $0.quantity, deliveryDays: DeliveryPlanner.domesticDays,
                          packUnits: catalog.production.good(good).map { SupplierPack.units($0.unit) } ?? 1,
                          packName: catalog.production.good(good).map { SupplierPack.name($0.unit) } ?? "1")
        }
    }

    func supplierTalkView(companyID: Int, good: GoodID, sellerID: String, choice: SupplierRules.Choice) -> SupplierTalkView? {
        guard let co = state.company(companyID), let listing = state.supplierListing(sellerID: sellerID, good: good, countryCode: co.countryCode, world: state.marketWorld) else { return nil }
        let standing = SupplierTalk.standing(state, companyID: companyID, good: good, seller: sellerID, listed: listing.unitPrice, choice: choice)
        let group = SupplierBook.groupRate(state, companyID: companyID, good: good)
        return SupplierTalkView(sellerID: sellerID, sellerName: state.supplierSellerName(listing.seller, catalog: MarketCatalog(state: state, data: data)), good: good,
                                listedPrice: listing.unitPrice, asking: standing.asking, askingAfterGroup: SupplierRules.cents(standing.asking * (1 - group)), groupRate: group,
                                rounds: standing.rounds, lastCounter: standing.lastCounter, isClosed: standing.isClosed)
    }

    @discardableResult
    mutating func supplierOffer(companyID: Int, good: GoodID, sellerID: String, choice: SupplierRules.Choice, price: Double) -> SupplierReply {
        var reply = SupplierReply.blocked("That supplier is not selling this right now.")
        update { s, d, _ in
            guard SupplierRules.isActive(s) else { reply = .blocked(FeatureUnlocks.lockLine(.suppliers)); return }
            guard let co = s.company(companyID), co.status.isLive, GoodsFlow.plan(co)?.weights.contains(where: { $0.good == good }) == true else { reply = .blocked("This business does not use that good."); return }
            let world = s.marketWorld
            guard let listing = s.supplierListing(sellerID: sellerID, good: good, countryCode: co.countryCode, world: world), price > 0 else { return }
            let sellerName = s.supplierSellerName(listing.seller, catalog: MarketCatalog(state: s, data: d))
            switch SupplierTalk.offer(&s, companyID: companyID, good: good, seller: sellerID, listed: listing.unitPrice, choice: choice, price: price) {
            case .accepted(let agreed):
                if let row = Self.sign(&s, data: d, company: co, good: good, source: .seller(sellerID), sellerName: sellerName, price: agreed, choice: choice) { reply = .signed(row) }
                else { reply = .blocked("Three suppliers is the most for one good. End one first.") }
            case .counter(let p, let final): reply = .counter(price: p, isFinal: final)
            case .refused: reply = .refused
            case .walkedAway: reply = .walkedAway
            }
        }
        return reply
    }

    @discardableResult
    mutating func supplierSetOwn(companyID: Int, good: GoodID, choice: SupplierRules.Choice) -> SupplierResult {
        var result = SupplierResult.refused("This business does not use that good.")
        update { s, d, _ in
            guard SupplierRules.isActive(s) else { result = .refused(FeatureUnlocks.lockLine(.suppliers)); return }
            guard let co = s.company(companyID), co.status.isLive, GoodsFlow.plan(co)?.weights.contains(where: { $0.good == good }) == true else { return }
            guard s.stockHeld(of: good) >= 1 else { result = .refused("Your farms and factories hold none of this good yet."); return }
            result = Self.sign(&s, data: d, company: co, good: good, source: .ownProduction, sellerName: "Your own production", price: 0, choice: choice) == nil
                ? .refused("Three suppliers is the most for one good. End one first.") : .done
        }
        return result
    }

    func supplierEndFee(companyID: Int, good: GoodID, sellerID: String?) -> Double {
        guard let c = SupplierBook.contract(state, companyID: companyID, good: good, key: sellerID ?? "own"), !c.isOwn else { return 0 }
        return SupplierRules.cancelFee(unitPrice: c.unitPrice, unitsPerWeek: c.unitsPerWeek)
    }

    @discardableResult
    mutating func supplierEnd(companyID: Int, good: GoodID, sellerID: String?) -> SupplierResult {
        var result = SupplierResult.refused("There is no supplier to end.")
        update { s, _, _ in
            guard let c = SupplierBook.contract(s, companyID: companyID, good: good, key: sellerID ?? "own"), let co = s.company(companyID) else { return }
            let fee = c.isOwn ? 0 : SupplierRules.cancelFee(unitPrice: c.unitPrice, unitsPerWeek: c.unitsPerWeek)
            if fee > 0 {
                guard s.cash >= fee else { result = .refused("Not enough in the account for the fee to end this supply."); return }
                Ledger.move(&s, -fee, why: "Fee to \(c.sellerName) for ending the supply")
            }
            SupplierBook.remove(&s, companyID: companyID, good: good, key: c.key)
            _ = s.addMessage(kind: "info", from: c.sellerName, title: "Supply ended",
                             body: c.isOwn ? "\(co.name) no longer takes goods from your own production." : "You ended the supply from \(c.sellerName) to \(co.name) and paid the fee of two weeks of the order.",
                             companyID: companyID, tone: "n")
            result = .done
        }
        return result
    }

    @discardableResult
    mutating func supplierOrderOnce(companyID: Int, good: GoodID, sellerID: String, quantity: Int) -> SupplierResult {
        var result = SupplierResult.refused("That supplier is not selling this right now.")
        update { s, d, _ in
            guard let co = s.company(companyID), co.status.isLive, quantity > 0 else { return }
            let catalog = MarketCatalog(state: s, data: d)
            var world = s.marketWorld
            s.ensureComputerPlayers(world: &world, catalog: catalog)
            guard let listing = s.supplierListing(sellerID: sellerID, good: good, countryCode: co.countryCode, world: world) else { return }
            let price = s.supplierPrice(listed: listing.unitPrice, agreed: nil, companyID: companyID, good: good)
            let units = min(quantity, listing.quantity, Int(s.cash / max(0.01, price)))
            guard units > 0 else { result = .refused("Not enough in the account for that order."); s.marketWorld = world; return }
            switch s.supplierBuy(listing: listing, quantity: units, unitPrice: price, leadDays: DeliveryPlanner.domesticDays, companyID: companyID, buyerCountryCode: co.countryCode, world: &world, catalog: catalog) {
            case .success(let got):
                if let i = s.companyIndex(companyID) { s.companies[i].inventory += got.paid }
                result = .done
            case .failure(let why):
                if case .refused(let text) = why { result = .refused(text) }
            }
            s.marketWorld = world
        }
        return result
    }

    @discardableResult
    mutating func supplierPickCheapest(companyID: Int) -> Int {
        var signed = 0
        update { s, d, _ in
            guard SupplierRules.isActive(s), let co = s.company(companyID), co.status.isLive else { return }
            let catalog = MarketCatalog(state: s, data: d)
            var world = s.marketWorld
            s.ensureComputerPlayers(world: &world, catalog: catalog)
            s.marketWorld = world
            for need in s.supplierNeeds(of: co, data: d) {
                let existing = SupplierBook.contracts(s, companyID: companyID, good: need.good)
                let wanted = Int((need.weekly * 2).rounded(.up))
                var covered = existing.reduce(0) { sum, c in
                    sum + (c.isOwn ? wanted : (c.sellerID.flatMap { s.supplierListing(sellerID: $0, good: need.good, countryCode: co.countryCode, world: world)?.quantity } ?? 0))
                }
                let taken = Set(existing.compactMap(\.sellerID))
                let ordered = s.supplierOfferListings(good: need.good, countryCode: co.countryCode, world: world)
                    .sorted(by: { ($0.seller == MarketFiller.owner ? 1 : 0, $0.unitPrice, $0.id) < ($1.seller == MarketFiller.owner ? 1 : 0, $1.unitPrice, $1.id) })
                for listing in ordered where covered < wanted && !taken.contains(listing.seller.computerID) {
                    let choice = SupplierRules.Choice()
                    guard Self.sign(&s, data: d, company: co, good: need.good, source: .seller(listing.seller.computerID), sellerName: s.supplierSellerName(listing.seller, catalog: catalog),
                                    price: SupplierTalk.atAsking(listed: listing.unitPrice, choice: choice), choice: choice) != nil else { break }
                    covered += listing.quantity
                    signed += 1
                }
            }
        }
        return signed
    }

    func supplierSellPrices(good: GoodID, building: AssetRef) -> SupplierSellPrices? {
        let catalog = MarketCatalog(state: state, data: data)
        let code = state.marketCountry(of: building)
        guard let base = catalog.goodBase(good, countryCode: code), let unit = catalog.production.good(good)?.unit else { return nil }
        let band = PriceBand.range(reference: state.marketWorld.market.referencePrice(countryCode: code, subject: .good(good), basePrice: base, ageYears: 0))
        let reference = SupplierRules.cents(state.marketWorld.market.referencePrice(countryCode: code, subject: .good(good), basePrice: base, ageYears: 0))
        return SupplierSellPrices(reference: reference, low: SupplierRules.cents(band.lowerBound), high: SupplierRules.cents(band.upperBound),
                                  packUnits: SupplierPack.units(unit), packName: SupplierPack.name(unit))
    }

    @discardableResult
    mutating func sellGoodsAsSupplier(good: GoodID, quantity: Int, unitPrice: Double, from building: AssetRef) -> MarketActionResult {
        var result = MarketActionResult.refused("You hold none of this good there.")
        let backup = state
        update { s, _, _ in
            guard quantity > 0, s.moveBuildingStockToMarket(good: good, quantity: quantity, building: building) else { return }
            result = .done(listingID: nil)
        }
        guard !result.isRefused else { return result }
        let code = state.marketCountry(of: building)
        let listed = listGoodsForSale(good: good, quantity: quantity, unitPrice: unitPrice, countryCode: code)
        if listed.isRefused { update { s, _, _ in s = backup } }
        return listed
    }

    internal func contractRow(_ c: SupplierContract) -> SupplierContractRow {
        let group = c.isOwn ? 0 : SupplierBook.groupRate(state, companyID: c.companyID, good: c.good)
        return SupplierContractRow(id: c.id, good: c.good, sellerID: c.sellerID, sellerName: c.sellerName, isOwn: c.isOwn, unitPrice: c.unitPrice,
                                   priceAfterGroup: SupplierRules.cents(c.unitPrice * (1 - group)), groupRate: group, leadDays: c.leadDays, unitsPerWeek: c.unitsPerWeek,
                                   generosity: c.generosity, weeksLeft: max(0, c.endWeek - state.week), delivered: c.delivered, saved: c.saved,
                                   cancelFee: c.isOwn ? 0 : SupplierRules.cancelFee(unitPrice: c.unitPrice, unitsPerWeek: c.unitsPerWeek))
    }

    private static func sign(_ s: inout GameState, data: GameData, company co: Company, good: GoodID, source: SupplierContract.Source, sellerName: String,
                             price: Double, choice: SupplierRules.Choice) -> SupplierContractRow? {
        let need = s.supplierNeeds(of: co, data: data).first { $0.good == good }?.weekly ?? 1
        let lead = SupplierRules.lead(choice.leadID)?.days ?? 3
        let contract = SupplierContract(id: s.makeID(), companyID: co.id, good: good, source: source, sellerName: sellerName, unitPrice: price, leadDays: source == .ownProduction ? 0 : lead,
                                        unitsPerWeek: choice.generosity.weeklyCap(need: need), generosity: choice.generosity, startWeek: s.week, endWeek: s.week + choice.lengthWeeks)
        guard SupplierBook.put(&s, contract) else { return nil }
        SupplierBook.clearTalk(&s, companyID: co.id, good: good, seller: contract.key)
        let group = source == .ownProduction ? 0 : SupplierBook.groupRate(s, companyID: co.id, good: good)
        return SupplierContractRow(id: contract.id, good: good, sellerID: contract.sellerID, sellerName: sellerName, isOwn: contract.isOwn, unitPrice: price,
                                   priceAfterGroup: SupplierRules.cents(price * (1 - group)), groupRate: group, leadDays: contract.leadDays, unitsPerWeek: contract.unitsPerWeek,
                                   generosity: contract.generosity, weeksLeft: choice.lengthWeeks, delivered: 0, saved: 0,
                                   cancelFee: contract.isOwn ? 0 : SupplierRules.cancelFee(unitPrice: price, unitsPerWeek: contract.unitsPerWeek))
    }
}

extension GameState {
    mutating func moveBuildingStockToMarket(good: GoodID, quantity: Int, building: AssetRef) -> Bool {
        let lots = holdings.held(by: playerOwner, kind: .stockLot).compactMap { stockLot($0) }
            .filter { $0.warehouse == building.id && $0.lot.good == good }
            .sorted { ($0.lot.receivedWeek, $0.lot.id) < ($1.lot.receivedWeek, $1.lot.id) }
        guard lots.reduce(0, { $0 + $1.lot.quantity }) >= Double(quantity) else { return false }
        var remaining = Double(quantity)
        var cost = 0.0
        for entry in lots where remaining > 0.000001 {
            let amount = min(entry.lot.quantity, remaining)
            remaining -= amount
            cost += amount * entry.lot.unitCost
            if entry.lot.quantity - amount > 0.000001 {
                setBuildingDetail(entry.lot.assetRef, StockDetail.quantity, .number(entry.lot.quantity - amount))
                setBuildingDetail(entry.lot.assetRef, StockDetail.value, .number((entry.lot.quantity - amount) * entry.lot.unitCost))
            } else {
                _ = try? holdings.remove(entry.lot.assetRef)
            }
        }
        addMarketStock(owner: playerOwner, good: good, quantity: quantity, unitCost: cost / Double(quantity), countryCode: marketCountry(of: building))
        return true
    }
}
