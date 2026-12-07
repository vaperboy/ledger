import SwiftUI
import Observation
import Countries
import GameCore
import Simulation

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

    static func make(_ r: DayResult) -> DayResultBrief {
        let net: Double = r.loop?.profit ?? (r.daily.moneyIn - r.daily.moneyOut)
        return DayResultBrief(key: key(r.engine), day: shownDay(r.engine), dateText: playedDate(r.engine), customers: r.daily.sales, profit: net, currency: r.engine.homeCurrency,
                              effect: r.loop?.effects.first, drops: r.loop?.drops ?? [],
                              mood: MBManagerMood.forDay(net: net, average: averageDay(r.engine), cashLow: r.turnedTight, bestDay: r.daily.bestDayOfWeek))
    }

    static func today(_ e: GameEngine) -> DayResultBrief? {
        guard e.state.week > 0 || e.state.day > 0 else { return nil }
        let cashHistory: [Double] = e.dayHistory.cash
        let net: Double = e.dayResult?.profit ?? (cashHistory.count < 2 ? 0 : cashHistory[cashHistory.count - 1] - cashHistory[cashHistory.count - 2])
        return DayResultBrief(key: key(e), day: shownDay(e), dateText: playedDate(e), customers: e.dailyDigest(fresh: []).sales, profit: net, currency: e.homeCurrency,
                              effect: e.dayResult?.effects.first, drops: [],
                              mood: MBManagerMood.forDay(net: net, average: averageDay(e), cashLow: false, bestDay: false))
    }

    static func key(_ e: GameEngine) -> String { GameStore.saveID(e.state) + ".\(e.state.week).\(e.state.day)" }

    private static func shownDay(_ e: GameEngine) -> Int { e.state.day == 0 ? 7 : e.state.day }

    private static func playedDate(_ e: GameEngine) -> String {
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

    var offerDrop: DayDrop? {
        drops.first { (d: DayDrop) -> Bool in if case .offer = d { return true } else { return false } }
    }
}

enum DayResultTiming {
    static let total: Double = 3
    static let count: Double = 1.2
    static let tick: Double = 0.15
    static let effect: Double = 0.9
    static let rare: Double = 1.0
    static let gold: Double = 0.8
    static let burst: Double = 0.55
    static let reduced: Double = 0.4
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
    @ObservationIgnored private var script: Task<Void, Never>?
    @ObservationIgnored private var brief: DayResultBrief?
    @ObservationIgnored private var key = ""

    var isActive: Bool { stage != .idle }
    var hasResult: Bool { hasFigures || isActive }
    var showsEffect: Bool { stage == .idle || stage >= .effect }

    var offer: DayOffer? {
        guard stage == .drop, case .offer(let o)? = drop else { return nil }
        return o
    }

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
        script?.cancel()
        clearDrop()
        stage = .waiting
    }

    func play(_ b: DayResultBrief, reduced: Bool) async {
        brief = b
        withAnimation(MBMotion.enter) {
            stage = .counting
            key = b.key
            day = b.day
            dateText = b.dateText
            currency = b.currency
            hasFigures = true
            effect = nil
            mood = b.mood
            headline = b.headline
        }
        customers = b.customers
        profit = b.profit
        let started: Date = Date()
        let task: Task<Void, Never> = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.run(b, reduced: reduced, started: started)
        }
        script = task
        await task.value
    }

    func skip() {
        guard stage != .idle else { return }
        script?.cancel()
        script = nil
        guard let b = brief else {
            close()
            return
        }
        show(b)
        if let e = b.effect { mood = MBManagerMood.forEffect(good: e.good, day: b.mood) }
        if let d = b.offerDrop {
            climb = nil
            burst = false
            drop = d
            stage = .drop
        } else {
            close()
        }
    }

    func close() {
        script?.cancel()
        script = nil
        withAnimation(MBMotion.exit) {
            stage = .idle
            clearDrop()
        }
        brief = nil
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

    private func pause(_ seconds: Double) async -> Bool {
        await MBMotion.sleep(seconds)
        return !Task.isCancelled
    }

    private func run(_ b: DayResultBrief, reduced: Bool, started: Date) async {
        guard !Task.isCancelled else { return }
        if reduced {
            guard await pause(DayResultTiming.reduced) else { return }
        } else {
            let ticks: Int = Int(DayResultTiming.count / DayResultTiming.tick)
            for _ in 0..<ticks {
                MBHaptics.play(.tick)
                guard await pause(DayResultTiming.tick) else { return }
            }
        }
        if let e = b.effect {
            withAnimation(MBMotion.reward) {
                effect = e
                stage = .effect
                mood = MBManagerMood.forEffect(good: e.good, day: mood)
            }
            MBHaptics.play(e.good ? .outcomeGood : .outcomeBad)
            MBSound.play(e.good ? .outcomeGood : .outcomeBad)
            guard await pause(reduced ? DayResultTiming.reduced : DayResultTiming.effect) else { return }
        }
        for d in b.drops {
            withAnimation(MBMotion.reward) {
                climb = nil
                burst = false
                drop = d
                stage = .drop
                if DayResultPlayer.cheers(d) { mood = .celebrating }
            }
            switch d {
            case .box(let kind):
                await reveal(DayDrops.rarity(kind), reduced: reduced)
                guard !Task.isCancelled else { return }
            case .customer:
                MBHaptics.play(.rewardRise)
                MBSound.play(.reward)
                guard await pause(reduced ? DayResultTiming.reduced : DayResultTiming.rare) else { return }
            case .gold(_, let jackpot):
                MBHaptics.play(.rewardRise)
                MBSound.play(.reward)
                guard await pause(reduced ? DayResultTiming.reduced : jackpot ? DayResultTiming.rare : DayResultTiming.gold) else { return }
            case .offer:
                MBHaptics.play(.cardLand)
                return
            }
        }
        guard await pause(DayResultTiming.total - MBMotion.elapsed(Date(), since: started)) else { return }
        close()
    }

    static func cheers(_ d: DayDrop) -> Bool {
        switch d {
        case .box(let kind): return DayDrops.rarity(kind) > .common
        case .gold(_, let jackpot): return jackpot
        case .customer: return true
        case .offer: return false
        }
    }

    private func reveal(_ rarity: BoxRarity, reduced: Bool) async {
        if !reduced {
            for (i, step) in BoxClimb.steps(to: rarity).enumerated() {
                withAnimation(MBMotion.reward) { climb = step }
                if i > 0 {
                    MBHaptics.play(.step)
                    MBSound.play(.select)
                }
                guard await pause(LootTiming.climbShort) else { return }
            }
        }
        withAnimation(MBMotion.reward) {
            climb = rarity
            burst = true
        }
        MBHaptics.play(.boxBurst(MBRarity(rarity)))
        MBSound.play(.boxBurst)
        _ = await pause(reduced ? DayResultTiming.reduced : DayResultTiming.burst)
    }
}
