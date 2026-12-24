import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct MarketingSummary {
    struct Row: Identifiable {
        var id: String
        var name: String
        var note: String
        var value: Double
        var lower: Double?
        var higher: Double?
        var first: Double
        var reason: String?
        var effect: String?
        var gain: Bool
        var reach: Double
    }

    var currency: Currency
    var total: Double
    var active: Int
    var rows: [Row]

    static func make(_ e: GameEngine, _ co: Company, companyID: Int) -> MarketingSummary {
        let cur: Currency = e.currency(for: co)
        let mkt: JSONValue = co.value("mkt")
        let channels: [MarketingChannel] = e.marketingChannels(companyID: companyID)
        let values: [Double] = channels.map { (ch: MarketingChannel) -> Double in
            let r: JSONValue = mkt[ch.id]
            return r.isNull ? 0 : r["b"].double
        }
        let estimates: [Marketing.Estimate?] = zip(channels, values).map { (ch: MarketingChannel, v: Double) -> Marketing.Estimate? in
            v > 0 ? Marketing.estimate(co, channel: ch.id, weeklyBudget: v, state: e.state, data: e.data, tables: e.marketing) : nil
        }
        let best: Double = max(0.0001, estimates.compactMap { (x: Marketing.Estimate?) -> Double? in x?.demandLift }.max() ?? 0)
        let rows: [Row] = channels.enumerated().map { (n: Int, ch: MarketingChannel) -> Row in
            let value: Double = values[n]
            let levels: [Double] = ch.budgets(in: cur).filter { $0 > 0 }.sorted()
            let plan: CampaignPlan? = e.campaignPlan(companyID: companyID, channel: ch.id, weeklyBudget: 1, weeks: nil)
            let blockedText: String? = plan?.blocked.map { $0.prefix(1).uppercased() + $0.dropFirst() + "." }
            let reason: String? = blockedText
            var effect: String?
            var gain = true
            if let est = estimates[n] {
                let customers: String = est.demandLift > 1
                    ? "\u{2248} " + Figures.percentChange(1, decimals: 0) + " customers or more"
                    : "\u{2248} " + Figures.percentChange(est.demandLift, decimals: 0) + " customers"
                if est.atCapacity {
                    effect = customers + " \u{00B7} no room to serve them"
                    gain = false
                } else {
                    let net: String = (est.netPerWeek >= 0 ? "+" : "\u{2212}") + cur.compact(abs(est.netPerWeek)) + " a week after its cost"
                    let payback: String = est.paybackWeeks.map { $0 > 0 ? " \u{00B7} pays back in \($0.weeksText)" : "" } ?? " \u{00B7} never pays back"
                    effect = customers + " \u{00B7} " + net + payback
                    gain = est.netPerWeek >= 0
                }
            }
            return Row(id: ch.id, name: ch.name, note: ch.note, value: value,
                       lower: levels.last { $0 < value - 0.001 } ?? (value > 0 ? 0 : nil), higher: levels.first { $0 > value + 0.001 },
                       first: levels.first ?? 0, reason: reason, effect: effect, gain: gain,
                       reach: min(1, max(0, (estimates[n]?.demandLift ?? 0) / best)))
        }
        return MarketingSummary(currency: cur, total: values.reduce(0, +), active: values.filter { $0 > 0 }.count, rows: rows)
    }
}

private struct MarketingNote: Identifiable {
    var id: String
    var title: String
    var text: String
}

