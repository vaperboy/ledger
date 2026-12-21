import SwiftUI
import GameCore
import Simulation
import Countries

struct CompanyIdentity: Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var crest: MBArtKey?
    var mark: EmblemSpec?
    var tradeID: String
    var trade: String
    var city: String
    var ownerName: String
    var foundedWeek: Int?
    var standing: CompanyStanding
    var weekProfit: Double?
    var weekProfitText: String?

    var kindLine: String {
        if city.isEmpty { return trade }
        if trade.isEmpty || trade.caseInsensitiveCompare(name) == .orderedSame { return city }
        return trade + " \u{00B7} " + city
    }

    var bannerLine: String {
        var parts: [String] = []
        if !trade.isEmpty { parts.append(trade) }
        if !city.isEmpty { parts.append(city) }
        if !ownerName.isEmpty { parts.append("owner " + ownerName) }
        if let foundedWeek { parts.append("since week \(foundedWeek + 1)") }
        return parts.joined(separator: " \u{00B7} ")
    }

    var bandColours: (top: UInt32, bottom: UInt32) {
        let spec: EmblemSpec = mark ?? EmblemCatalog.trade(tradeID) ?? EmblemCatalog.neutral
        return (spec.top, spec.bottom)
    }

    static func make(_ e: GameEngine, _ co: Company, ownerName: String) -> CompanyIdentity {
        let profit: Double? = e.businessResults(companyID: co.id)?.week.estimatedProfit
        let currency: Currency = e.currency(for: co)
        return CompanyIdentity(
            id: "company-\(co.id)",
            name: co.name,
            crest: TradeArt.crest(logoID: e.companyLogoID(companyID: co.id), tradeID: co.type),
            mark: e.businessMark(co),
            tradeID: co.type,
            trade: e.tradeName(co),
            city: e.cityName(co),
            ownerName: ownerName,
            foundedWeek: co.foundedWeek,
            standing: CompanyStanding(health: co.status == .setup ? BusinessHealth.setup : e.companyHealth(co).health, weekProfit: profit),
            weekProfit: profit,
            weekProfitText: profit.map { (v: Double) -> String in MBMoneyFormat.parts(v, currency: currency, signed: true, short: true).text })
    }

    @MainActor static func mine(_ e: GameEngine, _ co: Company) -> CompanyIdentity {
        make(e, co, ownerName: ProfileLocal.shared.shown(e.state.player.name))
    }

    static func listed(id: String, name: String, crest: MBArtKey?, tradeID: String, trade: String, city: String, ownerName: String, standing: CompanyStanding = .unknown) -> CompanyIdentity {
        CompanyIdentity(id: id, name: name, crest: crest, mark: nil, tradeID: tradeID, trade: trade, city: city, ownerName: ownerName,
                        foundedWeek: nil, standing: standing, weekProfit: nil, weekProfitText: nil)
    }

    @MainActor static func mine(_ e: GameEngine, _ co: Company) -> CompanyIdentity {
        make(e, co, ownerName: ProfileLocal.shared.shown(e.state.player.name))
    }

    static func listed(id: String, name: String, crest: MBArtKey?, tradeID: String, trade: String, city: String, ownerName: String, standing: CompanyStanding = .unknown) -> CompanyIdentity {
        CompanyIdentity(id: id, name: name, crest: crest, mark: nil, tradeID: tradeID, trade: trade, city: city, ownerName: ownerName,
                        foundedWeek: nil, standing: standing, weekProfit: nil, weekProfitText: nil)
    }

    static func make(_ c: OnlineCompany, ownerName: String) -> CompanyIdentity {
        CompanyIdentity(
            id: "online-" + c.id,
            name: c.name,
            crest: nil,
            mark: nil,
            tradeID: "",
            trade: c.trade,
            city: c.city,
            ownerName: ownerName,
            foundedWeek: nil,
            standing: CompanyStanding(health: c.health),
            weekProfit: nil,
            weekProfitText: nil)
    }
}
