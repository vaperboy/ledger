import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Events

public struct MarketCompetitor: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var isYours: Bool
    public var companyID: Int?
    public var competitorID: Int?
    public var isComputer: Bool
    public var share: Double
    public var revenue: Double
    public var priceIndex: Double?
    public var rating: Double?
    public var reviewCount: Int
    public var sizeWord: String
    public var growth: Double?
}

public struct CompanyMarketPosition: Identifiable, Equatable {
    public var id: Int { companyID }
    public var companyID: Int
    public var name: String
    public var tradeID: String, tradeName: String
    public var cityID: String, cityName: String
    public var countryCode: String
    public var marketKey: String
    public var national: Bool
    public var share: Double
    public var shareText: String
    public var knowledge: MarketMap.Knowledge.Level
    public var shareHistory: [Double]
    public var shareChange: Double?
    public var rank: Int, of: Int
    public var priceIndex: Double?
    public var rating: Double?
    public var marketRating: Double?
    public var ratingVsMarket: Double?
    public var growth: Double?
    public var yourSales: Double
    public var marketSales: Double
    public var topRivals: [MarketCompetitor]
    public var competitors: [MarketCompetitor]
}

public extension GameEngine {

    func marketPositions() -> [CompanyMarketPosition] {
        readMemo.value(stateStamp, "marketPositions") { marketPositionsFresh() }
    }

    private func marketPositionsFresh() -> [CompanyMarketPosition] {
        MarketMap.markets(state, data: data).flatMap { m in m.companyIDs.compactMap { marketPosition(companyID: $0, market: m) } }
    }

    func marketPosition(companyID: Int) -> CompanyMarketPosition? {
        guard let m = MarketMap.markets(state, data: data).first(where: { $0.companyIDs.contains(companyID) }) else { return nil }
        return marketPosition(companyID: companyID, market: m)
    }

    func marketCompetitors(companyID: Int) -> [MarketCompetitor] { marketPosition(companyID: companyID)?.competitors ?? [] }

    private func marketPosition(companyID: Int, market m: MarketMap.Market) -> CompanyMarketPosition? {
        guard let co = state.company(companyID), let bd = data.catalog[co.type] else { return nil }
        let w = World(state: state, data: data)
        let truth = MarketMap.truth(state, m, data: data)
        let know = MarketMap.knowledge(state, m)
        let national = m.kind == .national
        let total = max(1, truth.total)
        var rows: [MarketCompetitor] = []
        let mine = m.companyIDs.compactMap { state.company($0) }
        let rivals = national ? [] : Competitors.members(state, for: co)
        var prices: [String: Double] = [:]
        if !national {
            for c in mine { prices["c\(c.id)"] = Pricing.ticket(c, bd, w) }
            let unit = Pricing.ticket(co, bd, w) / max(0.01, Pricing.priceIndex(co, w))
            for r in rivals { prices["r\(r.id)"] = unit * r.priceFactor }
        }
        let avgPrice = prices.isEmpty ? 0 : prices.sorted(by: { $0.key < $1.key }).reduce(0) { $0 + $1.value } / Double(prices.count)
        func sizeWord(_ rev: Double) -> String {
            let ref = max(1, truth.total / Double(max(1, truth.players.count + mine.count)))
            return rev >= ref * 1.3 ? "Large" : rev >= ref * 0.7 ? "Medium" : "Small"
        }
        for c in mine {
            let rev = national ? (mine.count == 1 ? truth.mine : truth.mine / Double(mine.count)) : MarketMap.annualRevenue(c)
            let n = Reviews.count(c)
            rows.append(MarketCompetitor(id: "c\(c.id)", name: c.name, isYours: true, companyID: c.id, competitorID: nil, isComputer: false, share: rev / total, revenue: rev,
                                         priceIndex: avgPrice > 0 ? prices["c\(c.id)"].map { $0 / avgPrice } : nil,
                                         rating: national || n < Reviews.minimumShown ? nil : Reviews.rating(c), reviewCount: n, sizeWord: sizeWord(rev),
                                         growth: Self.growth(c)))
        }
        for p in truth.players {
            let r = p.competitorID.flatMap { id in rivals.first { $0.id == id } }
            rows.append(MarketCompetitor(id: p.id, name: p.name, isYours: false, companyID: nil, competitorID: p.competitorID, isComputer: r?.isComputer ?? true, share: p.share, revenue: p.revenue,
                                         priceIndex: r.flatMap { r in avgPrice > 0 ? prices["r\(r.id)"].map { $0 / avgPrice } : nil },
                                         rating: r.map { Reviews.competitorRating(seed: state.seed, competitorID: $0.id, size: $0.size) },
                                         reviewCount: r.map { Reviews.competitorReviewCount(bd, size: $0.size, week: state.week) } ?? 0, sizeWord: sizeWord(p.revenue),
                                         growth: nil))
        }
        rows.sort { $0.revenue > $1.revenue }
        let me = rows.first { $0.companyID == companyID }
        let rank = (rows.firstIndex { $0.companyID == companyID } ?? 0) + 1
        let others = rows.filter { $0.companyID != companyID }.compactMap { $0.rating }
        let marketRating = others.isEmpty ? nil : others.reduce(0, +) / Double(others.count)
        let hist = MarketMap.history(state, key: m.id).map { $0.share }
        let est = MarketMap.estimate(me?.share ?? 0, key: "my" + m.id, know, seed: state.seed, week: state.week)
        return CompanyMarketPosition(companyID: co.id, name: co.name, tradeID: co.type, tradeName: bd.name, cityID: co.cityID, cityName: cityName(co),
                                     countryCode: co.countryCode, marketKey: m.id, national: national, share: me?.share ?? 0, shareText: MarketMap.text(est),
                                     knowledge: know.level, shareHistory: hist, shareChange: hist.count >= 2 ? hist[hist.count - 1] - hist[hist.count - 2] : nil,
                                     rank: rank, of: rows.count, priceIndex: me?.priceIndex, rating: me?.rating, marketRating: marketRating,
                                     ratingVsMarket: me?.rating.flatMap { r in marketRating.map { r - $0 } }, growth: me?.growth,
                                     yourSales: me?.revenue ?? 0, marketSales: truth.total,
                                     topRivals: Array(rows.filter { !$0.isYours }.prefix(3)), competitors: rows)
    }

    static func growth(_ c: Company) -> Double? {
        let h = c.activityHistory.suffix(6)
        guard h.count == 6 else { return nil }
        let a = h.prefix(3).reduce(0) { $0 + $1.revenue }, b = h.suffix(3).reduce(0) { $0 + $1.revenue }
        return a > 0 ? pow(b / a, 4) - 1 : nil
    }

}
