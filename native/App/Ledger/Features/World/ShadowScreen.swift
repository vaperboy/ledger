import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct ShadowCompany: Equatable, Sendable, Identifiable {
    let id: Int
    let name: String
    let active: [IllegalRoute]
    let trickCosts: [ShadowTrickCost]
}

struct ShadowTrickCost: Equatable, Sendable, Identifiable {
    let kind: DirtyTrick
    let cost: Double
    let costText: String
    var id: String { kind.rawValue }
}

struct ShadowSummary: ScreenSummary {
    let companies: [ShadowCompany]
    let barred: Bool
    let targets: [String]

    static func make(_ e: GameEngine) -> ShadowSummary {
        let world: GovernmentWorld = GovernmentBridge.world(e.state)
        let targets: [String] = e.rivalsOpen
            ? e.rivalMarkets().flatMap { (m: RivalMarket) -> [String] in m.cards.map { (c: RivalStories.Card) -> String in c.name } }
            : []
        let open: [Company] = e.state.companies.filter { $0.status == .open }
        let companies: [ShadowCompany] = open.map { (co: Company) -> ShadowCompany in
            let cur: Currency = e.context.currency(co.countryCode, e.state)
            let costs: [ShadowTrickCost] = DirtyTrick.allCases.map { (k: DirtyTrick) -> ShadowTrickCost in
                let cost: Double = GovernmentBridge.trickCost(e.state, kind: k, companyID: co.id, context: e.context)
                return ShadowTrickCost(kind: k, cost: cost, costText: cur.display(cost))
            }
            return ShadowCompany(id: co.id, name: co.name, active: world.routes.active(co.id), trickCosts: costs)
        }
        return ShadowSummary(companies: companies, barred: world.justice.barred(world.account, .trade, week: e.state.week), targets: targets)
    }
}

struct ShadowScreen: View {
    static func hitWord(_ points: Double) -> String { points < 4 ? "a little" : points < 8 ? "some" : "a good deal" }

    var e: GameEngine
    var back: () -> Void
    @Environment(GameStore.self) var store

    enum Act: Equatable {
        case route(IllegalRoute)
        case trick(DirtyTrick)
    }

    enum Step { case list, target, warning, confirm }

    @State private var companyID = 0
    @State private var act: Act? = nil
    @State private var step: Step = .list
    @State private var warningText = ""
    @State private var target = ""

    private var summary: ShadowSummary {
        store.summary("world.shadow") { (g: GameEngine) -> ShadowSummary in ShadowSummary.make(g) } ?? ShadowSummary.make(e)
    }

    private func company(_ s: ShadowSummary) -> ShadowCompany? {
        s.companies.first { $0.id == companyID } ?? s.companies.first
    }

    var body: some View {
        let s: ShadowSummary = summary
        return MBScroll {
            WorldBackRow(action: goBack)
            HazardStripe(a: MBAccent.shadow.color, b: MB.ground)
                .frame(height: 8)
                .clipShape(RoundedRectangle(cornerRadius: MB.Radius.tick, style: .continuous))
            Group {
                if let co = company(s), let a = act, step != .list {
                    switch step {
                    case .target: targetPage(co, a, s)
                    case .warning: warningPage(a)
                    case .confirm: confirmPage(co, a)
                    case .list: EmptyView()
                    }
                } else if let co = company(s) {
                    listPage(co, s)
                } else {
                    MBEmptyState(drawing: .warning, title: "You need an open company. Nothing here works without one.", actionTitle: "Open a company", action: { store.push(.newCompany) })
                }
            }
            .id(step)
            .transition(.opacity.combined(with: .offset(x: 12)))
        }
        .animation(MBMotion.enter, value: step)
        .accessibilityIdentifier("world-shadow")
        .mbScreen(title: stepTitle, subtitle: stepSubtitle, accent: MBAccent.shadow, showsBack: false)
    }

