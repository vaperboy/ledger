import Foundation
import GameCore
import Simulation
import Events
import Businesses

struct CompanyPageSummary: ScreenSummary {
    var hero: MBTradeHeroSummary
    var world: WorldScene? = nil
    var tabs: [CompanyTab]
    var hasProjects: Bool
    var workTitle: String
    var hasBook: Bool
    var isSetup: Bool
    var exists: Bool
    var title: String
    var tradeName: String
    var contextLine: String

    static func make(_ e: GameEngine, companyID: Int) -> CompanyPageSummary {
        let routeKey = NavRoute.company(companyID).key
        guard let co = e.state.company(companyID) else {
            let empty = MBTradeHeroSummary(
                companyID: companyID, routeKey: routeKey, name: "", kindLine: "", picture: .file("premises.none-small.1"),
                crest: .file("trade.cafe"), status: .closed, statusText: "Closed", lightsOff: true, worth: 0, currencyCode: "",
                gaugeLabel: "", gaugeFraction: 0, gaugeCentre: "", gaugeCaption: "", gaugeTone: .brass, hasGaugeData: false)
            return CompanyPageSummary(hero: empty, tabs: [.overview], hasProjects: false, workTitle: "", hasBook: false, isSetup: false, exists: false, title: "", tradeName: "", contextLine: "")
        }
        let gauge = e.tradeGauge(companyID: companyID)
        let trade = e.tradeInfo(companyID: companyID)
        let prem = co.value("prem")
        let kind: String? = prem["kind"].isNull ? trade?.premisesKind : prem["kind"].string
        let m2: Double = prem["m2"].double > 0 ? prem["m2"].double : (trade?.premisesM2 ?? 0)
        let status: MBStatusPill.State
        let statusText: String
        switch gauge?.status ?? .open {
        case .open: (status, statusText) = (.ok, "Open")
        case .atCapacity: (status, statusText) = (.tight, "At capacity")
        case .closed: (status, statusText) = (.closed, "Closed")
        case .setup: (status, statusText) = (.live, "Setting up")
        case .sold: (status, statusText) = (.closed, "Sold")
        case .bust: (status, statusText) = (.bad, "Bankrupt")
        }
        let fraction = gauge?.fraction ?? 0
        let hasData = gauge?.hasData ?? false
        let carTrade = co.type == "cardealer" || co.type == "usedcar"
        let tone: MBRingGauge.Tone
        if gauge?.status == .atCapacity || (gauge?.family == .retail && !carTrade && fraction < 0.25) {
            tone = .caution
        } else if gauge?.status == .open && hasData && fraction == 0 {
            tone = .loss
        } else {
            tone = .brass
        }
        let hero = MBTradeHeroSummary(
            companyID: companyID,
            routeKey: routeKey,
            name: co.name,
            kindLine: e.tradeName(co) + " \u{00B7} " + e.cityName(co),
            picture: TradeArt.hero(tradeID: co.type, premisesKind: kind, squareMetres: m2, companyID: companyID),
            crest: TradeArt.crest(logoID: e.companyLogoID(companyID: companyID), tradeID: co.type),
            status: status,
            statusText: statusText,
            lightsOff: gauge.map { $0.status == .closed || $0.status == .sold || $0.status == .bust } ?? false,
            worth: CompanySale.estimatedValue(e.state, companyID: companyID, data: e.data),
            currencyCode: e.currency(for: co).country.currencyCode,
            gaugeLabel: gauge?.label ?? "",
            gaugeFraction: fraction,
            gaugeCentre: gauge?.centre ?? "",
            gaugeCaption: gauge?.caption ?? "",
            gaugeTone: tone,
            hasGaugeData: hasData)
        var parts: [String] = []
        if let ch = e.chainOf(companyID: companyID) { parts.append("Store of " + (ch["name"].string.isEmpty ? "your chain" : ch["name"].string)) }
        let runner = CompanyRunner.of(co, e).short
        if !runner.isEmpty { parts.append(runner) }
        return CompanyPageSummary(
            hero: hero,
            world: e.salesDesk(companyID: companyID) == nil ? e.worldScene(companyID: companyID) : nil,
            tabs: CompanyDetailView.tabs(co, e),
            hasProjects: CompanyDetailView.hasProjects(co, e),
            workTitle: CompanyDetailView.workTitle(co, e),
            hasBook: CompanyDetailView.hasBook(co, e),
            isSetup: co.status == .setup,
            exists: true,
            title: co.name,
            tradeName: e.tradeName(co),
            contextLine: parts.joined(separator: " \u{00B7} "))
    }
}
