import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct PresidentSeatCard: View, Equatable {
    var seat: PresidentSeat
    var large: Bool
    private let accent = MBAccent.oval

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let vacant = seat.vacantLine {
                HStack(spacing: MB.Space.m) {
                    seal
                    Text(seat.name).mbText(large ? .screenTitle : .name)
                }
                Text(vacant).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            } else {
                HStack(spacing: MB.Space.m) {
                    seal
                    VStack(alignment: .leading, spacing: MB.Space.xxs) {
                        Text(seat.isMe ? "You" : seat.name).mbText(large ? .screenTitle : .name)
                        Text(seat.termLine).mbText(.caption, color: MB.inkSoft)
                    }
                }
                ForEach(Array(seat.promises.enumerated()), id: \.offset) { (_: Int, p: SeatPromise) in
                    HStack(spacing: MB.Space.m) {
                        ZStack {
                            Circle().strokeBorder(p.kept ? MB.gain : MB.hairStrong, lineWidth: MB.Stroke.rim)
                            if p.kept { MBIconView(.check, size: 12, color: MB.gain) }
                        }
                        .frame(width: 22, height: 22)
                        Text(p.text).mbText(.body)
                        Spacer(minLength: MB.Space.s)
                        Text(p.kept ? "Kept" : "Not yet").mbText(.caption, color: p.kept ? MB.gain : MB.inkFaint)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private var seal: some View {
        Circle().fill(MB.well)
            .frame(width: 56, height: 56)
            .overlay { MBIconView(.podium, size: MB.Icon.l, color: accent.color) }
    }
}

struct DecreeInfo: Equatable {
    var date: String
    var transferOld: Double
    var transferNew: Double
    var gainsOld: Double
    var gainsNew: Double
}

struct DecreeSignature: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let w: CGFloat = rect.width
        let h: CGFloat = rect.height
        p.move(to: CGPoint(x: rect.minX + w * 0.02, y: rect.minY + h * 0.7))
        p.addCurve(to: CGPoint(x: rect.minX + w * 0.30, y: rect.minY + h * 0.25),
                   control1: CGPoint(x: rect.minX + w * 0.10, y: rect.minY - h * 0.1),
                   control2: CGPoint(x: rect.minX + w * 0.22, y: rect.minY + h * 1.0))
        p.addCurve(to: CGPoint(x: rect.minX + w * 0.62, y: rect.minY + h * 0.6),
                   control1: CGPoint(x: rect.minX + w * 0.38, y: rect.minY - h * 0.1),
                   control2: CGPoint(x: rect.minX + w * 0.50, y: rect.minY + h * 1.0))
        p.addCurve(to: CGPoint(x: rect.minX + w * 0.98, y: rect.minY + h * 0.35),
                   control1: CGPoint(x: rect.minX + w * 0.72, y: rect.minY + h * 0.2),
                   control2: CGPoint(x: rect.minX + w * 0.86, y: rect.minY + h * 0.55))
        return p
    }
}

struct DecreeCard: View {
    let info: DecreeInfo
    let onLeave: () -> Void
    @State private var drawn: CGFloat = 0
    @State private var sealed = false
    @State private var risen = false
    @Environment(\.mbMotion) private var motion

    private func line(_ title: String, _ old: Double, _ new: Double) -> some View {
        HStack {
            Text(title).mbText(.body, color: abs(old - new) < 1e-9 ? MB.inkSoft : MB.ink)
            Spacer(minLength: MB.Space.s)
            Text("\(CivicWords.pct1(old)) \u{2192} \(CivicWords.pct1(new))")
                .mbText(.rowFigure, color: abs(old - new) < 1e-9 ? MB.inkSoft : MB.ink)
        }
    }

    var body: some View {
        ZStack {
            MB.scrim.opacity(risen ? 2.0 / 3.0 : 0).ignoresSafeArea().onTapGesture { onLeave() }
            VStack(alignment: .leading, spacing: MB.Space.m) {
                MBTag(text: "Decree \u{00B7} " + info.date)
                Text("New tax rates").mbText(.cardTitle)
                line("Transfer tax", info.transferOld, info.transferNew)
                line("Gains tax", info.gainsOld, info.gainsNew)
                DecreeSignature()
                    .trim(from: 0, to: motion.reduceMotion ? 1 : drawn)
                    .stroke(MB.brassHi, style: StrokeStyle(lineWidth: MB.Stroke.thread, lineCap: .round, lineJoin: .round))
                    .frame(width: 200, height: 40)
                    .opacity(motion.reduceMotion ? drawn : 1)
                HStack {
                    Spacer(minLength: 0)
                    if sealed { MBSeal(text: "Signed").transition(.scale(scale: 1.4).combined(with: .opacity)) }
                }
                .frame(minHeight: 36)
            }
            .padding(MB.Space.l)
            .frame(width: UIScreen.main.bounds.width - 40)
            .mbGlassCard()
            .offset(y: risen ? 0 : 40)
            .opacity(risen ? 1 : 0)
            .onTapGesture { onLeave() }
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityElement(children: .combine)
        .task {
            AccessibilityNotification.Announcement("New rates signed: transfer tax \(String(format: "%.1f", info.transferNew * 100)) percent, gains tax \(String(format: "%.1f", info.gainsNew * 100)) percent.").post()
            let reduce: Bool = motion.reduceMotion
            withAnimation(MBMotion.enter) { risen = true }
            if reduce {
                withAnimation(MBMotion.fade) { drawn = 1 }
                MBSound.play(.signature)
                sealed = true
                try? await Task.sleep(for: .milliseconds(2600))
            } else {
                try? await Task.sleep(for: .milliseconds(400))
                MBSound.play(.signature)
                withAnimation(MBMotion.draw) { drawn = 1 }
                try? await Task.sleep(for: .milliseconds(600))
                withAnimation(MBMotion.zoom) { sealed = true }
                try? await Task.sleep(for: .milliseconds(2600))
            }
            guard !Task.isCancelled else { return }
            onLeave()
        }
    }
}

struct PresidentScreen: View {
    var back: () -> Void
    @Environment(GameStore.self) private var store
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var world = ServerWorldStore.shared
    @State private var summary: PresidentSummary?
    @State private var transfer = 0.0
    @State private var gains = 0.0
    @State private var held: (transfer: Double, gains: Double)?
    @State private var decree: DecreeInfo?
    @State private var working = false
    @State private var supportTrade = ""
    @State private var supportPct = 0.05
    @State private var supportWeeks = 4.0
    @State private var budgetText = ""
    @State private var choosingTrade = false

    private let accent = MBAccent.oval

    var body: some View {
        let live = world.isLive(online)
        MBScroll {
            if live {
                ServerWorldGate { (_: ServerElection) in page }
            } else {
                page
            }
        }
        .overlay {
            if let d = decree {
                DecreeCard(info: d) { leaveDecree() }
                    .transition(.opacity)
            }
        }
        .mbSheet(isPresented: $choosingTrade, title: "Choose a trade", detent: .fit) {
            VStack(spacing: 0) {
                ForEach(summary?.trades ?? []) { (t: TradeOption) in
                    Button {
                        supportTrade = t.id
                        choosingTrade = false
                    } label: { MBRow(title: t.name) }
                    .buttonStyle(MBRowButtonStyle())
                }
            }
        }
        .mbScreen(title: "President's desk", subtitle: subtitle(live), accent: accent)
        .task(id: live) { if live { await world.refresh(store: store) } }
        .task(id: ElectionKey(revision: store.revision, state: world.state, live: live)) { rebuild(live) }
        .accessibilityIdentifier("world-president")
    }

    private func subtitle(_ live: Bool) -> String {
        if summary?.isPresident == true { return "You hold the office" }
        return live ? "Rates of your country" : "Rates and price support"
    }

    private func rebuild(_ live: Bool) {
        guard let e = store.engine else { return }
        let next: PresidentSummary?
        if live {
            next = world.state.map { (s: ServerElection) -> PresidentSummary in
                PresidentSummary.server(s, country: world.country, isMe: { (id: String) -> Bool in world.isMe(id, online) },
                                        currency: e.homeCurrency, saveID: GameStore.saveID(e.state))
            }
        } else {
            next = store.cachedWorldRead.map { (r: WorldRead) -> PresidentSummary in PresidentSummary.local(e, r) }
        }
        guard let next else { summary = nil; return }
        let first: Bool = summary == nil
        let moved: Bool = first || summary?.transfer != next.transfer || summary?.gains != next.gains
        summary = next
        guard moved else { return }
        if first {
            transfer = next.transfer
            gains = next.gains
        } else {
            withAnimation(MBMotion.enter) { transfer = next.transfer; gains = next.gains }
        }
    }

    @ViewBuilder private var page: some View {
        if let s = summary {
            VStack(spacing: MB.Space.gutter) {
                PresidentSeatCard(seat: s.seat, large: true)
                if s.isPresident { ratesDesk(s) }
                inForce(s)
                if !s.live {
                    if s.isPresident { supportDesk(s) }
                    supports(s)
                    decisions(s)
                }
            }
        } else {
            MBSkeletonCard(kind: .hero)
        }
    }

    private func fraction(_ v: Double, _ range: ClosedRange<Double>) -> Double {
        range.upperBound > 0 ? v / range.upperBound : 0
    }

    private func ratesDesk(_ s: PresidentSummary) -> some View {
        let changed: Bool = abs(transfer - s.transfer) > 1e-9 || abs(gains - s.gains) > 1e-9
        let cooldown: Int = s.cooldownWeeks ?? 0
        let blocked: String? = cooldown > 0 ? "Rates can change again in \(CivicWords.weeks(cooldown))."
            : changed ? nil : "Move a rate by one point to change it."
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("New rates").mbText(.cardTitle)
            Text(s.ruleLine).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            rateRow("Transfer tax", value: $transfer, range: s.transferRange, full: GovPolicy.transferRange)
            rateRow("Gains tax", value: $gains, range: s.gainsRange, full: GovPolicy.gainsRange)
            if working {
                Button("Signing") {}
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .environment(\.mbButtonLoading, true)
                    .disabled(true)
            } else {
                CivicActionButton(title: "Set the new rates", blockedReason: blocked, size: .large, identifier: "president-propose-rates") { propose(s) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func rateRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, full: ClosedRange<Double>) -> some View {
        HStack(spacing: MB.Space.m) {
            MBRingGauge(value: fraction(value.wrappedValue, full), label: title, tone: .brass, size: .s64, centreText: CivicWords.pct1(value.wrappedValue))
            Text(title).mbText(.name)
            Spacer(minLength: MB.Space.s)
            MBStepper(value: value, range: range, label: title, step: GovPolicy.step, unit: "%", decimals: 1)
        }
    }

    private func inForce(_ s: PresidentSummary) -> some View {
        let t: Double = held?.transfer ?? s.transfer
        let g: Double = held?.gains ?? s.gains
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("Rates in force").mbText(.cardTitle)
            HStack(spacing: MB.Space.xl) {
                VStack(spacing: MB.Space.s) {
                    MBRingGauge(value: fraction(t, GovPolicy.transferRange), label: "Transfer tax", tone: .brass, size: .s64, centreText: CivicWords.pct1(t))
                    Text("Transfer tax").mbText(.caption, color: MB.inkSoft)
                }
                VStack(spacing: MB.Space.s) {
                    MBRingGauge(value: fraction(g, GovPolicy.gainsRange), label: "Gains tax", tone: .brass, size: .s64, centreText: CivicWords.pct1(g))
                    Text("Gains tax").mbText(.caption, color: MB.inkSoft)
                }
            }
            .frame(maxWidth: .infinity)
            Text(s.live ? "These are the same for every player in the country, and the game uses them." : "These are the rates the game uses now, for every tax in it.")
                .mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func propose(_ s: PresidentSummary) {
        guard !working else { return }
        working = true
        let t: Double = transfer
        let g: Double = gains
        let old = (transfer: s.transfer, gains: s.gains)
        held = old
        Task { @MainActor in
            let ok: Bool = await CivicActions.setRates(live: s.live, country: s.country, transfer: t, gains: g, store: store)
            working = false
            guard ok else {
                held = nil
                return
            }
            withAnimation(MBMotion.enter) {
                decree = DecreeInfo(date: s.live ? Date().formatted(date: .abbreviated, time: .omitted) : CivicWords.date(store.engine?.state.week ?? 0),
                                    transferOld: old.transfer, transferNew: t, gainsOld: old.gains, gainsNew: g)
            }
        }
    }

    private func leaveDecree() {
        guard decree != nil else { return }
        withAnimation(MBMotion.exit) { decree = nil }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(200))
            withAnimation(MBMotion.gauge) { held = nil }
        }
    }

    private func supportDesk(_ s: PresidentSummary) -> some View {
        let budget: Double? = CivicWords.number(budgetText)
        let name: String? = s.trades.first { $0.id == supportTrade }?.name
        let blocked: String? = supportTrade.isEmpty ? "Choose the trade to support."
            : s.openSupports >= GovPriceSupport.maxOpen ? "At most \(GovPriceSupport.maxOpen) supports can be open at once."
            : budget == nil ? "Type the weekly budget."
            : (budget ?? 0) > s.maxBudget ? "The weekly budget may not exceed \(s.currency.tidyDisplay(s.maxBudget)), 5% of the treasury."
            : nil
        let pctBinding = Binding<Double>(get: { supportPct }, set: { supportPct = $0 })
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            Text("New price support").mbText(.cardTitle)
            Button { choosingTrade = true } label: { MBRow(title: name ?? "Choose a trade", chevron: true) }
                .buttonStyle(MBRowButtonStyle())
            HStack {
                Text("Share of sales added").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: pctBinding, range: GovPriceSupport.percentRange, label: "Share of sales", step: 0.01, unit: "%", decimals: 0)
            }
            HStack {
                Text("Weeks it runs").mbText(.body, color: MB.inkSoft)
                Spacer(minLength: MB.Space.s)
                MBStepper(value: $supportWeeks, range: 1...Double(GovPriceSupport.maxWeeks), label: "Weeks it runs", step: 1, unit: " weeks", decimals: 0)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                MBField(text: $budgetText, prefix: s.currency.country.currencySymbol, isAmount: true, placeholder: "Weekly budget", keyboard: .decimalPad)
                Text("Up to \(s.currency.tidyDisplay(s.maxBudget)) a week. The state pays out of the treasury, and no single account draws more than a quarter of it.")
                    .mbText(.caption, color: MB.inkFaint).fixedSize(horizontal: false, vertical: true)
            }
            CivicActionButton(title: "Start price support", blockedReason: blocked, identifier: "president-propose-support") { startSupport(s, budget: budget ?? 0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }

    private func startSupport(_ s: PresidentSummary, budget: Double) {
        let trade: String = supportTrade
        let pct: Double = supportPct
        let weeks: Int = Int(supportWeeks)
        let tradeName: String = s.trades.first { $0.id == trade }?.name ?? trade
        withAnimation(MBMotion.enter) {
            guard CivicActions.startSupport(trade: trade, pct: pct, weeks: weeks, budget: budget, store: store) else { return }
            budgetText = ""
            store.tell("", "\(tradeName): \(CivicWords.pct(pct)) of sales for \(CivicWords.weeks(weeks)). It runs now.", tone: "good")
        }
    }

    private func supports(_ s: PresidentSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Price support").mbText(.cardTitle)
            if s.supports.isEmpty {
                Text("No price support yet.").mbText(.body, color: MB.inkSoft)
            } else {
                ForEach(s.supports) { (l: SupportLine) in
                    MBRow(title: l.trade, subtitle: [l.terms, l.paid].compactMap { $0 }.joined(separator: ". ")) {
                        MBStatusPill(text: l.word, state: l.state)
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(MBMotion.enter, value: s.supports)
        .mbCard()
    }

    private func decisions(_ s: PresidentSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("Decisions").mbText(.cardTitle)
            if s.decisions.isEmpty {
                Text("Nothing has been decided yet.").mbText(.body, color: MB.inkSoft)
            } else {
                ForEach(s.decisions) { (d: DecisionLine) in
                    MBRow(title: d.summary, subtitle: d.date) { MBStatusPill(text: d.word, state: d.state) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
    }
}
