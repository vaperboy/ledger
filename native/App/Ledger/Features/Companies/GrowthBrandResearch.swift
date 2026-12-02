import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct GroupBrandLine: View {
    var engine: GameEngine

    var body: some View {
        let b: BrandValue = engine.groupBrandValue()
        let parts: String = "Reputation: \(BrandWords.level(value: b.reputation, of: 40))\nYears trading: \(BrandWords.level(value: b.yearsTrading, of: 15))\nReach: \(BrandWords.level(value: b.reach, of: 25))\nAwards: \(BrandWords.level(value: b.awards, of: 20))"
        let help: String = "How well people know and trust the group's name. It lifts sale offers and franchise fees, and grows with reputation, years trading, reach and awards.\n" + parts
        return HStack(spacing: MB.Space.s) {
            Text("Brand").mbText(.caption)
            Text(BrandWords.label(score: b.score)).mbText(.caption, color: MB.brass)
            BrandBar(score: b.score)
            MBInfoButton(title: "Brand", text: help)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 28)
    }
}

struct ResearchRow: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @State private var open = false

    var body: some View {
        if let lock = engine.unlockItem("research", companyID: company.id), !lock.unlocked {
            Button { store.show(lock.reason, tone: "n") } label: {
                MBRow(title: "Research", subtitle: lock.reason, leading: { MBIconView(.lock, size: MB.Icon.m, color: MB.inkFaint) }, trailing: { Text("Locked").mbText(.caption, color: MB.inkFaint) })
            }.buttonStyle(MBPressStyle())
                .opacity(0.6)
        } else {
            openRow
        }
    }

    private var openRow: some View {
        let reports: Int = engine.research(companyID: company.id).count
        let waiting: Int = MarketResearch.pending(company).count
        let value: String = waiting > 0 ? "\(waiting) on its way" : (reports > 0 ? "\(reports) delivered" : "Buy a report")
        return Button { open = true } label: {
            MBRow(title: "Research", leading: { MBIconView(.stats, size: MB.Icon.m, color: MB.inkSoft) }, trailing: { Text(value).mbText(.caption, color: waiting > 0 ? MB.gain : MB.inkSoft) })
        }.buttonStyle(MBPressStyle())
            .mbSheet(isPresented: $open) { ResearchSheet(companyID: company.id) }
    }
}

struct ResearchSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var pending: PendingAction?
    @State private var shownDoc: InboxDocument?

    var body: some View {
        if let d = shownDoc {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                InboxDocumentView(doc: d, close: { shownDoc = nil })
                Button("Back to research") { shownDoc = nil }.buttonStyle(MBSecondaryButtonStyle(size: .large))
            }
        } else if let e = store.engine, let co = e.state.company(companyID) {
            content(e, co)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
        }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let cur: Currency = e.currency(for: co)
        let options: [ResearchOption] = e.researchOptions(companyID: companyID)
        let reports: [ResearchReport] = Array(e.research(companyID: companyID).reversed())
        let waiting: [String] = MarketResearch.pending(co).map { (x: (optionID: String, dueWeek: Int)) -> String in x.optionID }
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            ForEach(options) { (o: ResearchOption) -> AnyView in AnyView(optionRow(o, cur, waiting.contains(o.id))) }
            Text("A market advisor halves cost and time.").mbText(.caption, color: MB.inkSoft)
            reportList(reports)
        }
        .mbSheetTitle("Market research")
        .mbConfirm($pending)
    }

    private func optionRow(_ o: ResearchOption, _ cur: Currency, _ onItsWay: Bool) -> some View {
        HStack(alignment: .top, spacing: MB.Space.s) {
            VStack(alignment: .leading, spacing: MB.Space.xxs) {
                Text(o.title).mbText(.rowFigure, color: MB.ink)
                Text(o.detail).mbText(.caption, color: MB.inkSoft)
                Text(cur.tidyShort(o.cost) + " \u{00B7} " + o.weeks.weeksText).mbText(.caption, color: MB.brass)
            }
            Spacer(minLength: 4)
            if onItsWay {
                Text("On its way").mbText(.caption, color: MB.inkSoft)
            } else {
                TeamAction(title: "Buy") { ask(o, cur) }
            }
        }
    }

    @ViewBuilder private func reportList(_ reports: [ResearchReport]) -> some View {
        if !reports.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Delivered").mbText(.caption, color: MB.inkSoft)
                ForEach(reports) { (r: ResearchReport) -> AnyView in AnyView(reportBlock(r)) }
            }
        }
    }

    private func reportDocument(_ r: ResearchReport) -> InboxDocument? {
        let ref: String = "LMR-" + String(format: "%05d", r.id)
        guard let e = store.engine else { return nil }
        for m in e.state.inbox where m.doc?.reference == ref { return m.doc }
        return nil
    }

    private func reportBlock(_ r: ResearchReport) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(r.title + " \u{00B7} " + GameCalendar.dateString(week: r.day / 7)).mbText(.rowFigure, color: MB.ink)
            ForEach(r.findings, id: \.self) { (f: String) -> AnyView in
                AnyView(Text(f.tidyText).mbText(.caption, color: MB.inkSoft))
            }
            if let d = reportDocument(r) {
                Button { shownDoc = d } label: {
                    HStack(spacing: MB.Space.xs) {
                        Text("Open report").mbText(.bodyStrong, color: MB.brass)
                        MBIconView(.chevron, size: MB.Icon.s, color: MB.brass)
                    }
                    .frame(minHeight: MB.Space.touch)
                    .contentShape(Rectangle())
                }
                    .buttonStyle(MBPressStyle())
            }
        }
    }

    private func ask(_ o: ResearchOption, _ cur: Currency) {
        let cid: Int = companyID
        let oid: String = o.id
        let title: String = o.title
        let weeks: Int = o.weeks
        pending = PendingAction(title: "Order \(title.lowercased())?", message: "Paid now from your account. The report arrives in \(weeks.weeksText).", button: "Order for \(cur.tidyShort(o.cost))", amount: o.cost, currency: cur, tone: .info, icon: "doc.text.magnifyingglass") {
            let r = store.act { $0.buyResearch(companyID: cid, optionID: oid) }
            if case .refused(let why)? = r { MBHaptics.play(.refuse); store.show(why, tone: "warn") }
            else { store.show("\(title) ordered.", tone: "good") }
        }
    }
}

enum BrandWords {
    static func label(score: Double) -> String {
        if score < 10 { return "Unknown" }
        if score < 25 { return "Emerging" }
        if score < 40 { return "Known locally" }
        if score < 55 { return "Established" }
        if score < 70 { return "Respected" }
        if score < 85 { return "Trusted" }
        return "Iconic"
    }

    static func level(value: Double, of most: Double) -> String {
        let share: Double = most > 0 ? value / most : 0
        if share < 0.25 { return "Weak" }
        if share < 0.5 { return "Fair" }
        if share < 0.75 { return "Strong" }
        return "Excellent"
    }
}

struct BrandBar: View {
    var score: Double
    var body: some View {
        let frac: CGFloat = CGFloat(min(1, max(0, score / 100)))
        return GeometryReader { (g: GeometryProxy) in
            ZStack(alignment: .leading) {
                Capsule().fill(MB.hair)
                Capsule().fill(MB.brass).frame(width: max(3, g.size.width * frac))
            }
        }
        .frame(width: 54, height: 3)
        .accessibilityHidden(true)
    }
}
