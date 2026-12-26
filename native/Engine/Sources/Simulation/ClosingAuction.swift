import Foundation
import GameCore
import Finance
import Businesses
import Events
import Countries
import PlayerMarket

public enum ClosingAuctionRules {
    public static let days = 3
    public static let secondsPerDay = 86_400.0
    public static let cityShare = 0.2
    public static let askShare = ClosingSaleRules.lowShare
    static let key = "closingAuctions"
    static let keptDone = 20
}

public struct ClosingLot: Codable, Equatable, Identifiable, Sendable {
    public enum Kind: String, Codable, Sendable { case machine, vehicle, goods, stock }

    public var id: String
    public var kind: Kind
    public var name: String
    public var quantity: Int
    public var value: Double
    public var ask: Double
    public var model: String?
    public var countryCode: String?
    public var assetID: Int?
    public var ageYears: Int = 0
    public var serverID: String?
    public var soldToPlayers: Int = 0
    public var playersPaid: Double = 0
    public var cityPaid: Double = 0

    public var left: Int { max(0, quantity - soldToPlayers) }
    public var cityPrice: Double { quantity > 0 ? jsRound(value * ClosingAuctionRules.cityShare * Double(left) / Double(quantity)) : 0 }
    public var canBePosted: Bool { serverID == nil && model != nil && ask >= 1 && left > 0 }
    public var assetRef: AssetRef? {
        guard let assetID, kind == .machine || kind == .vehicle else { return nil }
        return AssetRef(kind: kind == .vehicle ? .vehicle : .equipment, id: assetID)
    }
}

public struct ClosingAuction: Codable, Equatable, Identifiable, Sendable {
    public var companyID: Int
    public var company: String
    public var ownership: Double
    public var startedAt: Double
    public var endsAt: Double
    public var loans: Double
    public var bills: Double
    public var debtLeft: Double
    public var raised: Double = 0
    public var paidToOwner: Double = 0
    public var fromAccount: Double = 0
    public var settled = false
    public var lots: [ClosingLot]

    public var id: Int { companyID }
    public var debts: Double { loans + bills }
    public var cityOffer: Double { lots.reduce(0) { $0 + $1.cityPrice } }
    public func secondsLeft(at now: Double) -> Double { max(0, endsAt - now) }
}

extension GameState {
    var closingAuctions: [ClosingAuction] {
        get { rest[ClosingAuctionRules.key]?.decoded(as: [ClosingAuction].self) ?? [] }
        set {
            let open = newValue.filter { !$0.settled }
            let done = newValue.filter(\.settled).suffix(ClosingAuctionRules.keptDone)
            let kept = newValue.filter { auction in !auction.settled || done.contains { $0.companyID == auction.companyID } }
            if open.isEmpty && done.isEmpty { rest.removeValue(forKey: ClosingAuctionRules.key) } else { rest[ClosingAuctionRules.key] = JSONValue(encoding: kept) }
            noteClosingWorth(open)
        }
    }

    private mutating func noteClosingWorth(_ open: [ClosingAuction]) {
        guard !open.isEmpty else {
            rest.removeValue(forKey: StateKey.closingWorth)
            return
        }
        var assets = 0.0, debts = 0.0
        for auction in open {
            let offer = auction.cityOffer
            let toDebts = min(offer, auction.debtLeft)
            assets += toDebts + (offer - toDebts) * auction.ownership / 100
            debts += auction.debtLeft
        }
        rest[StateKey.closingWorth] = .object(["assets": .number(assets), "debts": .number(debts)])
    }

    mutating func raiseInClosingAuction(_ index: Int, _ amount: Double) {
        var auctions = closingAuctions
        guard auctions.indices.contains(index), amount > 0 else { return }
        var auction = auctions[index]
        auction.raised += amount
        let toDebts = min(auction.debtLeft, amount)
        auction.debtLeft -= toDebts
        let toOwner = jsRound((amount - toDebts) * auction.ownership / 100)
        if toOwner > 0 {
            auction.paidToOwner += toOwner
            Payments.playerReceives(&self, toOwner, label: "Closing sale of \(auction.company)", companyID: auction.companyID)
        }
        auctions[index] = auction
        closingAuctions = auctions
        writeClosingBill(auction)
    }

    mutating func settleClosingAuction(companyID: Int) {
        guard let index = closingAuctions.firstIndex(where: { $0.companyID == companyID && !$0.settled }) else { return }
        for lot in closingAuctions[index].lots.indices {
            let price = closingAuctions[index].lots[lot].cityPrice
            var auctions = closingAuctions
            auctions[index].lots[lot].cityPaid = price
            closingAuctions = auctions
            raiseInClosingAuction(index, price)
        }
        var auctions = closingAuctions
        var auction = auctions[index]
        let owed = jsRound(auction.debtLeft)
        if owed > 0 {
            auction.fromAccount = owed
            Ledger.move(&self, -owed, why: "Debts left after closing \(auction.company)", companyID: auction.companyID)
        }
        auction.debtLeft = 0
        auction.settled = true
        auctions[index] = auction
        closingAuctions = auctions
        writeClosingBill(auction)
        let got = auction.paidToOwner > 0 ? "What was left is in your account." : "Nothing was left after the debts."
        note("The closing sale of \(auction.company) is over. \(got)", companyID: auction.companyID)
    }

