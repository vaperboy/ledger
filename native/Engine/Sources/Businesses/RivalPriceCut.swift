import Foundation
import GameCore
import Countries
import Finance

public enum RivalPriceCut {
    public enum Counter: String, Sendable, CaseIterable { case match, quality, brand }
    public enum CounterResult: Equatable, Sendable { case done(String), alreadyLowest, notEnoughCash, newCompany(Int), failed(String) }

    public static func priceCut(_ s: GameState, companyID: Int, rivalID: Int) -> (pct: Int, end: Int, answered: String?)? {
        guard let co = s.company(companyID), let raw = s.rest[StateKey.cityMarkets]?[Rivals.key(co)]["riv"].array.first(where: { $0["id"].int == rivalID }), !raw["uc27"].isNull else { return nil }
        let u = raw["uc27"]
        return (u["pct"].int, u["end"].int, u["resp"].isNull ? nil : u["resp"].string)
    }

    public static func answerPriceCut(_ s: inout GameState, companyID: Int, rivalID: Int, answer k: Counter, data: GameData, context fc: FinanceContext) -> CounterResult {
        guard let ci = s.companyIndex(companyID), let cut = priceCut(s, companyID: companyID, rivalID: rivalID), cut.answered == nil else { return .failed("This has passed.") }
        let co = s.companies[ci], key = Rivals.key(co), left = max(1, cut.end - s.week)
        let wanted = 1 - Double(cut.pct) / 300
        func soften(_ s: inout GameState, to f: (Double) -> Double) {
            var mods = s.companies[ci].value(CompanyKey.modifiers).array
            if let m = mods.firstIndex(where: { $0["k"].string == "dem" && abs($0["m"].double - wanted) < 1e-9 }) { mods[m]["m"] = .number(f(mods[m]["m"].double)) }
            s.companies[ci].set(CompanyKey.modifiers, .array(mods))
        }
        func answered(_ s: inout GameState, _ text: String) { Rivals.mutate(&s, key: key, id: rivalID) { $0["uc27"]["resp"] = .string(text) } }
        switch k {
        case .match:
            guard co.priceLevel > -3 else { return .alreadyLowest }
            var f = co.value(CompanyKey.flags); f["match27"] = .object(["prev": .number(co.priceLevel), "end": .number(Double(cut.end))]); s.companies[ci].set(CompanyKey.flags, f)
            s.companies[ci].priceLevel = co.priceLevel - 1
            soften(&s) { _ in 1 }
            answered(&s, "matched their price")
            return .done("Prices lowered at \(co.name) until the cut ends.")
        case .quality:
            let q = Rivals.roundTo(co.lastWeekRevenue * 0.03 * Double(min(6, left)), 1)
            guard s.cash >= q else { return .notEnoughCash }
            Payments.companyPays(&s, companyID: companyID, amount: q, category: "mkt", label: "Campaign: why we are better")
            soften(&s) { 1 - (1 - $0) * 0.5 }
            s.companies[ci].reputation = min(100, s.companies[ci].reputation + 2)
            answered(&s, "held prices and sold quality")
            return .done("Campaign running.")
        case .brand:
            guard let bd = data.catalog[co.type] else { return .failed("Unknown trade.") }
            let first = co.name.split(separator: " ").first.map(String.init) ?? co.name
            switch CompanySetup.create(&s, tradeID: co.type, cityID: co.cityID, size: max(bd.minSize, min(bd.maxSize, 0.5)), name: "\(first) Express", countryCode: co.countryCode, data: data, context: fc) {
            case .failure(.notEnoughCash): return .notEnoughCash
            case .failure(let e): return .failed("Could not start the second brand: \(e)")
            case .success(let id):
                if let i = s.companyIndex(id) {
                    s.companies[i].priceLevel = -2
                    var f = s.companies[i].value(CompanyKey.flags); f["brand27"] = .number(Double(companyID)); s.companies[i].set(CompanyKey.flags, f)
                }
                answered(&s, "started a cheap second brand")
                return .newCompany(id)
            }
        }
    }

    static func weekly(_ s: inout GameState) {
        for i in s.companies.indices where s.companies[i].status.isLive {
            let flags = s.companies[i].value(CompanyKey.flags)
            if !flags["match27"].isNull, Double(s.week) >= flags["match27"]["end"].double {
                s.companies[i].priceLevel = flags["match27"]["prev"].double
                var f = flags; f["match27"] = .null; s.companies[i].set(CompanyKey.flags, f)
                s.note("\(s.companies[i].name) is back at its normal prices.", companyID: s.companies[i].id)
            }
        }
    }
}
