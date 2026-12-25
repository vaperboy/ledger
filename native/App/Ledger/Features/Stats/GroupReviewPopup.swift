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
    @State private var picking = false

    private var f: QuarterFigures { offer.figures }
    private var p: QuarterFigures? { offer.previous }

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if picking { choose } else { results }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheetFooter {
            if picking {
                Button(Self.setWords(picked.count)) { set() }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .opacity(picked.isEmpty ? 0.45 : 1)
                    .accessibilityIdentifier("review-set")
                Button("Not this quarter") { store.skipGroupReview() }
                    .buttonStyle(MBQuietButtonStyle())
                    .accessibilityIdentifier("review-skip")
            } else {
                Button("Pick new targets") { withAnimation(MBMotion.enter) { picking = true } }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .accessibilityIdentifier("review-pick")
            }
            Button("Later") { store.deferGroupReview() }
                .buttonStyle(MBQuietButtonStyle())
                .accessibilityIdentifier("review-later")
        }
        .task { await reveal() }
    }

    static func setWords(_ count: Int) -> String {
        count == 1 ? "Set 1 target" : (count == 0 ? "Set targets" : "Set \(count) targets")
    }

    static func headline(sales: Double, salesBefore: Double?, profit: Double, profitBefore: Double?) -> String {
        if profit < 0 { return "A hard quarter: you lost money." }
        guard let salesBefore, let profitBefore else { return "Your first quarter is in." }
        if sales >= salesBefore && profit >= profitBefore { return "A good quarter: you sold more and kept more." }
        if sales >= salesBefore { return "You sold more but kept less." }
        return profit >= profitBefore ? "You sold less but kept more." : "A weaker quarter: you sold less and kept less."
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text("Quarterly review, " + offer.label).mbText(.overline, color: MB.inkSoft)
                Text(Self.headline(sales: f.sales, salesBefore: p?.sales, profit: f.profit, profitBefore: p?.profit))
                    .mbText(.momentTitle, color: MB.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(store.compact(f.profit)).mbText(.displayFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.5)
                HStack(spacing: MB.Space.s) {
                    Text("profit after tax").mbText(.caption, color: MB.inkSoft)
                    if let pill = move(f.profit, p?.profit) { pill }
                }
            }
            if let g = offer.graded { lastTargets(g) }
            quarter
        }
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
            MBRowStack {
                row("Sales", store.compact(f.sales), move(f.sales, p?.sales))
                if let share = f.costShare {
                    row("Costs for every 100 of sales", "\(Int((share * 100).rounded()))", move(share, p?.costShare, lowerIsBetter: true))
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
            HStack(spacing: MB.Space.s) {
                Button {
                    MBHaptics.play(.tick)
                    withAnimation(MBMotion.enter) { picking = false }
                } label: {
                    MBIconView(.back, size: MB.Icon.m, color: MB.ink)
                        .frame(width: MB.Space.touch, height: MB.Space.touch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MBScalePressStyle(scale: 0.94))
                .accessibilityLabel("Back")
                .accessibilityIdentifier("review-back")
                VStack(alignment: .leading, spacing: 0) {
                    Text("New targets").mbText(.screenTitle)
                    Text(offer.nextLabel).mbText(.caption, color: MB.inkSoft)
                }
            }
            Text("Pick one or two targets").mbText(.momentTitle, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            Text("You see how you did when the quarter closes.").mbText(.caption, color: MB.inkSoft)
            ForEach(offer.options) { (t: ReviewTarget) in target(t) }
        }
    }

    private func target(_ t: ReviewTarget) -> some View {
        let on: Bool = picked.contains(t.kind)
        return Button {
            toggle(t.kind)
        } label: {
            HStack(alignment: .top, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(t.title).mbText(.name, color: MB.ink)
                    Text("Now: " + t.nowText).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                    Text(t.goalText).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text(t.stretchText).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: MB.Space.s)
                Circle().strokeBorder(on ? MB.gain : MB.inkFaint, lineWidth: 2)
                    .overlay { if on { MBIconView(.check, size: MB.Icon.s, color: MB.gain) } }
                    .frame(width: 26, height: 26)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(MBInk(MB.well)))
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("review-target-" + t.kind.rawValue)
    }

    private func toggle(_ k: TargetKind) {
        MBHaptics.play(.tick)
        if let i = picked.firstIndex(of: k) { picked.remove(at: i); return }
        picked.append(k)
        if picked.count > 2 { picked.removeFirst() }
    }
}
