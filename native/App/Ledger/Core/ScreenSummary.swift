import Countries
import GameCore
import Simulation
import Businesses

protocol ScreenSummary: Equatable, Sendable {}

extension GameStore {
    func summary<S: ScreenSummary>(_ key: String, stamp: String = "", live: Bool = true, _ build: (GameEngine) -> S) -> S? {
        if !live, let raw = keptSummaries[key], let held = raw as? S { return held }
        let made: S? = memo("summary.\(key).\(stamp)", build)
        if let made { keep(made, key: key, stamp: stamp) }
        return made
    }

    func refreshedSummary<S: ScreenSummary>(_ key: String, stamp: String = "", live: Bool = true, _ build: @escaping @Sendable (GameEngine) -> S) -> S? {
        _ = preparedSummaries
        guard let raw = keptSummaries[key], let held = raw as? S else { return summary(key, stamp: stamp, live: live, build) }
        if live { prepare(key, stamp: stamp, build) }
        return held
    }

    func laterSummary<S: ScreenSummary>(_ key: String, stamp: String = "", live: Bool = true, _ build: @escaping @Sendable (GameEngine) -> S) -> S? {
        _ = preparedSummaries
        guard let raw = keptSummaries[key], let held = raw as? S else {
            prepare(key, stamp: stamp, build)
            return nil
        }
        if live { prepare(key, stamp: stamp, build) }
        return held
    }

    func readySummary<S: ScreenSummary>(_ key: String, stamp: String = "", _ build: @escaping @Sendable (GameEngine) -> S) async -> S? {
        prepare(key, stamp: stamp, build)
        while keptSummaries[key] == nil && preparing[key] != nil && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        return keptSummaries[key] as? S
    }

    func prepare<S: ScreenSummary>(_ key: String, stamp: String = "", _ build: @escaping @Sendable (GameEngine) -> S) {
        guard let e = engine else { return }
        let wanted: String = "\(revision).\(stamp)"
        guard keptStamps[key] != wanted, preparing[key] != wanted else { return }
        preparing[key] = wanted
        let game: Int = preparingGame
        Task { @MainActor [weak self] in
            let made: S = await Task.detached(priority: .userInitiated) { build(e) }.value
            guard let self, self.preparingGame == game else { return }
            if self.preparing[key] == wanted {
                self.keep(made, key: key, stamp: stamp)
                if wanted == "\(self.revision).\(stamp)" { self.seedMemo("summary.\(key).\(stamp)", made) }
            } else if self.keptSummaries[key] == nil {
                self.keptSummaries[key] = made
            }
            self.preparedSummaries &+= 1
        }
    }

    private func keep<S: ScreenSummary>(_ made: S, key: String, stamp: String) {
        keptSummaries[key] = made
        keptStamps[key] = "\(revision).\(stamp)"
        preparing[key] = nil
    }

    var keptSummaryCount: Int { keptSummaries.count }
}

extension GameStore {
    static let companiesPrepared = 6

    func prepareCompanyScreens() {
        guard let e = engine else { return }
        let live: [Company] = e.state.companies.filter { $0.status.isLive }
        for company in live.prefix(Self.companiesPrepared) {
            let id: Int = company.id
            prepare("company.\(id)") { (held: GameEngine) -> CompanyPageSummary in CompanyPageSummary.make(held, companyID: id) }
            prepare("coDashboard\(id)") { (held: GameEngine) -> CompanyDashboardSummary in CompanyDashboardSummary.make(held, companyID: id) }
        }
        Task.detached(priority: .utility) {
            for company in live { e.warmCityTown(countryCode: company.countryCode, cityID: company.cityID) }
        }
    }
}

extension Optional: ScreenSummary where Wrapped: ScreenSummary {}

extension Currency: @retroactive Equatable {
    public static func == (a: Currency, b: Currency) -> Bool { a.country == b.country && a.rate == b.rate }
}
