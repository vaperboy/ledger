import SwiftUI
import Observation
import Countries
import GameCore
import Simulation

extension DayDrop {
    var isOffer: Bool { if case .offer = self { return true } else { return false } }
}

struct DayResultBrief {
    var key: String
    var day: Int
    var dateText: String
    var customers: Int
    var profit: Double
    var currency: Currency
    var effect: DayEffect?
    var drops: [DayDrop]
    var mood: MBManagerMood = .happy

    static func today(_ e: GameEngine) -> DayResultBrief? {
        guard e.state.week > 0 || e.state.day > 0 else { return nil }
        let cashHistory: [Double] = e.dayHistory.cash
        let net: Double = e.dayResult?.profit ?? (cashHistory.count < 2 ? 0 : cashHistory[cashHistory.count - 1] - cashHistory[cashHistory.count - 2])
        return DayResultBrief(key: key(e), day: shownDay(e), dateText: playedDate(e), customers: e.dailyDigest(fresh: []).sales, profit: net, currency: e.homeCurrency,
                              effect: e.dayResult?.effects.first, drops: [],
                              mood: MBManagerMood.forDay(net: net, average: averageDay(e), cashLow: false, bestDay: false))
    }

    static func key(_ e: GameEngine) -> String { GameStore.saveID(e.state) + ".\(e.state.week).\(e.state.day)" }

    static func shownDay(_ e: GameEngine) -> Int { e.state.day == 0 ? 7 : e.state.day }

    static func playedDate(_ e: GameEngine) -> String {
        let d = GameCalendar.date(week: e.state.week, dayOffset: e.state.day - 1)
        return "\(d.day) \(GameCalendar.monthNames[d.month])"
    }

    private static func averageDay(_ e: GameEngine) -> Double {
        let nw: [Double] = e.dayHistory.netWorth
        let diffs: [Double] = nw.count < 2 ? [] : Array(zip(nw.dropFirst(), nw).map { $0 - $1 }.suffix(7))
        return diffs.isEmpty ? 0 : diffs.reduce(0, +) / Double(diffs.count)
    }

    var headline: String {
        if let effect { return effect.move }
        switch mood {
        case .worried: return profit < 0 ? "A rough day." : "Cash is running low."
        case .celebrating: return "A great day."
        case .happy: return "A steady day."
        }
    }
}

@MainActor @Observable
final class DayResultPlayer {
    enum Stage: Int, Comparable {
        case idle, waiting, counting, effect, drop

        static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }
    }

    private(set) var stage: Stage = .idle
    private(set) var day = 0
    private(set) var dateText = ""
    private(set) var customers = 0
    private(set) var profit: Double = 0
    private(set) var currency: Currency?
    private(set) var hasFigures = false
    private(set) var effect: DayEffect?
    private(set) var drop: DayDrop?
    private(set) var climb: BoxRarity?
    private(set) var burst = false
    private(set) var mood: MBManagerMood = .happy
    private(set) var headline = ""
    @ObservationIgnored private var key = ""

    var isActive: Bool { stage != .idle }
    var hasResult: Bool { hasFigures || isActive }
    var showsEffect: Bool { stage == .idle || stage >= .effect }

    func settle(on e: GameEngine) {
        guard stage == .idle, key != DayResultBrief.key(e) else { return }
        guard let b = DayResultBrief.today(e) else {
            key = DayResultBrief.key(e)
            hasFigures = false
            effect = nil
            headline = ""
            return
        }
        show(b)
    }

    func begin() {
        clearDrop()
        stage = .waiting
    }

    func skip() {
        guard stage != .idle else { return }
        close()
    }

    func close() {
        withAnimation(MBMotion.exit) {
            stage = .idle
            clearDrop()
        }
    }

    private func show(_ b: DayResultBrief) {
        key = b.key
        day = b.day
        dateText = b.dateText
        customers = b.customers
        profit = b.profit
        currency = b.currency
        hasFigures = true
        effect = b.effect
        mood = b.mood
        headline = b.headline
    }

    private func clearDrop() {
        drop = nil
        climb = nil
        burst = false
    }
}
