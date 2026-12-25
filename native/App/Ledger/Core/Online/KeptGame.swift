import Foundation
import GameCore
import Countries
import OnlineLogic
import SaveSystem
import Simulation

enum GameDay {
    static func number(week: Int, day: Int) -> Int { week * 7 + day + 1 }
}

struct KeptGame: Equatable, Sendable {
    var played: String
    var shops: [AccountShop]
    var more: Int
    var day: Int?
    var worth: String?

    var line: String {
        [shops.first?.name, day.map { (d: Int) -> String in shops.isEmpty ? "Day \(d)" : "day \(d)" }, worth].compactMap { $0 }.joined(separator: ", ")
    }

    static func shops(_ companies: [Company]) -> [AccountShop] {
        companies.prefix(AccountShop.shown).map { (c: Company) -> AccountShop in AccountShop(name: c.name, trade: c.type) }
    }

    static func played(_ date: Date, now: Date = Date()) -> String {
        let seconds: Double = now.timeIntervalSince(date)
        return seconds < 60 ? "Played just now" : "Played " + AwayDuration.text(seconds: seconds) + " ago"
    }

    static func money(_ value: Double?, _ currency: Currency?) -> String? {
        guard let value, let currency else { return nil }
        return abs(value) < 1_000_000 ? currency.amount(value) : currency.compact(value)
    }

    static func playing(_ e: GameEngine) -> KeptGame {
        let live: [Company] = e.state.liveCompanies
        return KeptGame(played: "Played just now", shops: shops(live), more: max(0, live.count - AccountShop.shown),
                        day: GameDay.number(week: e.state.week, day: e.state.day),
                        worth: money(e.netWorthSeries(days: 30).last ?? e.netWorth.total, e.homeCurrency))
    }

    static func saved(_ s: SaveSummary, now: Date = Date()) -> KeptGame {
        let named: [AccountShop] = s.companyName.map { (n: String) -> [AccountShop] in [AccountShop(name: n, trade: nil)] } ?? []
        return KeptGame(played: played(s.savedAt, now: now), shops: named, more: max(0, s.companies - named.count),
                        day: s.day.map { (d: Int) -> Int in GameDay.number(week: s.week, day: d) }, worth: money(s.netWorth, HomeCurrency.of(s.countryCode)))
    }

    static func account(_ g: AccountGameInfo, now: Date = Date()) -> KeptGame {
        let shops: [AccountShop] = g.shops ?? g.company.map { (n: String) -> [AccountShop] in [AccountShop(name: n, trade: nil)] } ?? []
        return KeptGame(played: played(g.updatedAt, now: now), shops: Array(shops.prefix(AccountShop.shown)),
                        more: max(0, (g.shopCount ?? shops.count) - min(shops.count, AccountShop.shown)),
                        day: g.week.map { (w: Int) -> Int in GameDay.number(week: w, day: g.day ?? 0) },
                        worth: money(g.netWorth, g.countryCode.flatMap { (c: String) -> Currency? in HomeCurrency.of(c) }))
    }

    @MainActor static func onThisPhone(_ store: GameStore) -> KeptGame? {
        if let e = store.engine { return playing(e) }
        return store.currentSaveSummary().map { (s: SaveSummary) -> KeptGame in saved(s) }
    }
}
