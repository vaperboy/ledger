import Foundation
import Simulation

@MainActor
enum CabinetSeen {
    private static let key = "ledger.cabinet.seen"

    private static func stored() -> Set<String>? {
        UserDefaults.standard.stringArray(forKey: key).map { Set($0) }
    }

    private static func seen(_ cabinet: Cabinet) -> Set<String> {
        if let known = stored() { return known }
        let all: Set<String> = Set(cabinet.items.map { $0.id })
        UserDefaults.standard.set(Array(all), forKey: key)
        return all
    }

    static func isNew(_ id: String) -> Bool {
        guard let known = stored() else { return false }
        return !known.contains(id)
    }

    static func newCount(_ cabinet: Cabinet) -> Int {
        let known: Set<String> = seen(cabinet)
        return cabinet.items.filter { !known.contains($0.id) }.count
    }

    static func markSeen(_ ids: [String]) {
        var known: Set<String> = stored() ?? []
        known.formUnion(ids)
        UserDefaults.standard.set(Array(known), forKey: key)
    }
}