    mutating func writeClosingBill(_ auction: ClosingAuction) {
        guard let i = companyIndex(auction.companyID), var end = companies[i].end else { return }
        end.bill = CompanyEnd.Bill(things: auction.raised, loans: auction.loans, bills: auction.bills, others: 0, paid: auction.paidToOwner, fromAccount: auction.fromAccount)
        companies[i].end = end
    }

    mutating func bookClosingSale(listingID: String, quantity: Int, amount: Double) -> Bool {
        guard !listingID.isEmpty else { return false }
        var auctions = closingAuctions
        for i in auctions.indices {
            guard let k = auctions[i].lots.firstIndex(where: { $0.serverID == listingID }) else { continue }
            var lot = auctions[i].lots[k]
            let units = min(lot.left, max(1, quantity))
            let money = amount.isFinite ? max(0, amount) : 0
            if auctions[i].settled {
                let already = lot.quantity > 0 ? lot.cityPaid * Double(max(1, quantity)) / Double(lot.quantity) : lot.cityPaid
                let extra = jsRound(max(0, money - already) * auctions[i].ownership / 100)
                guard extra > 0 else { return true }
                auctions[i].paidToOwner += extra
                auctions[i].raised += max(0, money - already)
                lot.playersPaid += money
                auctions[i].lots[k] = lot
                closingAuctions = auctions
                Payments.playerReceives(&self, extra, label: "Closing sale of \(auctions[i].company)", companyID: auctions[i].companyID)
                writeClosingBill(auctions[i])
                return true
            }
            guard units > 0 else { return true }
            lot.soldToPlayers += units
            lot.playersPaid += money
            auctions[i].lots[k] = lot
            closingAuctions = auctions
            raiseInClosingAuction(i, money)
            return true
        }
        return false
    }
}

public extension GameEngine {
    struct WindUpTerms: Equatable, Sendable {
        public var saleValue: Double
        public var loans: Double
        public var bills: Double
        public var debts: Double
        public var fromAccount: Double
        public var toOwner: Double
    }

    func closingLots(companyID: Int) -> [ClosingLot] {
        guard let co = state.company(companyID) else { return [] }
        let catalog = MarketCatalog(state: state, data: data)
        var tagged = state
        var lots: [ClosingLot] = []
        for record in state.keptMachines(of: companyID) {
            let vehicle = record.ref.kind == .vehicle
            let key = tagged.tagMachineModel(record.ref)?.rawValue
            let age = tagged.marketAgeYears(record.ref)
            let value = max(0, record.detail[vehicle ? "bv" : MachineDetail.bookValue]?.double ?? 0)
            let reference = key.flatMap { marketReference(machineModel: $0, ageYears: age, countryCode: state.homeCountryCode)?.referencePrice } ?? value
            let line = record.detail[vehicle ? "model" : MachineDetail.line]?.string ?? ""
            lots.append(ClosingLot(id: "\(record.ref.kind.rawValue).\(record.ref.id)", kind: vehicle ? .vehicle : .machine,
                                   name: key.map { catalog.modelName($0) } ?? line.capitalized, quantity: 1, value: value,
                                   ask: jsRound(reference * ClosingAuctionRules.askShare), model: key, countryCode: state.homeCountryCode,
                                   assetID: record.ref.id, ageYears: age))
        }
        let held = state.holdings.held(by: state.playerOwner, kind: .stockLot).filter { $0.detail[MarketStockDetail.business]?.int == companyID }
        var goods: [String: (good: String, country: String, quantity: Double, value: Double)] = [:]
        for record in held {
            guard let good = record.detail[MarketStockDetail.good]?.string else { continue }
            let country = record.detail[MarketStockDetail.country]?.string ?? state.homeCountryCode
            var entry = goods["\(country).\(good)"] ?? (good, country, 0, 0)
            entry.quantity += record.detail[MarketStockDetail.quantity]?.double ?? 0
            entry.value += record.detail[MarketStockDetail.value]?.double ?? 0
            goods["\(country).\(good)"] = entry
        }
        for (id, entry) in goods.sorted(by: { $0.key < $1.key }) where entry.quantity >= 1 {
            let unit = entry.value / entry.quantity
            let reference = marketReference(good: GoodID(rawValue: entry.good), countryCode: entry.country)?.referencePrice ?? unit
            lots.append(ClosingLot(id: "goods.\(id)", kind: .goods, name: catalog.production.good(GoodID(rawValue: entry.good))?.name ?? entry.good,
                                   quantity: Int(entry.quantity), value: entry.value, ask: CentRounding.cents(reference * ClosingAuctionRules.askShare),
                                   model: entry.good, countryCode: entry.country))
        }
        let other = max(0, co.inventory - goods.values.reduce(0) { $0 + $1.value })
        if other >= 1 {
            lots.append(ClosingLot(id: "stock", kind: .stock, name: "Stock", quantity: 1, value: other, ask: 0))
        }
        return lots
    }

