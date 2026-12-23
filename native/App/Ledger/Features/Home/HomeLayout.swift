import Foundation
import Observation

enum HomePart: String, CaseIterable, Codable, Identifiable, Sendable {
    case shortcuts, profit, businesses, offer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .shortcuts: return "Shortcuts"
        case .profit: return "Profit"
        case .businesses: return "Businesses"
        case .offer: return "Store deal"
        }
    }
}

struct HomeLayout: Equatable, Codable, Sendable {
    var order: [HomePart]
    var hidden: [HomePart]

    static let standard = HomeLayout(order: HomePart.allCases, hidden: [])

    var shown: [HomePart] { order.filter { (p: HomePart) -> Bool in !hidden.contains(p) } }

    var normalised: HomeLayout {
        var seen: [HomePart] = []
        for p in order where !seen.contains(p) { seen.append(p) }
        for p in HomePart.allCases where !seen.contains(p) { seen.append(p) }
        return HomeLayout(order: seen, hidden: HomePart.allCases.filter { (p: HomePart) -> Bool in hidden.contains(p) })
    }

    mutating func move(_ part: HomePart, by step: Int) {
        guard let i = order.firstIndex(of: part) else { return }
        let j: Int = min(max(0, i + step), order.count - 1)
        guard i != j else { return }
        order.remove(at: i)
        order.insert(part, at: j)
    }

    mutating func toggle(_ part: HomePart) {
        if let i = hidden.firstIndex(of: part) {
            hidden.remove(at: i)
        } else {
            hidden.append(part)
        }
        self = normalised
    }
}

@MainActor @Observable
final class HomeLayoutStore {
    static let shared = HomeLayoutStore()
    static let key = "ledger.home.order"

    private(set) var layout: HomeLayout
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let saved: HomeLayout? = defaults.data(forKey: Self.key).flatMap { (d: Data) -> HomeLayout? in try? JSONDecoder().decode(HomeLayout.self, from: d) }
        layout = saved?.normalised ?? .standard
    }

    func save(_ next: HomeLayout) {
        layout = next.normalised
        if let data = try? JSONEncoder().encode(layout) { defaults.set(data, forKey: Self.key) }
    }

    func reset() { save(.standard) }
}
