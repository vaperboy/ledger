import SwiftUI
import Observation
import Countries
import Simulation

struct DayResultBrief {
    var customers: Int
    var cash: Double
    var currency: Currency
    var effect: DayEffect?
    var drop: DayDrop?

    static func make(_ r: DayResult) -> DayResultBrief {
        DayResultBrief(customers: r.daily.sales, cash: r.daily.moneyIn - r.daily.moneyOut,
                       currency: r.engine.homeCurrency, effect: r.effects.first, drop: r.drops.first)
    }
}

enum DayResultTiming {
    static let count: Double = 0.9
    static let tick: Double = 0.15
    static let effect: Double = 0.7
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
    private(set) var cash: Double = 0
    private(set) var currency: Currency?
    private(set) var effect: DayEffect?
    private(set) var drop: DayDrop?
    private(set) var climb: BoxRarity?
    private(set) var burst = false
    @ObservationIgnored private var script: Task<Void, Never>?
    @ObservationIgnored private var brief: DayResultBrief?

    var isActive: Bool { stage != .idle }

    var offer: (id: String, offer: DayEventOffer)? {
        guard stage == .drop, let drop, case .event(let o) = drop.kind else { return nil }
        return (drop.id, o)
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
        let task = Task { @MainActor [weak self] in await self?.run(b, reduced: reduced) }
        script = task
        await task.value
    }

    func skip() {
        guard stage != .idle, let b = brief else { return }
        script?.cancel()
        script = nil
        customers = b.customers
        cash = b.cash
        effect = b.effect
        if let d = b.drop, case .event = d.kind {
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
        cash = 0
        effect = nil
        drop = nil
        climb = nil
        burst = false
        brief = nil
    }

    private func pause(_ seconds: Double) async -> Bool {
        await MBMotion.sleep(seconds)
        return !Task.isCancelled
    }

    private func run(_ b: DayResultBrief, reduced: Bool) async {
        withAnimation(MBMotion.enter) { stage = .counting }
        customers = b.customers
        cash = b.cash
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
            }
            MBHaptics.play(e.good ? .outcomeGood : .outcomeBad)
            MBSound.play(e.good ? .outcomeGood : .outcomeBad)
            guard await pause(reduced ? DayResultTiming.reduced : DayResultTiming.effect) else { return }
        }
        guard let d = b.drop else {
            close()
            return
        }
        withAnimation(MBMotion.reward) {
            drop = d
            stage = .drop
        }
        switch d.kind {
        case .box(let rarity):
            await reveal(rarity, reduced: reduced)
            guard !Task.isCancelled else { return }
            close()
        case .rareCustomer:
            MBHaptics.play(.rewardRise)
            MBSound.play(.reward)
            guard await pause(reduced ? DayResultTiming.reduced : DayResultTiming.rare) else { return }
            close()
        case .gold:
            MBHaptics.play(.rewardRise)
            MBSound.play(.reward)
            guard await pause(reduced ? DayResultTiming.reduced : DayResultTiming.gold) else { return }
            close()
        case .event:
            MBHaptics.play(.cardLand)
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
