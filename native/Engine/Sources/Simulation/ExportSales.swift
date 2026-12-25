import Foundation
import GameCore
import Businesses
import Countries
import Production
import PlayerMarket

extension GameState {
    func exportQuotes(_ good: GoodID, from: String, data: GameData) -> [ExportQuote] {
        guard let quoted = TradeRoutes.serverQuotes(self, good, from: from) else { return [] }
        return quoted.map { q in
            var left = q
            left.room = max(0, q.room - TradeRoutes.sold(self, good, to: q.to))
            return left
        }
        .sorted { ($0.net, $1.to) > ($1.net, $0.to) }
    }

    func worthwhileExports(_ good: GoodID, from: String, data: GameData) -> [ExportQuote] {
        guard TradeRoutes.sellsAbroad(self, good), let list = MarketCatalog(state: self, data: data).listPrice(good, countryCode: from) else { return [] }
        let floor = GoodsMarket.price(self, good, countryCode: from, listPrice: list) * TradeRoutes.rules.worthSelling
        return exportQuotes(good, from: from, data: data).filter { $0.net >= floor && $0.room >= 1 }
    }

    func homePrice(_ good: GoodID, _ countryCode: String, data: GameData) -> Double {
        MarketCatalog(state: self, data: data).listPrice(good, countryCode: countryCode)
            .map { GoodsMarket.price(self, good, countryCode: countryCode, listPrice: $0) } ?? 0
    }

    func exportLines(_ good: GoodID, from: String, units: Double, building: AssetRef? = nil, aboveHomePrice: Bool, data: GameData) -> [ExportLine] {
        var left = units.rounded(.down)
        let floor = aboveHomePrice ? homePrice(good, from, data: data) : 0
        var lines: [ExportLine] = []
        for quote in worthwhileExports(good, from: from, data: data) where left >= 1 && quote.net > floor {
            let taken = min(left, quote.room.rounded(.down))
            guard taken >= 1 else { continue }
            left -= taken
            lines.append(ExportLine(good: good, from: from, to: quote.to, units: taken, building: building?.id))
        }
        return lines
    }

    private mutating func loadExport(_ line: ExportLine, units: Double) -> (cost: Double, makers: [Int: MadeSales]) {
        var remaining = units
        var cost = 0.0
        var made: [Int: MadeSales] = [:]
        let ref = line.building.map { AssetRef(kind: .building, id: $0) }
        for entry in saleLots(of: line.good, countryCode: line.from, building: ref) where remaining > 0.000001 {
            let taken = takeLot(entry.lot, up: remaining)
            remaining -= taken
            cost += taken * entry.lot.unitCost
            if let maker = entry.lot.makerID, company(maker) != nil {
                var part = made[maker] ?? MadeSales()
                part.units += taken
                part.cost += taken * entry.lot.unitCost
                made[maker] = part
            }
        }
        return (cost, made)
    }

    private mutating func markSoldAbroad(_ line: ExportLine, units: Double) {
        GoodsMarket.offered(&self, line.good, line.to, units: units)
        GoodsMarket.sold(&self, line.good, line.to, units: units)
        TradeRoutes.record(&self, line.good, to: line.to, units: units)
    }

    mutating func payExport(good: GoodID, from: String, units: Double, amount: Double, cost: Double, makers: [Int: MadeSales], automatic: Bool, data: GameData) {
        var made = makers
        let price = units > 0 ? amount / units : 0
        made = made.mapValues { part in
            var sold = part
            sold.revenue = part.units * price
            return sold
        }
        creditSale(revenue: amount, cost: cost, made: made, label: "Goods sold abroad", subsidised: false, data: data)
        GoodsMarket.recordSale(&self, good, from, units: units, revenue: amount, cost: cost, automatic: automatic)
    }

    mutating func bookExport(_ line: ExportLine, units: Double, amount: Double, data: GameData) {
        let load = loadExport(line, units: units)
        markSoldAbroad(line, units: units)
        payExport(good: line.good, from: line.from, units: units, amount: amount, cost: load.cost, makers: load.makers, automatic: line.building == nil, data: data)
    }

