import Countries
import Simulation

protocol ScreenSummary: Equatable, Sendable {}

extension GameStore {
    func summary<S: ScreenSummary>(_ key: String, live: Bool = true, _ build: (GameEngine) -> S) -> S? {
        if !live, let raw = keptSummaries[key], let held = raw as? S { return held }
        let made: S? = memo("summary." + key, build)
        if let made { keptSummaries[key] = made }
        return made
    }
}

extension Optional: ScreenSummary where Wrapped: ScreenSummary {}

extension Currency: @retroactive Equatable {
    public static func == (a: Currency, b: Currency) -> Bool { a.country == b.country && a.rate == b.rate }
}
