import Foundation
import GameCore
import Simulation
import Events
import Businesses

struct CompanyHeaderSummary: Equatable, Sendable {
    var routeKey: String
    var name: String
    var kindLine: String
    var context: String
    var picture: MBArtKey
    var bannerID: String
    var crest: MBArtKey
    var status: MBStatusPill.State
    var statusText: String
    var lightsOff: Bool
}

struct CompanyPageSummary: ScreenSummary {
    var header: CompanyHeaderSummary
    var tabs: [CompanyTab]
    var hasProjects: Bool
    var workTitle: String
    var hasBook: Bool
    var isSetup: Bool
    var exists: Bool
    var title: String

    static func make(_ e: GameEngine, companyID: Int) -> CompanyPageSummary {
        let routeKey = NavRoute.company(companyID).key
        guard let co = e.state.company(companyID) else {
            let empty = CompanyHeaderSummary(routeKey: routeKey, name: "", kindLine: "", context: "", picture: .file("premises.none-small.1"), bannerID: "",
                                             crest: .file("trade.cafe"), status: .closed, statusText: "Closed", lightsOff: true)
            return CompanyPageSummary(header: empty, tabs: [.dashboard], hasProjects: false, workTitle: "", hasBook: false, isSetup: false, exists: false, title: "")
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
        case .bust: (status, statusText) = (.bad, "Shut down")
        }
        var parts: [String] = []
        if let ch = e.chainOf(companyID: companyID) { parts.append("Store of " + (ch["name"].string.isEmpty ? "your chain" : ch["name"].string)) }
        let runner = CompanyRunner.of(co, e).short
        if !runner.isEmpty { parts.append(runner) }
        let tradeName: String = e.tradeName(co)
        let city: String = e.cityName(co)
        let header = CompanyHeaderSummary(
            routeKey: routeKey,
            name: co.name,
            kindLine: tradeName.caseInsensitiveCompare(co.name) == .orderedSame ? city : tradeName + " \u{00B7} " + city,
            context: parts.joined(separator: " \u{00B7} "),
            picture: TradeArt.hero(tradeID: co.type, premisesKind: kind, squareMetres: m2, companyID: companyID),
            bannerID: e.companyBackdrop(companyID: companyID),
            crest: TradeArt.crest(logoID: e.companyLogoID(companyID: companyID), tradeID: co.type),
            status: status,
            statusText: statusText,
            lightsOff: gauge.map { $0.status == .closed || $0.status == .sold || $0.status == .bust } ?? false)
        return CompanyPageSummary(
            header: header,
            tabs: CompanyDetailView.tabs(co, e),
            hasProjects: CompanyDetailView.hasProjects(co, e),
            workTitle: CompanyDetailView.workTitle(co, e),
            hasBook: CompanyDetailView.hasBook(co, e),
            isSetup: co.status == .setup,
            exists: true,
            title: co.name)
    }
}
