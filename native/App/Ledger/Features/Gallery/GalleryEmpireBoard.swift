#if DEBUG
import SwiftUI

@MainActor enum GalleryEmpireBoard {
    private static func entry(_ id: String, _ title: String, _ note: String) -> GalleryEntry {
        GalleryEntry(id: "gallery-empire-" + id, title: title, note: note, changesGame: false,
                     run: { s, _ in s.selectTab(.group); s.push(.galleryEmpire(id)) })
    }

    static var entries: [GalleryEntry] {
        [
            entry("board-vote", "Board vote (sample)", "Five seats, carried at the third"),
            entry("board-rejected", "Board vote rejected (sample)", "Five seats, short of the line"),
            entry("board-dividend", "Dividend split (sample)", "A payout lands seat by seat")
        ]
    }

    @ViewBuilder static func sample(_ id: String) -> some View {
        switch id {
        case "board-rejected": GalleryBoardVoteSample(flags: [true, false, false, false, true], dividend: false)
        case "board-dividend": GalleryBoardVoteSample(flags: [], dividend: true)
        default: GalleryBoardVoteSample(flags: [true, false, true, true, false], dividend: false)
        }
    }
}

private struct GalleryBoardVoteSample: View {
    var flags: [Bool]
    var dividend: Bool

    @Namespace private var ns
    @Environment(\.mbMotion) private var motion
    @State private var summary = GalleryBoardVoteSample.base

    private static let total: Double = 20_000

    private static let base: MBBoardTableSummary = {
        let rows: [(String, String, Double, Bool)] = [
            ("you", "You", 40, true), ("northgate", "Northgate Capital", 25, false), ("dana", "Dana Reyes", 15, false),
            ("ivo", "Ivo Marsh", 12, false), ("ana", "Ana Ruiz", 8, false)
        ]
        let seats: [MBBoardSeat] = rows.map { (r: (String, String, Double, Bool)) -> MBBoardSeat in
            MBBoardSeat(id: r.0, name: r.1, title: r.3 ? "You" : "Co-owner", percent: r.2, face: nil, isYou: r.3, isChair: false, isOpen: false, vote: .none, mood: nil)
        }
        return MBBoardTableSummary(seats: seats, yesPercent: 0, showsTally: false, seal: nil, dividend: nil, spoken: "Board of five owners")
    }()

    var body: some View {
        MBScroll {
            VStack(spacing: MB.Space.xl) {
                MBBoardTable(summary: summary, namespace: ns)
                    .mbCard()
                Button("Play") { play() }
                    .buttonStyle(MBSecondaryButtonStyle(size: .small))
                    .accessibilityIdentifier("gallery-empire-play")
            }
        }
        .mbScreen(title: dividend ? "Dividend split" : "Board vote", showsBack: true)
    }

    private func play() {
        var fresh = Self.base
        if dividend {
            summary = fresh
            var shares: [String: Double] = [:]
            for s in fresh.seats { shares[s.id] = Self.total * s.percent / 100 }
            fresh.dividend = MBDividendSplit(total: Self.total, currencyCode: "GBP", shares: shares, week: 1)
            let shown = fresh
            DispatchQueue.main.async { summary = shown }
            return
        }
        let order: [String] = MBBoardTable.resolveOrder(fresh.seats)
        var yes: Double = 0
        var crossedAt: Int?
        var steps: [(id: String, yes: Bool, total: Double, crossing: Bool)] = []
        for (k, id) in order.enumerated() where flags.indices.contains(k) {
            let percent: Double = fresh.seats.first { $0.id == id }?.percent ?? 0
            if flags[k] { yes += percent }
            let crossing: Bool = crossedAt == nil && yes > 50
            if crossing { crossedAt = k }
            steps.append((id, flags[k], yes, crossing))
        }
        fresh.showsTally = true
        summary = fresh
        let finalYes: Double = yes
        let carried: Bool = crossedAt != nil
        let list = steps
        if motion.reduceMotion {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                withAnimation(MBMotion.fade) {
                    for step in list { setVote(step.id, step.yes) }
                    summary.yesPercent = finalYes
                    summary.seal = carried ? "Carried" : "Rejected"
                }
                finish(carried: carried)
            }
            return
        }
        let pace: Double = TestHooks.shared.slow
        for (k, step) in list.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + (0.3 + Double(k) * MBBoardTable.seatStep) * pace) {
                withAnimation(MBMotion.gauge) {
                    setVote(step.id, step.yes)
                    summary.yesPercent = step.total
                    if step.crossing { summary.seal = "Carried" }
                }
                if step.crossing {
                    MBHaptics.play(.sealThud)
                    MBSound.play(.stamp)
                } else {
                    MBHaptics.play(.tick)
                }
            }
        }
        if !carried {
            DispatchQueue.main.asyncAfter(deadline: .now() + (0.3 + Double(list.count) * MBBoardTable.seatStep + MBBoardTable.sealDelay) * pace) {
                withAnimation(MBMotion.fade) { summary.seal = "Rejected" }
                finish(carried: false)
            }
        }
    }

    private func finish(carried: Bool) {
        if carried {
            MBHaptics.play(.sealThud)
            MBSound.play(.stamp)
        } else {
            MBHaptics.play(.outcomeBad)
            MBSound.play(.outcomeBad)
        }
    }

    private func setVote(_ id: String, _ yes: Bool) {
        guard let n = summary.seats.firstIndex(where: { $0.id == id }) else { return }
        summary.seats[n].vote = yes ? .yes : .no
    }
}
#endif
