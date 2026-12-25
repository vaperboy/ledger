import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Investments

public struct Quote: Identifiable, Equatable, Sendable {
    public var id: String { "\(kind.rawValue)-\(symbol)" }
    public var kind: Brokerage.Kind
    public var symbol: String
    public var name: String
    public var sector: String
    public var price: Double
    public var weekChange: Double?
    public var history: [Double]
    public var quantity: Double
    public var value: Double
    public var costBasis: Double
    public var isDelisted: Bool
}

public struct NewsItem: Identifiable, Equatable, Sendable {
    public var id: Int
    public var week: Int
    public var text: String
    public var tone: String
    public var companyID: Int = 0
    public var body: String = ""
}

public struct DepositInfo: Identifiable, Equatable, Sendable {
    public var id: Int
    public var balance: Double
    public var rate: Double
    public var weeksLeft: Int
}

public extension GameEngine {
    func quotes(_ kind: Brokerage.Kind) -> [Quote] {
        let inv = state.rest[StateKey.investments] ?? .null
        switch kind {
        case .crypto:
            let book = state.rest[StateKey.crypto]?.object ?? [:]
            let held = inv["crypto"]
            return book.keys.sorted().map { sym in
                let q = book[sym]!
                let h = q["h"].array.map { $0.double }
                var week: Double? = nil
                if h.count >= 2, h[h.count - 2] > 0 { week = h[h.count - 1] / h[h.count - 2] - 1 }
                let pos = held[sym]
                return Quote(kind: kind, symbol: sym, name: q["n"].string, sector: q["sec"].string, price: q["p"].double, weekChange: week, history: h,
                             quantity: pos["q"].double, value: Brokerage.positionValue(state, kind, sym), costBasis: pos["cost"].double, isDelisted: q["dead"].bool)
            }
        case .fund:
            let names = ["idx": "Index fund", "bond": "Bond fund", "mm": "Money-market fund"]
            return ["idx", "bond", "mm"].map { k in
                let pos = inv["funds"][k]
                return Quote(kind: .fund, symbol: k, name: names[k] ?? k, sector: "Fund", price: Brokerage.price(state, .fund, k), weekChange: nil, history: [],
                             quantity: pos["q"].double, value: Brokerage.positionValue(state, .fund, k), costBasis: pos["cost"].double, isDelisted: false)
            }
        }
    }

    var news: [NewsItem] { readMemo.value(stateStamp, "news") { newsFresh() } }

    func newsThisWeek(_ limit: Int) -> [NewsItem] {
        Array(news.filter { (n: NewsItem) -> Bool in n.week == state.week && !n.text.hasPrefix("Tip: ") }
            .sorted { (a: NewsItem, b: NewsItem) -> Bool in a.id > b.id }
            .prefix(limit))
    }

    private func newsFresh() -> [NewsItem] {
        let all: [NewsItem] = state.newsMessages.map { (m: Message) -> NewsItem in
            NewsItem(id: m.id, week: m.week, text: localized(m.title, companyID: m.companyID), tone: m.tone, companyID: m.companyID, body: localized(m.body, companyID: m.companyID))
        }
        return NewsText.latestPerSubject(all, week: { (n: NewsItem) -> Int in n.week }, text: { (n: NewsItem) -> String in n.text })
    }

    var deposits: [DepositInfo] {
        (state.rest[StateKey.investments]?["deposits"].array ?? []).enumerated().map {
            DepositInfo(id: $0.offset, balance: $0.element["bal"].double, rate: $0.element["rate"].double, weeksLeft: max(0, $0.element["wEnd"].int - state.week))
        }
    }

    func localized(_ text: String, companyID: Int = 0) -> String {
        let co = state.company(companyID)
        let cur = co.map { currency(for: $0) } ?? homeCurrency
        return TextTokens.resolve(text, country: cur.country, currency: cur)
    }

    func claimedExperienceYears(personID: Int) -> Double? {
        guard let p = state.people[personID], !p.value("claimExp").isNull else { return nil }
        return p.num("claimExp")
    }

    func tradeName(_ co: Company) -> String { data.catalog[co.type]?.name ?? co.type }
    func cityName(_ co: Company) -> String { data.countries.city(co.cityID, preferring: co.countryCode)?.city.name ?? co.cityID }
    func currency(for co: Company) -> Currency { context.currency(co.countryCode, state) }
}
