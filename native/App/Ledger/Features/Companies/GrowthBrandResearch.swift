import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct WorkerGrowthSection: View {
    @Environment(GameStore.self) var store
    @Environment(\.ledgerReduceMotion) private var reduceMotion
    var engine: GameEngine
    var companyID: Int
    var employeeID: Int
    @State private var pending: PendingAction?
    @State private var shown: Double = 0

    var body: some View {
        if let g = engine.growthPath(companyID: companyID, employeeID: employeeID), g.nextRole != nil {
            card(g)
        }
    }

    private func card(_ g: GrowthPath) -> some View {
        let tint: Color = g.isReady ? MB.gain : MB.brass
        return TeamBlock(title: "Growth", trailing: {
            Text(g.currentRoleName + " \u{2192} " + g.nextRoleName).mbText(.caption, color: MB.ink).lineLimit(1)
        }) {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                readinessBar(g, tint)
                Text(missingLine(g)).mbText(.caption, color: g.isReady ? MB.gain : MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                buttons(g)
                successorRow(g)
            }
        }
        .mbConfirm($pending)
    }

    private func readinessBar(_ g: GrowthPath, _ tint: Color) -> some View {
        let target: Double = min(1, max(0, g.readiness))
        return VStack(alignment: .leading, spacing: MB.Space.xxs) {
            HStack {
                Text("Readiness").mbText(.caption)
                Spacer(minLength: 6)
                Text(String(Int(saturating: (target * 100).rounded())) + "%").mbText(.smallFigure, color: MB.ink)
            }
            GeometryReader { (geo: GeometryProxy) -> AnyView in
                AnyView(ZStack(alignment: .leading) {
                    Capsule().fill(MB.hair)
                    Capsule().fill(tint).frame(width: geo.size.width * min(1, max(0, shown)))
                })
            }
            .frame(height: 4)
        }
        .onAppear { fill(target) }
        .onChange(of: target) { _, new in fill(new) }
    }

    private func fill(_ v: Double) {
        if reduceMotion { shown = v } else { withAnimation(MBMotion.enter) { shown = v } }
    }

    private func missingLine(_ g: GrowthPath) -> String {
        if g.isReady { return "Ready for the step up." }
        guard let first = g.missing.first else { return "Not ready yet." }
        let more: String = g.missing.count > 1 ? " (+\(g.missing.count - 1) more)" : ""
        return "Missing: " + first + more
    }

    private func buttons(_ g: GrowthPath) -> some View {
        HStack(spacing: MB.Space.xs) {
            if g.isReady {
                Button("Promote to " + g.nextRoleName.lowercased()) { MBHaptics.play(.tick); promote(g) }.buttonStyle(TertiaryButtonStyle(size: .compact))
            }
            if let tid = g.suggestedTrainingID, let name = g.suggestedTraining {
                Button("Train: " + name) { MBHaptics.play(.tick); askTraining(tid, name) }.buttonStyle(TertiaryButtonStyle(size: .compact, tint: MB.inkSoft))
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, -MB.Space.s)
    }

    @ViewBuilder private func successorRow(_ g: GrowthPath) -> some View {
        if let mgr = engine.state.company(companyID)?.managerID, mgr != employeeID {
            HStack {
                Text("Make successor").mbText(.caption, color: MB.ink)
                Spacer(minLength: 6)
                LedgerSwitch(isOn: Binding<Bool>(get: { g.isSuccessor }, set: { (on: Bool) in setSuccessor(mgr, on) })).hitHeight(28)
            }
        }
    }

    private func setSuccessor(_ manager: Int, _ on: Bool) {
        let cid: Int = companyID
        let eid: Int = employeeID
        let ok: Bool = store.act { $0.setSuccessor(companyID: cid, employeeID: manager, successorID: on ? eid : nil) } ?? false
        if ok { store.show(on ? "Named as the manager's successor." : "No longer the named successor.", tone: "n") }
        else { MBHaptics.play(.refuse); store.show("That cannot be set now.", tone: "warn") }
    }

    private func promote(_ g: GrowthPath) {
        let cid: Int = companyID
        let eid: Int = employeeID
        let r: PromoteResult? = store.act { $0.promote(companyID: cid, employeeID: eid) }
        switch r {
        case .promoted(let text)?: store.show(text.isEmpty ? "Promoted." : text, tone: "good")
        case .notReady(let why)?: MBHaptics.play(.refuse); store.show(why.first ?? "Not ready yet.", tone: "warn")
        case .blocked(let why)?: MBHaptics.play(.refuse); store.show(why.isEmpty ? "That promotion is not possible now." : why, tone: "warn")
        case nil: break
        }
    }

    private func askTraining(_ tid: String, _ name: String) {
        guard let p = engine.staffProfile(companyID: companyID, staffID: employeeID), let c = p.courses.first(where: { (x: StaffProfile.Course) -> Bool in x.id == tid }),
              let co = engine.state.company(companyID) else { return }
        let cur: Currency = engine.currency(for: co)
        let cid: Int = companyID
        let eid: Int = employeeID
        let cost: Double = c.cost
        pending = PendingAction(title: "Send \(p.name) on \(name)?", message: "Costs \(cur.tidyDisplay(cost)) from your account. \(c.benefit) It may also change nothing.", button: "Send for \(cur.tidyShort(cost))", amount: cost, currency: cur, tone: .info, icon: "airplane") {
            let r: StaffProfile.CourseResult? = store.act { $0.sendOnCourse(companyID: cid, staffID: eid, courseID: tid) }
            switch r {
            case .done(let msg)?: store.show("\(name): \(msg).", tone: "good")
            case .cash?: MBHaptics.play(.refuse); store.show("Not enough cash for \(name).", tone: "warn")
            case nil: break
            default: MBHaptics.play(.refuse); store.show("That course is not available.", tone: "warn")
            }
        }
    }
}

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
            InfoSheetButton(title: "Brand", text: help)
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
                DocumentView(doc: d, close: { shownDoc = nil })
                QuietButton(title: "Back to research", fullWidth: true) { shownDoc = nil }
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
                Button { shownDoc = d } label: { LinkLabel(text: "Open report") }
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
