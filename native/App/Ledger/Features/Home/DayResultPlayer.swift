import SwiftUI
import Observation
import Countries
import Simulation

struct DayResultBrief {
    var customers: Int
    var profit: Double
    var currency: Currency
    var effect: DayEffect?
    var drops: [DayDrop]
    var mood: MBManagerMood = .happy

    static func make(_ r: DayResult) -> DayResultBrief {
        let net: Double = r.loop?.profit ?? (r.daily.moneyIn - r.daily.moneyOut)
        let nw: [Double] = r.engine.dayHistory.netWorth
        let diffs: [Double] = nw.count < 2 ? [] : Array(zip(nw.dropFirst(), nw).map { $0 - $1 }.suffix(7))
        let average: Double = diffs.isEmpty ? 0 : diffs.reduce(0, +) / Double(diffs.count)
        return DayResultBrief(customers: r.daily.sales, profit: net, currency: r.engine.homeCurrency, effect: r.loop?.effects.first,
                              drops: r.loop?.drops ?? [],
                              mood: MBManagerMood.forDay(net: net, average: average, cashLow: r.turnedTight, bestDay: r.daily.bestDayOfWeek))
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
    private(set) var customers = 0
    private(set) var profit: Double = 0
    private(set) var currency: Currency?
    private(set) var effect: DayEffect?
    private(set) var drop: DayDrop?
    private(set) var climb: BoxRarity?
    private(set) var burst = false
    private(set) var mood: MBManagerMood = .happy
    private(set) var headline = ""
    @ObservationIgnored private var script: Task<Void, Never>?
    @ObservationIgnored private var brief: DayResultBrief?

    var isActive: Bool { stage != .idle }

    var offer: DayOffer? {
        guard stage == .drop, case .offer(let o)? = drop else { return nil }
        return o
    }

    func begin(day: Int) {
        script?.cancel()
        reset()
        self.day = day
        stage = .waiting
    }

    func play(_ b: DayResultBrief, reduced: Bool) async {
        brief = b
        currency = b.currency
        mood = b.mood
        headline = b.headline
        let task: Task<Void, Never> = Task { @MainActor [weak self] in
            guard let self else { return }
            await self.run(b, reduced: reduced)
        }
        script = task
        await task.value
    }

    func skip() {
        guard stage != .idle, let b = brief else { return }
        script?.cancel()
        script = nil
        customers = b.customers
        profit = b.profit
        effect = b.effect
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
        withAnimation(MBMotion.exit) { reset() }
    }

    private func reset() {
        stage = .idle
        customers = 0
        profit = 0
        effect = nil
        drop = nil
        climb = nil
        burst = false
        brief = nil
        mood = .happy
        headline = ""
    }

    private func pause(_ seconds: Double) async -> Bool {
        await MBMotion.sleep(seconds)
        return !Task.isCancelled
    }

    private func run(_ b: DayResultBrief, reduced: Bool) async {
        let started: Date = Date()
        withAnimation(MBMotion.enter) { stage = .counting }
        customers = b.customers
        profit = b.profit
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
