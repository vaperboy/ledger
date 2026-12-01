import Foundation
import GameCore

public struct TradeGauge: Equatable, Sendable {
    public enum Family: String, Sendable, CaseIterable { case venue, retail, svc, prod, logi, project, rent, fin, energy, club }
    public enum Status: String, Sendable { case open, atCapacity, closed, setup, sold, bust }
    public var family: Family
    public var label: String
    public var fraction: Double
    public var centre: String
    public var caption: String
    public var hasData: Bool
    public var status: Status
}

public extension GameEngine {
    func tradeFamily(_ tradeID: String) -> TradeGauge.Family {
        TradeGauge.Family(rawValue: data.catalog[tradeID]?.family ?? "") ?? .svc
    }

    func tradeGauge(companyID: Int) -> TradeGauge? {
        guard let co = state.company(companyID) else { return nil }
        let family = tradeFamily(co.type)
        let shelf = co.value("shelf")
        let want = co.value("lastExp").double
        let has = family == .retail && !shelf.isNull
        let raw = has && want > 0 ? shelf.double / want : 0
        let fraction = raw.isFinite ? min(1, max(0, raw)) : 0
        return TradeGauge(family: family, label: family == .retail ? "Shelves full" : "", fraction: fraction,
                          centre: has ? "\(Int((fraction * 100).rounded()))%" : "\u{2013}",
                          caption: has ? "until the next delivery" : "after the first day", hasData: has, status: .open)
    }
}