    mutating func shipExport(_ line: ExportLine, units: Double, expected: Double, ref: String, days: Int, arrivesAt: Double) {
        let load = loadExport(line, units: units)
        markSoldAbroad(line, units: units)
        let makers = load.makers.sorted { $0.key < $1.key }.map { ExportShipment.Maker(id: $0.key, units: $0.value.units, cost: $0.value.cost) }
        TradeRoutes.setShipments(&self, TradeRoutes.shipments(self) + [ExportShipment(ref: ref, good: line.good, from: line.from, to: line.to, units: units, cost: load.cost,
                                                                                     expected: expected, days: days, arrivesAt: arrivesAt, makers: makers, automatic: line.building == nil)])
    }

    mutating func receiveExport(_ item: OnlineSettlement, amount: Double, data: GameData) -> Bool {
        guard item.kind == ExportSettlements.kind else { return false }
        var list = TradeRoutes.shipments(self)
        guard let at = list.firstIndex(where: { $0.ref == item.meta["shipment"].string }) else { return false }
        let shipment = list.remove(at: at)
        TradeRoutes.setShipments(&self, list)
        let paid = item.accountAmount > 0 ? item.accountAmount * OnlineSettlements.gameRate(item.currency, self, data) : amount
        var made: [Int: MadeSales] = [:]
        for maker in shipment.makers where company(maker.id) != nil {
            var part = MadeSales()
            part.units = maker.units
            part.cost = maker.cost
            made[maker.id] = part
        }
        payExport(good: shipment.good, from: shipment.from, units: shipment.units, amount: paid, cost: shipment.cost, makers: made, automatic: shipment.automatic, data: data)
        OnlineSettlements.noteWalletMovement(&self, item, data: data)
        let name = data.countries[shipment.to]?.name ?? shipment.to
        addMessage(from: "Trade", title: "Your goods arrived in \(name)", body: item.label, tone: "good")
        return true
    }

    func exportRoom(_ good: GoodID, from: String, data: GameData) -> Double {
        worthwhileExports(good, from: from, data: data).reduce(0) { $0 + $1.room + TradeRoutes.sold(self, good, to: $1.to) }
    }
}

public struct ExportOfferRead: Equatable, Sendable {
    public var countryName: String
    public var left: Double
    public var days: Int
}

enum ExportSettlements {
    static let kind = "export_sale"
}

public struct ExportShipmentRead: Equatable, Sendable, Identifiable {
    public var id: String
    public var good: GoodID
    public var countryName: String
    public var units: Double
    public var expected: Double
    public var arrivesAt: Double

    public func daysLeft(now: Double) -> Int { TradeRoutes.daysLeft(arrivesAt: arrivesAt, now: now) }
}

public extension GameEngine {
    var exportsOnTheWay: [ExportShipmentRead] {
        TradeRoutes.shipments(state).map {
            ExportShipmentRead(id: $0.ref, good: $0.good, countryName: data.countries[$0.to]?.name ?? $0.to, units: $0.units, expected: $0.expected, arrivesAt: $0.arrivesAt)
        }
        .sorted { ($0.arrivesAt, $0.id) < ($1.arrivesAt, $1.id) }
    }

    func bestExport(_ good: GoodID, from: String? = nil) -> ExportOfferRead? {
        let code = from ?? state.homeCountryCode
        guard let best = state.exportQuotes(good, from: code, data: data).first(where: { $0.net > 0 }), let country = data.countries[best.to] else { return nil }
        return ExportOfferRead(countryName: country.name, left: best.net, days: best.days)
    }

    var pendingExport: ExportRequest? { TradeRoutes.pending(state) }

