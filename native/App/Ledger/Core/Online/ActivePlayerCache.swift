import Foundation
import Businesses

enum ActivePlayerCache {
    private static let key = "ledger.activePlayers.v1"

    static func apply(_ fresh: [String: Int]?) {
        guard let fresh, !fresh.isEmpty else {
            restore()
            return
        }
        if let data = try? JSONEncoder().encode(fresh) { UserDefaults.standard.set(data, forKey: key) }
        PlayerDemand.provider = ActivePlayerCounts(counts: fresh)
    }

    static func restore() {
        guard PlayerDemand.provider == nil,
              let data = UserDefaults.standard.data(forKey: key),
              let saved = try? JSONDecoder().decode([String: Int].self, from: data), !saved.isEmpty else { return }
        PlayerDemand.provider = ActivePlayerCounts(counts: saved)
    }
}