    func windUpTerms(companyID: Int) -> WindUpTerms? {
        guard let co = state.company(companyID), co.status.isLive else { return nil }
        let offer = closingLots(companyID: companyID).reduce(0) { $0 + $1.cityPrice }
        let owed = Self.closingDebts(co, state, context)
        let debts = owed.loans + owed.bills
        return WindUpTerms(saleValue: offer, loans: owed.loans, bills: owed.bills, debts: debts,
                           fromAccount: jsRound(max(0, debts - offer)), toOwner: jsRound(max(0, offer - debts) * co.ownership / 100))
    }

    func windUpEstimate(companyID: Int) -> Double { windUpTerms(companyID: companyID)?.toOwner ?? 0 }

    private static func closingDebts(_ co: Company, _ s: GameState, _ ctx: FinanceContext) -> (loans: Double, bills: Double) {
        let lastDays: Double = jsRound(PeriodTotals.profit(DayAccrual.store(co).accrued))
        var view = s
        view.idleOwnedBuildings(of: co.id)
        let loans: Double = view.loans(onAssetsOf: co.id).reduce(0.0) { $0 + $1.balance + Banking.accruedInterest(of: $1, state: view, context: ctx) }
        let bills: Double = CompanyFigures.billsOwed(co, bills: view.bills) + max(0, -lastDays)
        return (jsRound(loans), jsRound(bills))
    }

    @discardableResult mutating func windUpCompany(companyID: Int, now: Double = Date().timeIntervalSince1970) -> Bool {
        let lots = closingLots(companyID: companyID)
        var done = false
        update { s, _, ctx in
            guard let i = s.companyIndex(companyID), s.companies[i].status.isLive, Dismissal.closingRefusal(s, companyID: companyID) == nil else { return }
            let co = s.companies[i]
            let owed = Self.closingDebts(co, s, ctx)
            DayAccrual.close(&s, openDaysOf: i)
            let end = CompanyEnd(s, co, kind: .closed)
            s.idleOwnedBuildings(of: co.id)
            let interest = s.loans(onAssetsOf: co.id).reduce(0.0) { $0 + Banking.accruedInterest(of: $1, state: s, context: ctx) }
            if interest > 0 { Payments.book(&s, companyID: co.id, category: "int", amount: interest) }
            for l in s.loans(onAssetsOf: co.id) { Banking.close(loanID: l.id, repaid: l.balance, state: &s) }
            s.bills.clear(business: co.id)
            s.endContracts(ofBusiness: co.id)
            EquipmentMarket.endAllLeases(&s, companyIndex: i)
            s.releaseEquipmentAndVehicles(of: co.id)
            s.removeMarketStock(ofBusiness: co.id)
            s.endLeasedBuildings(of: co.id)
            s.companies[i].inventory = 0
            s.companies[i].status = .sold
            s.companies[i].end = end
            s.stats.companiesSold += 1
            for k in s.messages.indices where s.messages[k].companyID == co.id && s.messages[k].status == "open" { s.messages[k].set("status", "done") }
            var auctions = s.closingAuctions.filter { $0.companyID != co.id }
            auctions.append(ClosingAuction(companyID: co.id, company: co.name, ownership: co.ownership, startedAt: now,
                                           endsAt: now + Double(ClosingAuctionRules.days) * ClosingAuctionRules.secondsPerDay,
                                           loans: owed.loans, bills: owed.bills, debtLeft: owed.loans + owed.bills, lots: lots))
            s.closingAuctions = auctions
            s.writeClosingBill(auctions[auctions.count - 1])
            if lots.isEmpty {
                s.note("\(co.name) is closed down.", companyID: co.id)
                s.settleClosingAuction(companyID: co.id)
            } else {
                s.note("\(co.name) is closed down. Its things are on sale for \(ClosingAuctionRules.days) real days.", companyID: co.id)
            }
            done = true
        }
        return done
    }

    func closingAuctions() -> [ClosingAuction] { state.closingAuctions }

    func openClosingAuctions() -> [ClosingAuction] { state.closingAuctions.filter { !$0.settled } }

    func closingAuction(companyID: Int) -> ClosingAuction? { state.closingAuctions.first { $0.companyID == companyID } }

    func dueClosingAuctions(now: Double) -> [ClosingAuction] { openClosingAuctions().filter { now >= $0.endsAt } }

    mutating func settleClosingAuctions(now: Double) {
        let due = dueClosingAuctions(now: now)
        guard !due.isEmpty else { return }
        update { s, _, _ in
            for auction in due { s.settleClosingAuction(companyID: auction.companyID) }
        }
    }

    mutating func noteClosingListing(companyID: Int, lotID: String, serverID: String) {
        update { s, _, _ in
            var auctions = s.closingAuctions
            guard let i = auctions.firstIndex(where: { $0.companyID == companyID }), let k = auctions[i].lots.firstIndex(where: { $0.id == lotID }) else { return }
            auctions[i].lots[k].serverID = serverID
            s.closingAuctions = auctions
        }
    }
}
