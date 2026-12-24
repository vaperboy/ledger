import CoreGraphics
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

struct HomeDrag: Equatable, Sendable {
    let part: HomePart
    private(set) var translation: CGFloat = 0
    private(set) var passed: CGFloat = 0

    var offset: CGFloat { translation - passed }

    mutating func move(to translation: CGFloat, in layout: inout HomeLayout, heights: [HomePart: CGFloat], spacing: CGFloat) {
        self.translation = translation
        for _ in 0..<layout.order.count {
            guard let i = layout.order.firstIndex(of: part) else { return }
            if i + 1 < layout.order.count, let below = heights[layout.order[i + 1]], offset > (below + spacing) / 2 {
                layout.move(part, by: 1)
                passed += below + spacing
            } else if i > 0, let above = heights[layout.order[i - 1]], offset < -(above + spacing) / 2 {
                layout.move(part, by: -1)
                passed -= above + spacing
            } else {
                return
            }
        }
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
