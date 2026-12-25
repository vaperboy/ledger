import SwiftUI
import GameCore
import Simulation
import Countries

extension GameStore {
    var groupReviewReady: ReviewOffer? {
        guard !isAdvancing, !popupOpen else { return nil }
        return engine?.reviewOffer
    }

    func deferGroupReview() { act { (e: inout GameEngine) -> Bool in e.deferReview(); return true } }

    func setGroupReview(_ kinds: [TargetKind]) {
        let r: ReviewChoice? = act { (e: inout GameEngine) -> ReviewChoice? in e.setReviewTargets(kinds) } ?? nil
        guard let r else { return }
        tell(r.chosen, r.result, tone: "good")
    }

    func skipGroupReview() {
        let next: String = engine?.reviewOffer?.nextLabel ?? "the next quarter"
        act { (e: inout GameEngine) -> Bool in e.skipReview(); return true }
        tell("No targets this quarter", "Nothing is graded. The next review comes when \(next) closes.", tone: "n")
    }
}

extension View {
    func groupReviewPopup(_ store: GameStore) -> some View {
        let offer: ReviewOffer? = store.groupReviewReady
        return modifier(MBPopupModifier(key: "review-" + (offer?.label ?? ""), priority: .report, active: offer != nil,
                                        draw: .drawer(title: "", detent: .page, bleed: false, paper: false),
                                        onClose: { store.deferGroupReview() }, onDismiss: nil,
                                        card: { () -> AnyView in
                                            guard let o = store.groupReviewReady else { return AnyView(EmptyView()) }
                                            return AnyView(GroupReviewSheet(offer: o).environment(store))
                                        }))
    }
}

struct GroupReviewSheet: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    var offer: ReviewOffer
    @State private var picked: [TargetKind] = []
    @State private var graded: Int = 0

    private var f: QuarterFigures { offer.figures }
    private var p: QuarterFigures? { offer.previous }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text("Quarterly review").mbText(.pageTitle, color: MB.ink).accessibilityAddTraits(.isHeader)
                Text(offer.label).mbText(.caption, color: MB.inkSoft)
            }
            quarter
            if let g = offer.graded { lastTargets(g) }
            choose
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetFooter {
            Button("Set targets") { set() }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
                .opacity(picked.isEmpty ? 0.45 : 1)
                .accessibilityIdentifier("review-set")
            Button("Not this quarter") { store.skipGroupReview() }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("review-skip")
            Button("Later") { store.deferGroupReview() }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("review-later")
        }
        .task { await reveal() }
    }

    private func set() {
        guard !picked.isEmpty else {
            store.tell("", "Pick one or two targets", tone: "warn")
            return
        }
        store.setGroupReview(picked)
    }

    private func reveal() async {
        guard let g = offer.graded, !g.targets.isEmpty else { return }
        if reduceMotion {
            withAnimation(MBMotion.fade) { graded = g.targets.count }
            MBHaptics.play(.tick)
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        for i in g.targets.indices {
            if Task.isCancelled { return }
            withAnimation(MBMotion.enter) { graded = i + 1 }
            MBHaptics.play(.tick)
            try? await Task.sleep(for: .milliseconds(220))
        }
    }

    private func move(_ now: Double, _ before: Double?, lowerIsBetter: Bool = false) -> MBPill? {
        guard let b = before, let share = ReportMath.share(now, b), abs(share) >= 0.005 else { return nil }
        let up: Bool = share > 0
        let good: Bool = lowerIsBetter ? !up : up
        let text: String = Figures.percent(abs(share), decimals: 0)
        let spoken: String = (up ? "up " : "down ") + Figures.percent(abs(share), decimals: 1)
        return MBPill(text: text, direction: good ? .up : .down, spoken: spoken)
    }

    private func row(_ title: String, _ value: String, _ pill: MBPill? = nil) -> some View {
        MBRow(title: title, trailing: {
            HStack(spacing: MB.Space.s) {
                if let pill { pill }
                Text(value).mbText(.rowFigure, color: MB.inkBright)
            }
        })
    }

    private var quarter: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Last quarter").mbText(.cardTitle, color: MB.ink)
            MBRowStack {
                row("Sales", store.compact(f.sales), move(f.sales, p?.sales))
                row("Profit after tax", store.compact(f.profit), move(f.profit, p?.profit))
                if let share = f.costShare {
                    row("Costs against sales", Figures.percent(share, decimals: 0), move(share, p?.costShare, lowerIsBetter: true))
                }
                row("Cash in the group", store.compact(f.cashEnd), move(f.cashEnd, p?.cashEnd))
                row("People on the payroll", "\(f.staff)", move(Double(f.staff), p.map { Double($0.staff) }))
                row("What customers think of you", f.opinionMove > 0 ? "Improving" : (f.opinionMove < 0 ? "Slipping" : "Steady"))
                if f.companies >= 2, !f.bestName.isEmpty { row("Best company", f.bestName) }
            }
        }
    }

    private func lastTargets(_ g: QuarterRecord) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your targets for \(g.label)").mbText(.cardTitle, color: MB.ink)
            MBRowStack {
                ForEach(Array(g.targets.enumerated()), id: \.element.id) { (i: Int, t: ReviewTarget) in
                    MBRow(title: t.title, subtitle: t.resultText, trailing: { gradePill(t.grade).opacity(graded > i ? 1 : 0).scaleEffect(graded > i ? 1 : 0.9) })
                }
            }
        }
    }

    private func gradePill(_ grade: ReviewGrade?) -> MBStatusPill {
        switch grade {
        case .beat: return MBStatusPill(text: "Beat", state: .ok)
        case .met: return MBStatusPill(text: "Met", state: .live)
        default: return MBStatusPill(text: "Missed", state: .bad)
        }
    }

    private var choose: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Targets for \(offer.nextLabel)").mbText(.cardTitle, color: MB.ink)
            Text("Pick one or two. They are graded when the quarter closes.").mbText(.caption, color: MB.inkSoft)
            ForEach(offer.options) { (t: ReviewTarget) in
                VStack(alignment: .leading, spacing: MB.Space.xs) {
                    MBChip(title: t.title, isSelected: picked.contains(t.kind), action: { toggle(t.kind) })
                        .accessibilityIdentifier("review-target-" + t.kind.rawValue)
                    Text(t.goalText + ". " + t.stretchText + ". Now: " + t.nowText).mbText(.caption, color: MB.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func toggle(_ k: TargetKind) {
        MBHaptics.play(.tick)
        if let i = picked.firstIndex(of: k) { picked.remove(at: i); return }
        picked.append(k)
        if picked.count > 2 { picked.removeFirst() }
    }
}