    private var stepTitle: String {
        switch step {
        case .list: return "Off the books"
        case .target: return "Pick the target"
        case .warning: return "Read this first"
        case .confirm: return "If you do this"
        }
    }

    private var stepSubtitle: String {
        switch step {
        case .list: return "These are crimes"
        case .target, .warning, .confirm: return act.map { actTitle($0) } ?? ""
        }
    }

    private func goBack() {
        switch step {
        case .list: back()
        case .target, .warning: step = .list; act = nil; warningText = ""
        case .confirm: step = .warning
        }
    }

    private func actTitle(_ a: Act) -> String {
        switch a { case .route(let r): return r.title; case .trick(let k): return k.title }
    }

    private func listPage(_ co: ShadowCompany, _ s: ShadowSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("None of this is allowed. If it is found out you lose what it earned, pay heavily, can lose the company and can be named in public. Think before you open a route.")
                .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if s.companies.count > 1 {
                ScrollView(.horizontal) {
                    HStack(spacing: MB.Space.s) {
                        ForEach(s.companies) { (c: ShadowCompany) in
                            MBChip(title: c.name, isSelected: c.id == co.id) {
                                MBHaptics.play(.select)
                                companyID = c.id
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            if !co.active.isEmpty { running(co) }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Routes for \(co.name)").mbText(.cardTitle, color: MB.ink)
                VStack(spacing: 0) {
                    ForEach(IllegalRoute.allCases.filter { !co.active.contains($0) }, id: \.rawValue) { (rt: IllegalRoute) in routeRow(co, rt, s) }
                }
                .frame(maxWidth: .infinity)
                .mbCard()
            }
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Dirty tricks").mbText(.cardTitle, color: MB.ink)
                if s.targets.isEmpty {
                    Text("A trick needs a rival company to aim at. None is in the market yet, so only the routes above are open to you.")
                        .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(spacing: 0) {
                        ForEach(co.trickCosts) { (t: ShadowTrickCost) in trickRow(t) }
                    }
                    .frame(maxWidth: .infinity)
                    .mbCard()
                }
                Text("One a week, no more than \(DirtyTrick.perAccountPerWindow) in \(DirtyTrick.windowWeeks) weeks, and there is a limit to how far a target's reputation can fall in that time.")
                    .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func running(_ co: ShadowCompany) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Running now").mbText(.cardTitle, color: MB.ink)
            ForEach(co.active, id: \.rawValue) { (rt: IllegalRoute) in
                MBRow(title: rt.title, subtitle: "Adds about \(CivicWords.pct(rt.gainRate)) of a week's sales") {
                    HStack(spacing: MB.Space.s) {
                        MBStatusPill(text: "Running", state: .live)
                        Button("Stop") { stop(co, rt) }.buttonStyle(MBSecondaryButtonStyle(size: .small))
                    }
                }
                .frame(maxWidth: .infinity)
                .mbCard()
                .transition(.opacity.combined(with: .offset(y: 8)))
            }
        }
        .animation(MBMotion.enter, value: co.active)
    }

    private func routeRow(_ co: ShadowCompany, _ rt: IllegalRoute, _ s: ShadowSummary) -> some View {
        let full: Bool = co.active.count >= RouteRules.maxRoutesPerCompany
        let reason: String? = s.barred ? "You are banned from trading" : full ? "Two routes run here already" : nil
        return Button {
            MBHaptics.play(.tick)
            act = .route(rt)
            openWarning(.route(rt), co)
        } label: {
            MBRow(title: rt.title, subtitle: reason ?? "Adds about \(CivicWords.pct(rt.gainRate)) of a week's sales", chevron: reason == nil) {
                MBStatusPill(text: CivicWords.severity(rt), state: rt.severity == 3 ? .bad : .tight)
            }
        }
        .buttonStyle(MBRowButtonStyle())
        .disabled(reason != nil)
    }

    private func trickRow(_ t: ShadowTrickCost) -> some View {
        Button {
            MBHaptics.play(.tick)
            act = .trick(t.kind)
            target = ""
            step = .target
        } label: {
            MBRow(title: t.kind.title, subtitle: "The target loses \(Self.hitWord(t.kind.hit)) of its reputation", chevron: true) {
                Text(t.costText).mbText(.rowFigure, color: MB.ink).monospacedDigit()
            }
        }
        .buttonStyle(MBRowButtonStyle())
    }

    private func targetPage(_ co: ShadowCompany, _ a: Act, _ s: ShadowSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("Who is it aimed at?").mbText(.body, color: MB.inkSoft)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: MB.Space.s)], alignment: .leading, spacing: MB.Space.s) {
                ForEach(Array(s.targets.prefix(12).enumerated()), id: \.offset) { (_: Int, n: String) in
                    MBChip(title: n, isSelected: target == n) {
                        MBHaptics.play(.select)
                        target = n
                    }
                }
            }
            Button("Continue") { openWarning(a, co) }
                .buttonStyle(MBPrimaryButtonStyle(size: .large))
                .disabled(target.isEmpty)
                .accessibilityIdentifier("shadow-target")
        }
    }

    private func openWarning(_ a: Act, _ co: ShadowCompany) {
        var st: GameState = e.state
        let w: RouteWarning?
        switch a {
        case .route(let rt): w = GovernmentBridge.routeWarning(&st, route: rt, companyID: co.id)
        case .trick(let k): w = GovernmentBridge.trickWarning(&st, kind: k, companyID: co.id)
        }
        guard let w else { return }
        act = a
        warningText = w.text
        step = .warning
    }

    private func warningPage(_ a: Act) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.l) {
            HStack(spacing: MB.Space.m) {
                MBIconView(.warning, size: MB.Icon.l, color: MBAccent.shadow.color)
                    .frame(width: 64, height: 64)
                    .mbWell(radius: 32)
                Text("This is a crime.").mbText(.momentTitle, color: MB.ink)
            }
            Text(warningText).mbText(.body, color: MB.ink).fixedSize(horizontal: false, vertical: true)
            if case .trick = a {
                Text("A trick can be traced back to you and your company.").mbText(.body, color: MB.inkSoft)
            }
            Button("I would rather not") { step = .list; act = nil; warningText = "" }
                .buttonStyle(MBPrimaryButtonStyle(size: .regular))
            Button("I have read this. Continue") { step = .confirm }
                .buttonStyle(MBQuietButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .overlay(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).strokeBorder(MBAccent.shadow.color, lineWidth: 1.5))
    }

    private func confirmPage(_ co: ShadowCompany, _ a: Act) -> some View {
        let lines: [(String, Bool)] = consequences(co, a)
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("If you do this").mbText(.cardTitle, color: MB.ink)
            consequenceCard("What you gain", lines.filter { $0.1 }.map { $0.0 }, MB.gain)
            consequenceCard("What you risk", lines.filter { !$0.1 }.map { $0.0 }, MB.loss)
            MBHoldButton(title: holdTitle(a), doneTitle: "Done", tone: .danger, identifier: "shadow-confirm") { go(co, a) }
            Button("Never mind") { step = .list; act = nil; warningText = "" }
                .buttonStyle(MBQuietButtonStyle())
            Text("The warning is valid for one week, once.").mbText(.caption, color: MB.inkFaint)
        }
    }

    private func consequenceCard(_ title: String, _ rows: [String], _ dot: Color) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(title).mbText(.cardTitle, color: MB.ink)
            ForEach(Array(rows.enumerated()), id: \.offset) { (_: Int, t: String) in
                HStack(alignment: .firstTextBaseline, spacing: MB.Space.m) {
                    Circle().fill(dot).frame(width: 6, height: 6)
                    Text(t).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func holdTitle(_ a: Act) -> String {
        switch a { case .route: return "Hold to start it"; case .trick: return "Hold to do it" }
    }

    private func consequences(_ co: ShadowCompany, _ a: Act) -> [(String, Bool)] {
        switch a {
        case .route(let rt):
            let back: Double = RouteRules.backMultiple
            let low: Int = Int(back + RouteRules.fineMultiple(level: 1))
            let high: Int = Int(back + RouteRules.fineMultiple(level: 2))
            return [
                ("About \(CivicWords.pct(rt.gainRate)) extra of every week's sales, paid into \(co.name), for as long as it runs.", true),
                ("An audit can come any week. You cannot see how close you are, and the risk never resets.", false),
                ("An audit looks back \(RouteRules.lookbackWeeks) weeks. You hand back everything it earned and pay a fine on top: \(low) to \(high) times what it earned in all.", false),
                ("A serious audit shuts the company for \(RouteRules.suspensionWeeks) weeks.", false),
                ("The worst audit closes the company and seizes its cash, with nothing paid out to you. You are convicted, fined, banned from trading and from office for months, and your credit falls.", false),
                ("The worst cases put your name on the public watchlist.", false),
                ("\(CivicWords.severity(rt)) crimes are met harder. A second offence is met harder again. At most \(RouteRules.maxRoutesPerCompany) routes can run at one company.", false)
            ]
        case .trick(let k):
            let cost: String = co.trickCosts.first { $0.kind == k }?.costText ?? ""
            return [
                ("\(target) loses \(Self.hitWord(k.hit)) of its reputation, if it is a company in this game.", true),
                ("\(co.name) pays \(cost) for it, whatever happens.", false),
                ("It can be traced back to you. Then \(co.name) pays a fine several times its cost, you are banned from trading for a short time, and a conviction goes on your record.", false),
                ("Every trick adds to the risk your company is watched.", false)
            ]
        }
    }

    private func go(_ co: ShadowCompany, _ a: Act) {
        let id: Int = co.id
        let who: String = target
        var out: TrickOutcome? = nil
        var issued = false
        let ok: Bool = store.govRun { (s: inout GameState, _: GameData, c: FinanceContext) -> Void in
            switch a {
            case .route(let rt):
                let w: RouteWarning = GovernmentBridge.routeWarning(&s, route: rt, companyID: id)
                issued = true
                try GovernmentBridge.beginRoute(&s, route: rt, companyID: id, token: w.token, confirmed: true)
            case .trick(let k):
                let w: RouteWarning = GovernmentBridge.trickWarning(&s, kind: k, companyID: id)
                issued = true
                out = try GovernmentBridge.trick(&s, kind: k, companyID: id, target: who, token: w.token, confirmed: true, context: c)
            }
        }
        step = .list
        act = nil
        warningText = ""
        guard ok, issued else { return }
        switch a {
        case .route:
            store.tell("", "It is running now. Extra takings arrive each week. Watch your Inbox.", tone: "n")
        case .trick:
            if !(out?.detected ?? false) { store.tell("", "It was carried out. So far no one knows.", tone: "n") }
        }
    }

    private func stop(_ co: ShadowCompany, _ rt: IllegalRoute) {
        let id: Int = co.id
        let ok: Bool = store.govRun { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in
            GovernmentBridge.stopRoute(&s, route: rt, companyID: id)
        }
        if ok {
            MBHaptics.play(.tick)
            store.tell("", "Stopped. What it earned stays on the record.", tone: "n")
        }
    }
}

struct HazardStripe: View {
    var a: Color
    var b: Color

    var body: some View {
        GeometryReader { (g: GeometryProxy) in
            let h: CGFloat = g.size.height
            Path { (p: inout Path) in
                var x: CGFloat = -h
                while x < g.size.width {
                    p.move(to: CGPoint(x: x, y: h))
                    p.addLine(to: CGPoint(x: x + h, y: 0))
                    p.addLine(to: CGPoint(x: x + h + 9, y: 0))
                    p.addLine(to: CGPoint(x: x + 9, y: h))
                    p.closeSubpath()
                    x += 20
                }
            }
            .fill(a)
        }
        .background(b)
        .accessibilityHidden(true)
    }
}
