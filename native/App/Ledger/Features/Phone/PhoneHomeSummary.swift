import Countries
import GameCore
import Simulation
import Businesses

struct PhoneHomeSummary: ScreenSummary {
    var gates: [PhoneApp: GateVisibility]
    var progress: [PhoneApp: Double]
    var figures: [PhoneApp: String]
    var deskWaiting: Bool

    static func make(_ e: GameEngine) -> PhoneHomeSummary {
        var gates: [PhoneApp: GateVisibility] = [:]
        var progress: [PhoneApp: Double] = [:]
        var figures: [PhoneApp: String] = [:]
        for app in PhoneApp.launcher {
            let gate: GateVisibility = app.launcherState(e)
            gates[app] = gate
            if gate.lockText != nil, let f = app.launcherFeature { progress[app] = LevelGates.progress(f, e.state).fraction }
            if gate == .open { figures[app] = figure(app, e) }
        }
        return PhoneHomeSummary(gates: gates, progress: progress, figures: figures,
                                deskWaiting: e.deskWaiting(realDay: GameStore.calendarDay()))
    }

    static func counted(_ n: Int, _ one: String, _ many: String, none: String) -> String {
        n == 0 ? none : (n == 1 ? "1 " + one : "\(n) " + many)
    }

    private static func figure(_ app: PhoneApp, _ e: GameEngine) -> String {
        let currency: Currency = e.homeCurrency
        switch app {
        case .bank:
            return currency.compact(e.state.accountBalance)
        case .atlas:
            let active: Int = e.state.companies.filter { $0.status.isLive }.reduce(0) { $0 + (e.coverageOverview(companyID: $1.id)?.activeCount ?? 0) }
            return counted(active, "policy", "policies", none: "No cover")
        case .market:
            let value: Double = e.bankAccounts().rows.first { $0.kind == .investments }?.balance ?? 0
            return value > 0 ? currency.compact(value) : "Nothing yet"
        case .luxury:
            return counted(e.luxuryPieces.count, "piece", "pieces", none: "No pieces")
        case .marketplace:
            return counted(e.myMarketListings().count, "listing", "listings", none: "Buy and sell")
        case .airStay:
            return counted(e.rentedPlaces().filter { !$0.atHome }.count, "place", "places", none: "Find a place")
        case .rankings:
            return "World board"
        case .profile:
            return "Level \(e.playerLevel.level)"
        case .settings:
            return "Sound, alerts"
        case .admin:
            return "Controls"
        case .inbox:
            return "All read"
        case .desk:
            return "Notes"
        case .goals:
            return "Progress"
        }
    }
}
