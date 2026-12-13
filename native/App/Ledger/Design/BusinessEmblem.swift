import SwiftUI
import GameCore
import Simulation

struct BusinessColourChoice: Identifiable, Equatable {
    var id: String
    var name: String
    var top: UInt32
    var bottom: UInt32
}

struct BusinessIconChoice: Identifiable, Equatable {
    var id: String
    var symbol: String
}

enum BusinessEmblem {
    private static let names: [(id: String, name: String)] = [
        ("svc", "Teal"), ("venue", "Amber"), ("retail", "Rose"), ("project", "Rust"), ("prod", "Green"),
        ("logi", "Blue"), ("rent", "Violet"), ("fin", "Gold"), ("energy", "Lime"), ("club", "Red"),
    ]

    static let colours: [BusinessColourChoice] = names.compactMap { (n: (id: String, name: String)) -> BusinessColourChoice? in
        EmblemCatalog.families[n.id].map { (f: EmblemCatalog.Family) -> BusinessColourChoice in
            BusinessColourChoice(id: n.id, name: n.name, top: f.top, bottom: f.bottom)
        }
    }

    static let icons: [BusinessIconChoice] = {
        var seen = Set<String>()
        return EmblemCatalog.trades.keys.sorted().compactMap { (id: String) -> BusinessIconChoice? in
            guard let symbol = EmblemCatalog.trades[id]?.0, seen.insert(symbol).inserted else { return nil }
            return BusinessIconChoice(id: id, symbol: symbol)
        }
    }()

    static func spec(tradeID: String, hue: String, mark: String) -> EmblemSpec? {
        guard !hue.isEmpty || !mark.isEmpty else { return nil }
        var spec: EmblemSpec = EmblemCatalog.trade(tradeID) ?? EmblemCatalog.neutral
        if let f = EmblemCatalog.families[hue] {
            spec.top = f.top
            spec.bottom = f.bottom
            spec.ink = f.ink
            spec.motif = f.motif
        }
        if let symbol = EmblemCatalog.trades[mark]?.0 {
            spec.symbol = symbol
            spec.badge = nil
        }
        return spec
    }
}

extension GameEngine {
    func businessMark(_ co: Company) -> EmblemSpec? {
        let style: (theme: String, badge: String) = companyStyle(companyID: co.id)
        return BusinessEmblem.spec(tradeID: co.type, hue: style.theme, mark: style.badge)
    }
}
