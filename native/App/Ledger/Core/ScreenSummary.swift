import Countries
import Simulation

protocol ScreenSummary: Equatable, Sendable {}

extension GameStore {
    func summary<S: ScreenSummary>(_ key: String, _ build: (GameEngine) -> S) -> S? {
        memo("summary." + key, build)
    }
}

extension Optional: ScreenSummary where Wrapped: ScreenSummary {}

extension Currency: @retroactive Equatable {
    public static func == (a: Currency, b: Currency) -> Bool { a.country == b.country && a.rate == b.rate }
}