struct MarketingSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    let companyID: Int
    @State private var pending: PendingAction?
    @State private var note: MarketingNote?

    var body: some View {
        if !store.levelOpen(.marketing) {
            LevelLockCard(feature: .marketing)
        } else if let e = store.engine, let co = e.state.company(companyID) {
            content(store.memo("marketing-\(companyID)") { (engine: GameEngine) -> MarketingSummary in MarketingSummary.make(engine, co, companyID: companyID) }
                    ?? MarketingSummary.make(e, co, companyID: companyID))
                .mbConfirm($pending)
                .mbSheet(item: $note, title: { (n: MarketingNote) -> String in n.title }, detent: .fit) { (n: MarketingNote) in
                    Text(n.text).mbText(.body, color: MB.ink).frame(maxWidth: .infinity, alignment: .leading)
                }
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
        }
    }

    private func content(_ s: MarketingSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            header(s)
            if s.rows.isEmpty {
                MBEmptyState.nothingYet(title: "No marketing channels are open yet")
            } else {
                ForEach(s.rows) { (r: MarketingSummary.Row) in row(r, s) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func header(_ s: MarketingSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            if s.total > 0.5 {
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.xs) {
                    MBRollingFigure(value: s.total, currency: s.currency, role: .bigFigure, kind: .cost)
                    Text("a week").mbText(.caption, color: MB.inkSoft)
                }
            }
            Text(s.active == 0 ? "No campaigns running" : "\(s.active.countText("channel")) running").mbText(.caption, color: MB.inkSoft)
        }
    }

    private static func reachWord(_ reach: Double) -> String {
        if reach < 0.25 { return "Small reach" }
        if reach < 0.55 { return "Fair reach" }
        if reach < 0.85 { return "Wide reach" }
        return "Very wide reach"
    }

    private func row(_ r: MarketingSummary.Row, _ s: MarketingSummary) -> some View {
        let on = Binding<Bool>(get: { r.value > 0 }, set: { (v: Bool) in change(r, to: v ? r.first : 0, s) })
        let level = Binding<Double>(get: { r.value }, set: { (v: Double) in
            if v > r.value, let h = r.higher { change(r, to: h, s) }
            else if v < r.value, let l = r.lower { change(r, to: l, s) }
        })
        let range: ClosedRange<Double> = (r.lower == nil ? r.value : r.value - 1)...(r.higher == nil ? r.value : r.value + 1)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(spacing: MB.Space.s) {
                Text(r.name).mbText(.cardTitle, color: MB.ink).lineLimit(2)
                MBRoundButton(icon: .info, label: "About " + r.name, size: 32) { note = MarketingNote(id: r.id, title: r.name, text: r.note) }
                Spacer(minLength: MB.Space.xs)
                if r.value > 0 {
                    Text(Self.reachWord(r.reach)).mbText(.caption, color: MB.inkSoft)
                }
                MBSwitch(isOn: on, label: r.name).disabled(r.reason != nil)
            }
            if let why = r.reason {
                Text(why).mbText(.caption, color: MB.loss)
            } else if r.value > 0 {
                HStack(spacing: MB.Space.s) {
                    MBStepper(value: level, range: range, label: "Weekly budget for " + r.name)
                    Text("a week").mbText(.caption, color: MB.inkSoft)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
                if let line = r.effect {
                    Text(line).mbText(.caption, color: r.gain ? MB.gain : MB.loss).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .animation(MBMotion.enter, value: r.value > 0)
    }

    private func change(_ r: MarketingSummary.Row, to new: Double, _ s: MarketingSummary) {
        let cur: Currency = s.currency
        let newTotal: Double = s.total - r.value + new
        let weekRevenue: Double = store.engine?.state.company(companyID).map { (co: Company) -> Double in
            max(co.lastWeekRevenue, (co.activityHistory.last?.revenue ?? 0) / 4.33) } ?? 0
        let big: Bool = new > r.value && ((s.total > 0 && newTotal > s.total * 2) || (weekRevenue > 0 && newTotal > weekRevenue * 0.25))
        if big {
            pending = PendingAction(title: "Spend \(cur.amount(newTotal)) a week on marketing?",
                                    message: "\(r.name) at \(cur.amount(new)) a week: \(cur.amount(newTotal - s.total)) a week more than now, from your account.",
                                    button: "Spend it", alwaysAsk: true, tone: .warning, icon: "megaphone") { commit(r, new, cur: cur) }
        } else {
            commit(r, new, cur: cur)
        }
    }

    private func commit(_ r: MarketingSummary.Row, _ budget: Double, cur: Currency) {
        let id: Int = companyID
        let channel: String = r.id
        let res = store.act { $0.setCampaign(companyID: id, channel: channel, weeklyBudget: budget, weeks: nil) }
        if case .refused(let why)? = res {
            MBHaptics.play(.refuse)
            store.show(why.prefix(1).uppercased() + why.dropFirst(), tone: "warn")
            return
        }
        guard res != nil else { return }
        store.show(budget > 0 ? r.name + " at " + cur.amount(budget) + " a week" : r.name + " stopped")
    }
}
