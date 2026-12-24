import Foundation

public enum LiveTopic: Hashable, Sendable {
    case auctions, market, exchange, exchangeBook(String), news, world, user(String), city(String)

    public var wire: String {
        switch self {
        case .auctions: return "auctions"
        case .market: return "market"
        case .exchange: return "exchange"
        case .exchangeBook(let id): return "exchange:\(id)"
        case .news: return "news"
        case .world: return "world"
        case .user(let id): return "u:\(id)"
        case .city(let id): return "city:\(id)"
        }
    }
}

public enum LiveScreenKind: Sendable {
    case auctions, marketOrExchange, other, none
}

public struct LiveEnvironment: Equatable, Sendable {
    public var socketUp: Bool
    public var foreground: Bool
    public var lowPower: Bool
    public var constrained: Bool
    public var screen: LiveScreenKind

    public init(socketUp: Bool, foreground: Bool, lowPower: Bool, constrained: Bool, screen: LiveScreenKind) {
        self.socketUp = socketUp
        self.foreground = foreground
        self.lowPower = lowPower
        self.constrained = constrained
        self.screen = screen
    }
}

public enum LiveCadence {
    public static func pollInterval(_ e: LiveEnvironment) -> Double? {
        guard !e.socketUp, e.foreground, e.screen != .none else { return nil }
        var seconds: Double
        switch e.screen {
        case .auctions: seconds = 3
        case .marketOrExchange: seconds = 6
        default: seconds = 15
        }
        if e.lowPower { seconds *= 3 }
        if e.constrained { seconds *= 2 }
        return seconds
    }

    public static func safetyRefetch(_ e: LiveEnvironment) -> Double? {
        guard e.foreground else { return nil }
        let seconds: Double = e.screen == .auctions ? 60 : 120
        return e.lowPower ? seconds * 3 : seconds
    }

    public static func coalesce(lastRefetch: Double, now: Double) -> Bool {
        now - lastRefetch >= 1.5
    }
}

public enum LiveDiff {
    public static func changed<ID: Hashable>(old: [ID: Int], new: [ID: Int], limit: Int = 3) -> [ID] {
        changed(old: old, new: new, order: Array(new.keys), limit: limit)
    }

    public static func changed<ID: Hashable>(old: [ID: Int], new: [ID: Int], order: [ID], limit: Int = 3) -> [ID] {
        var out: [ID] = []
        for id in order {
            guard let hash = new[id], old[id] != hash else { continue }
            out.append(id)
            if out.count >= limit { break }
        }
        return out
    }
}
