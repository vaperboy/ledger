import Foundation
import GameCore
import Businesses
import Simulation

/// Whether this account is an administrator, as the server last said. Read where the phone grid decides which apps show;
/// the Admin app is hidden for everyone else.
enum AdminAccess {
    nonisolated(unsafe) static var isAdmin: Bool = false
}

// An administrator account plays with every level gate open; the flag lives on the open save.
extension GameStore {
    /// Matches the open save to the account: opens every level gate for an administrator, closes them again otherwise.
    func applyAdminLevels(_ admin: Bool) {
        if AdminAccess.isAdmin != admin {
            objectWillChange.send()
            AdminAccess.isAdmin = admin
        }
        guard let e = engine, FeatureUnlocks.allOpen(e.state) != admin else { return }
        _ = act { (x: inout GameEngine) -> Void in x.update { s, _, _ in FeatureUnlocks.setAllOpen(&s, admin) } }
    }

    /// The same, from the last server answer; nothing changes before the server has answered once.
    func syncAdminLevels() {
        guard StoreSession.shared.server != nil else { return }
        applyAdminLevels(StoreSession.shared.isAdmin)
    }

    /// Admin test tool: puts the open save at the start of a player level (1 to 100).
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

    /// Admin test tool: today's missions are drawn again with no progress and nothing claimed.
    func adminResetDailyMissions() {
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
