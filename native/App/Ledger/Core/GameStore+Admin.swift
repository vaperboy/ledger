import Foundation
import GameCore
import Businesses
import Simulation

enum AdminAccess {
    nonisolated(unsafe) static var isAdmin: Bool = false
    static let feedbackPreview: Bool = {
        let a: [String] = ProcessInfo.processInfo.arguments
        return a.contains("-showcase") && a.contains("-ui-feedback-admin")
    }()
}

extension GameStore {
    func applyAdminLevels(_ admin: Bool) {
        if AdminAccess.isAdmin != admin {
            noteAdmin(admin)
            AdminAccess.isAdmin = admin
        }
        let open: Bool = admin && !StoreSession.shared.viewAsFree
        guard let e = engine, FeatureUnlocks.allOpen(e.state) != open else { return }
        _ = act { (x: inout GameEngine) -> Void in x.update { s, _, _ in FeatureUnlocks.setAllOpen(&s, open) } }
    }

    func syncAdminLevels() {
        guard StoreSession.shared.server != nil else { return }
        applyAdminLevels(StoreSession.shared.isAdmin)
    }

    func adminSetLevel(_ level: Int) {
        let target: Int = min(max(level, 1), LevelCurve.maxLevel)
        _ = act { (x: inout GameEngine) -> Void in
            x.update { s, _, _ in
                var v: JSONValue = s.rest["lvl"] ?? .object([:])
                v["xp"] = .number(Double(LevelCurve.threshold(target)))
                s.rest["lvl"] = v
            }
        }
    }

    func adminResetDailyMissions() {
        let before: GameState? = engine?.state
        defer { if let before { payFirstStepGold(since: before) } }
        _ = act { (x: inout GameEngine) -> Void in
            x.update { s, _, _ in
                guard var root = s.rest[PlayMissions.storeKey] else { return }
                root["d"] = .null
                s.rest[PlayMissions.storeKey] = root
            }
            x.syncMissions()
        }
    }
}