    mutating func requestExport(id: String, good: GoodID, quantity: Double, building: AssetRef? = nil, countryCode: String? = nil, aboveHomePrice: Bool) {
        update { s, data, _ in
            guard TradeRoutes.pending(s) == nil else { return }
            let code = countryCode ?? building.flatMap { s.storageBuilding($0)?.plot.country } ?? s.homeCountryCode
            let units = min(quantity, s.sellableUnits(of: good, countryCode: code, building: building))
            let lines = s.exportLines(good, from: code, units: units, building: building, aboveHomePrice: aboveHomePrice, data: data)
            if !lines.isEmpty { TradeRoutes.setPending(&s, ExportRequest(id: id, lines: lines)) }
        }
    }

    mutating func requestLeftoverExports(id: String) {
        update { s, data, _ in
            guard TradeRoutes.pending(s) == nil else { return }
            var lines: [ExportLine] = []
            for good in GoodsMarket.autoSellGoods(s).sorted(by: { $0.rawValue < $1.rawValue }) {
                for code in Set(s.playerLots(of: good).compactMap(\.lot.countryCode)).sorted() {
                    let left = s.sellableUnits(of: good, countryCode: code) - GoodsMarket.demandLeft(s, good, countryCode: code, countries: data.countries)
                    lines += s.exportLines(good, from: code, units: left, aboveHomePrice: false, data: data)
                }
            }
            if !lines.isEmpty { TradeRoutes.setPending(&s, ExportRequest(id: id, lines: Array(lines.prefix(200)))) }
        }
    }

    @discardableResult
    mutating func bookExports(_ answer: JSONValue) -> (units: Double, amount: Double) {
        var total: (units: Double, amount: Double) = (0, 0)
        update { s, data, _ in
            guard let pending = TradeRoutes.pending(s), pending.id.lowercased() == answer["request"].string.lowercased() else { return }
            TradeRoutes.setPending(&s, nil)
            let currency = answer["currency"].string
            let rate = OnlineSettlements.gameRate(currency, s, data)
            var asked = pending.lines
            for row in answer["lines"].array {
                let paid = row["amount"].double, units = row["units"].double
                guard paid > 0, units > 0,
                      let at = asked.firstIndex(where: { $0.good.rawValue == row["good"].string && $0.from == row["from"].string && $0.to == row["to"].string }) else { continue }
                let line = asked.remove(at: at)
                let shipment = row["shipment"].string
                if !shipment.isEmpty {
                    s.shipExport(line, units: units, expected: paid * rate, ref: shipment, days: row["days"].int, arrivesAt: row["arrivesAt"].double)
                } else {
                    s.bookExport(line, units: units, amount: paid * rate, data: data)
                    OnlineSettlements.noteWalletMovement(&s, OnlineSettlement(id: pending.id, amount: paid, currency: currency, kind: ExportSettlements.kind, accountAmount: paid), data: data)
                }
                total.units += units
                total.amount += paid * rate
            }
        }
        return total
    }

    mutating func dropExportRequest() {
        update { s, _, _ in TradeRoutes.setPending(&s, nil) }
    }

    mutating func useImportQuotes(_ quotes: JSONValue) {
        update { s, _, _ in TradeRoutes.applyImports(&s, quotes: quotes) }
    }

    func importOffers(_ good: GoodID, to: String? = nil) -> [ImportOffer] {
        TradeRoutes.imports(state, good, to: to ?? state.homeCountryCode)
    }

    mutating func clearExportQuotes() {
        update { s, _, _ in TradeRoutes.clearQuotes(&s) }
    }

    func exportQuotes(_ good: GoodID, from: String? = nil) -> [ExportQuote] {
        state.exportQuotes(good, from: from ?? state.homeCountryCode, data: data)
    }

    func sellsAbroad(_ good: GoodID) -> Bool { TradeRoutes.sellsAbroad(state, good) }

    mutating func setSellsAbroad(_ good: GoodID, _ abroad: Bool) {
        update { s, _, _ in TradeRoutes.setSellsAbroad(&s, good, abroad) }
    }

    mutating func useExportQuotes(_ quotes: JSONValue) {
        update { s, _, _ in TradeRoutes.apply(&s, quotes: quotes) }
    }
}
