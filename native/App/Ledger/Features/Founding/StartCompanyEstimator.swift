import SwiftUI
import GameCore
import Finance
import Simulation

@MainActor @Observable final class StartEstimator {
    @ObservationIgnored private(set) var done: [String: StartEstimate] = [:]
    private(set) var shown = ""
    @ObservationIgnored private var running: [String: Task<StartEstimate?, Never>] = [:]
    @ObservationIgnored private var lane: Task<Void, Never>?
    @ObservationIgnored private var warmedKey = ""
    @ObservationIgnored private var chosen = ""
    @ObservationIgnored private var finished = false

    nonisolated static func key(_ e: GameEngine, _ tradeID: String, _ cityID: String) -> String {
        StartWarm.key(week: e.state.week, tradeID: tradeID, cityID: cityID)
    }

    func cached(_ e: GameEngine, _ tradeID: String, _ cityID: String) -> StartEstimate? {
        done[Self.key(e, tradeID, cityID)]
    }

    func estimate(_ e: GameEngine, tradeID: String, cityID: String) async -> StartEstimate? {
        let k = Self.key(e, tradeID, cityID)
        if let v = done[k] { return v }
        if let t = running[k] { return await t.value }
        let desk = StartTrialDesk(e)
        let t = Task<StartEstimate?, Never> {
            let est = await Task.detached(priority: .utility) { desk.estimate(tradeID: tradeID, cityID: cityID) }.value
            if let est {
                self.done[k] = est
                self.publish(e, cityID: cityID)
            }
            return est
        }
        running[k] = t
        let v = await t.value
        running[k] = nil
        return v
    }

    private func publish(_ e: GameEngine, cityID: String) {
        let suffix = "|\(cityID)|\(e.state.week)"
        let here: [StartEstimate] = done.filter { $0.key.hasSuffix(suffix) }.map { $0.value }
        let next = StartWarm.visible(here, chosen: chosen, finished: finished)
        if next != shown { shown = next }
    }

    func cancelWarm() {
        lane?.cancel()
        lane = nil
        warmedKey = ""
    }

    func warm(_ e: GameEngine, cityID: String, chosen tradeID: String) {
        let k = "\(cityID)|\(e.state.week)|\(tradeID)"
        if k == warmedKey { return }
        warmedKey = k
        chosen = tradeID
        finished = false
        lane?.cancel()
        publish(e, cityID: cityID)
        let desk = StartTrialDesk(e)
        lane = Task { [weak self] in
            let queue: [String] = await Task.detached(priority: .utility) { desk.queue(cityID: cityID, chosen: tradeID) }.value
            var computed: [StartEstimate] = []
            for id in queue {
                if Task.isCancelled { return }
                if id != tradeID && StartWarm.isSettled(computed) { break }
                guard let self else { return }
                if let est = await self.estimate(e, tradeID: id, cityID: cityID) { computed.append(est) }
            }
            if Task.isCancelled { return }
            guard let self else { return }
            self.finished = true
            self.publish(e, cityID: cityID)
        }
    }
}

enum StartText {
    static let longestWeeks = 260

    static func weeks(_ low: Int?, _ high: Int?) -> String {
        guard let low, let high else { return "not reached if left alone" }
        if low > longestWeeks { return "over 5 years" }
        if high > longestWeeks { return "\(low) weeks to over 5 years" }
        return low == high ? "about \(high) weeks" : "\(low) to \(high) weeks"
    }

    static func payback(_ est: StartEstimate) -> String {
        let base = weeks(est.paybackLow, est.paybackHigh)
        return est.someNeverPayBack && est.paybackLow != nil ? base + ", or never if left alone" : base
    }
}

enum FoundingRefresh {
    static func key(draft: NewCompanyDraft, cash: Double, shown: String) -> String {
        "\(draft.tradeID)|\(draft.cityID)|\(String(describing: draft.pick))|\(draft.choices)|\(Int(cash))|\(shown)"
    }
}
