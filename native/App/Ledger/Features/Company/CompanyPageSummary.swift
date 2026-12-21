import Foundation
import GameCore
import Simulation
import Events
import Businesses

struct CompanyHeaderSummary: Equatable, Sendable {
    var routeKey: String
    var picture: MBArtKey
    var crest: MBArtKey
    var status: MBStatusPill.State
    var statusText: String
    var lightsOff: Bool
    var identity: CompanyIdentity
}

struct CompanyPageSummary: ScreenSummary {
    var header: CompanyHeaderSummary
    var tabs: [CompanyTab]
    var hasProjects: Bool
    var workTitle: String
    var isSetup: Bool
    var exists: Bool
    var title: String

    static func make(_ e: GameEngine, companyID: Int) -> CompanyPageSummary {
        let routeKey = NavRoute.company(companyID).key
        guard let co = e.state.company(companyID) else {
            let empty = CompanyHeaderSummary(routeKey: routeKey, picture: .file("premises.none-small.1"),
                                             crest: .file("trade.cafe"), status: .closed, statusText: "Closed", lightsOff: true,
                                             identity: CompanyIdentity.listed(id: routeKey, name: "", crest: nil, tradeID: "", trade: "", city: "", ownerName: ""))
            return CompanyPageSummary(header: empty, tabs: [.dashboard], hasProjects: false, workTitle: "", isSetup: false, exists: false, title: "")
        }
        let gauge = e.tradeGauge(companyID: companyID)
        let trade = e.tradeInfo(companyID: companyID)
        let prem = e.state.premises(of: co)
        let kind: String? = prem.kind ?? trade?.premisesKind
        let m2: Double = prem.squareMetres > 0 ? prem.squareMetres : (trade?.premisesM2 ?? 0)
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
        let header = CompanyHeaderSummary(
            routeKey: routeKey,
            picture: TradeArt.hero(tradeID: co.type, premisesKind: kind, squareMetres: m2, companyID: companyID),
            crest: TradeArt.crest(logoID: e.companyLogoID(companyID: companyID), tradeID: co.type),
            status: status,
            statusText: statusText,
            lightsOff: gauge.map { $0.status == .closed || $0.status == .sold || $0.status == .bust } ?? false,
            identity: CompanyIdentity.make(e, co, ownerName: e.state.player.name))
        return CompanyPageSummary(
            header: header,
            tabs: CompanyDetailView.tabs(co, e),
            hasProjects: CompanyDetailView.hasProjects(co, e),
            workTitle: CompanyDetailView.workTitle(co, e),
            isSetup: co.status == .setup,
            exists: true,
            title: co.name)
    }
}
