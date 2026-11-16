import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

struct ViralFlame: View {
    var body: some View {
        Image(systemName: "flame.fill")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.orange)
            .accessibilityLabel("Going viral")
    }
}

enum StartupText {
    static func stageName(_ st: CrowdStartup) -> String {
        switch st.status {
        case .failed: return "Failed"
        case .closed: return "Closed"
        default:
            if let s = st.openStage { return "Raising: " + CrowdStartupRules.stageNames[s].lowercased() }
            return "Fully funded"
        }
    }

    static func raiseWords(_ st: CrowdStartup) -> String {
        guard let s = st.openStage else { return st.status == .failed || st.status == .closed ? "No longer raising" : "All three stages are funded" }
        let f: Double = fraction(st)
        switch f {
        case ..<0.02: return "Nobody has invested in this stage yet"
        case ..<0.35: return "A small part of this stage is funded"
        case ..<0.65: return "About half of this stage is funded"
        case ..<0.98: return "Most of this stage is funded"
        default: return "This stage is full (\(CrowdStartupRules.stageNames[s].lowercased()))"
        }
    }

    static func fraction(_ st: CrowdStartup) -> Double {
        guard let s = st.openStage else { return 1 }
        let t: Double = CrowdStartupRules.stageTarget(st.plan, stage: s)
        return t > 0 ? min(1, st.raised(stage: s) / t) : 0
    }

    static func health(_ st: CrowdStartup) -> (String, AcctPill.Tone) {
        switch st.status {
        case .failed: return ("Failed", .bad)
        case .closed: return ("Closed", .neutral)
        default:
            switch st.milestones {
            case 0: return ("Not open yet", .neutral)
            case 1: return ("Open", .neutral)
            case 2: return ("Selling", .good)
            default: return ("Profitable", .good)
            }
        }
    }

    static func lockWords(_ weeks: Int) -> String { "\(weeks) game weeks" }
}

/// Other players' startups to back: the founder's own ones are on their card in Yours, so they are not listed twice.
struct StartupBrowseSection: View {
    @EnvironmentObject var store: GameStore
    @ObservedObject private var market = StartupMarketStore.shared
    @Binding var sheet: StartupSheet?
    @State private var trade = "All trades"
    @State private var stage = -1
    @State private var viralOnly = false

    var body: some View {
        let today: Int = store.engine.map { StartupMarketStore.today($0) } ?? 0
        let all: [CrowdStartup] = market.service.startups().filter { (s: CrowdStartup) -> Bool in
            !StartupMarketStore.isMine(s) && (s.status == .raising || s.status == .live)
        }
        let trades: [String] = ["All trades"] + Array(Set(all.map { $0.trade })).sorted()
        let shown: [CrowdStartup] = all.filter { (s: CrowdStartup) -> Bool in
            (trade == "All trades" || s.trade == trade) && (stage < 0 || s.openStage == stage) && (!viralOnly || s.viral(today: today))
        }.sorted { (a: CrowdStartup, b: CrowdStartup) -> Bool in
            let va: Bool = a.viral(today: today), vb: Bool = b.viral(today: today)
            return va != vb ? va : a.createdDay > b.createdDay
        }
        return VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                Text("Startups of other players").textStyle(.title).accessibilityAddTraits(.isHeader)
                InfoLine("Money waits in escrow until the milestone. Most startups fail.", title: "How investing works",
                         full: "Put money into a stage for a share. It waits in escrow and goes to the startup when the stage reaches its milestone. If the stage fails first, the escrow comes back.")
            }
            filters(trades)
            if shown.isEmpty {
                EmptyState(glyph: Glyph.ventures, title: all.isEmpty ? "No startup is raising" : "No startup matches",
                           message: all.isEmpty ? "New ones open every week." : "Change a filter to see more.", centered: false)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.element.id) { (n: Int, s: CrowdStartup) in
                        if n > 0 { Hairline() }
                        row(s, today: today)
                    }
                }
            }
        }
    }

    private func filters(_ trades: [String]) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack {
                Picker("Trade", selection: $trade) { ForEach(trades, id: \.self) { (t: String) in Text(t).tag(t) } }.pickerStyle(.menu)
                Spacer(minLength: 0)
                Toggle(isOn: $viralOnly) {
                    HStack(spacing: Theme.Space.xxs) { ViralFlame(); Text("Viral").textStyle(.caption) }
                }
                .toggleStyle(.button)
            }
            SegmentedPill(items: [-1, 0, 1, 2], title: { (s: Int) -> String in s < 0 ? "Any stage" : CrowdStartupRules.stageNames[s] }, selection: $stage)
        }
        .padding(Theme.Space.s)
        .glassSurface()
    }

    /// Startups carry their trade by name; the picture is stored under the trade's id, so the name is matched to it.
    static func tradeKey(_ name: String, _ e: GameEngine) -> String {
        let low: String = name.lowercased()
        let first: String = low.split(separator: " ").first.map { String($0) } ?? low
        let near: [String: String] = ["fitness": "gym", "games": "gamestudio", "gaming": "gamestudio", "coffee": "cafe", "café": "cafe"]
        for k in [name, low, first, low.replacingOccurrences(of: " ", with: ""), near[first] ?? ""] where !k.isEmpty && e.data.catalog[k] != nil { return k }
        if let t = e.data.catalog.all.first(where: { $0.name.lowercased() == low }) { return t.id }
        return e.data.catalog.all.first(where: { low.hasPrefix($0.name.lowercased()) || $0.name.lowercased().hasPrefix(first) })?.id ?? name
    }

    @ViewBuilder private func row(_ s: CrowdStartup, today: Int) -> some View {
        if let e = store.engine {
            let health = StartupText.health(s)
            NavigationLink {
                StartupPageView(startupID: s.id).environment(\.outsidePalette, OutsidePalette.game)
            } label: {
                LedgerRow(leading: .thumb(ThumbSpec(kind: .trade, key: Self.tradeKey(s.trade, e), glyph: Glyph.ventures, initials: s.name, shape: .square)),
                          title: s.name,
                          subtitle: "\(s.trade) \u{00B7} \(s.founderName) \u{00B7} \(CrowdStartupRules.recordWords(exits: s.founderExits, fails: s.founderFails))",
                          value: e.homeCurrency.tidyShort(s.plan.cost), valueNote: StartupText.stageName(s),
                          pill: health.0, pillTone: health.1, chevron: true, identifier: "startup-row-\(s.id)")
            }
            .buttonStyle(AcctPressStyle())
            .overlay(alignment: .topTrailing) { if s.viral(today: today) { ViralFlame().padding(.top, 6).padding(.trailing, 2) } }
        }
    }
}

struct StartupPageView: View {
    @EnvironmentObject var store: GameStore
    @Environment(OnlineSession.self) private var online
    @ObservedObject private var market = StartupMarketStore.shared
    var startupID: String
    @State private var sheet: StartupSheet?

    var body: some View {
        ScrollView {
            if let s = market.service.startup(startupID), let e = store.engine {
                content(s, e)
                    .padding(.horizontal, Theme.Space.page).padding(.vertical, Theme.Space.m)
                    .frame(maxWidth: 640).frame(maxWidth: .infinity)
            } else {
                Text("This startup is gone.").textStyle(.body).padding()
            }
        }
        .scrollIndicators(.hidden)
        // The floating menu bar sits over the page, so the last button needs room above it.
        .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: PillTabBar.height + Theme.Space.l) }
        .navigationTitle(market.service.startup(startupID)?.name ?? "Startup")
        .navigationBarTitleDisplayMode(.inline)
        .centerSheet(item: $sheet, title: "", category: .medium, tone: .investment) { (s: StartupSheet) in StartupSheetContent(sheet: s).environmentObject(store).environment(online) }
        .task { await market.loadOffers(startupID: startupID) }
    }

    /// The founder opens their player card unless it is you.
    @ViewBuilder private func founderBlock(_ s: CrowdStartup, _ cur: Currency, mine: Bool) -> some View {
        let block = VStack(alignment: .leading, spacing: Theme.Space.xs) {
            Text(s.founderName).textStyle(.body)
            Text(CrowdStartupRules.recordWords(exits: s.founderExits, fails: s.founderFails)).textStyle(.caption, tint: Theme.inkFaint)
            Text("Puts in \(cur.tidyShort(s.plan.founderPutIn)) of their own money").textStyle(.caption, tint: Theme.inkFaint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        if mine {
            block
        } else {
            NavigationLink { PlayerProfileView(playerID: s.founderID, knownName: s.founderName) } label: { block }
                .buttonStyle(PressableStyle())
        }
    }

    @ViewBuilder private func content(_ s: CrowdStartup, _ e: GameEngine) -> some View {
        let cur: Currency = e.homeCurrency
        let today: Int = StartupMarketStore.today(e)
        let mine: Bool = StartupMarketStore.isMine(s)
        let hold: CrowdHolding? = market.service.myHoldings().first { $0.startupID == s.id }
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            VStack(alignment: .leading, spacing: Theme.Space.xs) {
                HStack(spacing: Theme.Space.xs) {
                    Text(s.name).textStyle(.title).accessibilityAddTraits(.isHeader)
                    if s.viral(today: today) { ViralFlame() }
                }
                Text("\(s.trade) \u{00B7} \(StartupText.stageName(s))").textStyle(.caption, tint: Theme.inkFaint)
                if !s.pitch.isEmpty { Text(s.pitch).textStyle(.body).fixedSize(horizontal: false, vertical: true) }
            }
            CardSection("The plan") {
                PlanRows(startup: s, cur: cur)
            }
            CardSection("Raised so far") {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Text(StartupText.raiseWords(s)).textStyle(.body)
                    ProgressLine(fraction: StartupText.fraction(s), tint: Theme.accent)
                    Text(s.escrowHeld > 0 ? "\(cur.tidyShort(s.escrowHeld)) is waiting in escrow." : "Nothing is waiting in escrow.").textStyle(.caption, tint: Theme.inkFaint)
                    if s.viral(today: today) {
                        HStack(spacing: Theme.Space.xxs) { ViralFlame(); Text("Many players invested in a short time. More people see it; that is all it changes.").textStyle(.caption, tint: Theme.inkFaint) }
                    }
                }
            }
            CardSection("The founder") {
                founderBlock(s, cur, mine: mine)
            }
            CardSection("Escrow milestones") { milestones(s, cur) }
            if let h = hold { holding(s, h, cur, today) }
            actions(s, mine: mine, held: hold != nil, today: today, e)
        }
    }

    private func milestones(_ s: CrowdStartup, _ cur: Currency) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            ForEach(0..<3, id: \.self) { (i: Int) in
                let done: Bool = s.milestones > i
                HStack(alignment: .firstTextBaseline, spacing: Theme.Space.s) {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundStyle(done ? Theme.gain : Theme.inkFaint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(CrowdStartupRules.milestoneNames[i]).textStyle(.body)
                        Text("Releases \(cur.tidyShort(CrowdStartupRules.stageTarget(s.plan, stage: i))) \u{00B7} \(cur.tidyShort(s.raised(stage: i))) in so far")
                            .textStyle(.caption, tint: Theme.inkFaint)
                    }
                }
            }
            InfoLine("Escrow goes back if a stage misses its deadline.", title: "Escrow",
                     full: "If a stage does not reach its milestone in \(CrowdStartupRules.stageDeadlineWeeks) weeks, or the startup fails first, the money in escrow goes back to the investors.")
        }
    }

    private func holding(_ s: CrowdStartup, _ h: CrowdHolding, _ cur: Currency, _ today: Int) -> some View {
        let value: Double = s.status == .failed ? 0 : CrowdStartupRules.fairPrice(s, percent: h.percent)
        let locked: Bool = today < h.lockedUntil()
        let inEscrow: Double = s.investments.filter { $0.investorID == CrowdStartups.me && !$0.released && !$0.refunded }.reduce(0) { $0 + $1.amount }
        return CardSection("Your holding") {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                LedgerRow(title: String(format: "%.1f%% of %@", h.percent, s.name), subtitle: "Paid \(cur.tidyShort(h.paid))", gain: value - h.paid,
                          gainFormat: { (v: Double) -> String in cur.tidyShort(abs(v)) })
                Text("Worth about \(cur.tidyShort(value)) by assets and recent profit.").textStyle(.caption, tint: Theme.inkFaint)
                if inEscrow > 0 { Text("\(cur.tidyShort(inEscrow)) of it is still in escrow.").textStyle(.caption, tint: Theme.inkFaint) }
                if market.offered(startupID: s.id) > 0 {
                    Text(String(format: "%.1f%% is on offer to other players.", market.offered(startupID: s.id))).textStyle(.caption, tint: Theme.inkFaint)
                }
                Text(locked ? "Locked: you can resell in \(max(1, (h.lockedUntil() - today + 6) / 7)) game weeks." : "The lock-up is over; you can resell.").textStyle(.caption, tint: locked ? Theme.warn : Theme.inkFaint)
            }
        }
        .glassSurface()
    }

    @ViewBuilder private func actions(_ s: CrowdStartup, mine: Bool, held: Bool, today: Int, _ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            if mine {
                Text("This is your startup. You cannot invest in it, and nobody linked to you can either.").textStyle(.caption, tint: Theme.inkFaint)
            } else {
                Button("Invest") { sheet = .invest(s.id) }.buttonStyle(PrimaryButtonStyle(fullWidth: true))
                    .disabled(s.openStage == nil).accessibilityIdentifier("startup-invest")
            }
            if held {
                if market.offered(startupID: s.id) > 0 {
                    Button("Take your shares off offer") {
                        Task { @MainActor in
                            switch await market.cancelOffer(store, startupID: s.id) {
                            case .done(let w): store.show(w, tone: "n")
                            case .refused(let w): store.show(w, tone: "warn")
                            }
                        }
                    }
                    .buttonStyle(SmallOutlineButtonStyle()).disabled(market.busy).accessibilityIdentifier("startup-unoffer")
                } else {
                    Button("Sell shares") { sheet = .sell(s.id) }.buttonStyle(SmallOutlineButtonStyle()).accessibilityIdentifier("startup-sell")
                }
            }
            let offers: [StartupShareOffer] = mine ? [] : market.service.offers(startupID: s.id)
            if !offers.isEmpty {
                Text("Shares for sale by other players").capsLabel(Theme.inkFaint).padding(.top, Theme.Space.s)
                ForEach(offers) { (o: StartupShareOffer) in
                    LedgerRow(title: String(format: "%.1f%% from %@", o.percent, o.sellerName), subtitle: "Price \(e.homeCurrency.tidyShort(o.price))",
                              pill: "Buy", pillTone: .good, chevron: true) { sheet = .buy(o.id) }
                }
            }
        }
    }
}

struct PlanRows: View {
    var startup: CrowdStartup
    var cur: Currency

    var body: some View {
        let p: CrowdStartupRules.Plan = startup.plan
        VStack(alignment: .leading, spacing: PopupSpace.row) {
            PopupRow(label: "Plan cost", value: cur.tidyShort(p.cost))
            PopupRow(label: "The founder puts in", value: cur.tidyShort(p.founderPutIn))
            PopupRow(label: "Investors are asked for", value: cur.tidyShort(p.investorTarget))
            if let s = startup.openStage {
                PopupRow(label: "Stage \(s + 1): \(CrowdStartupRules.stageNames[s].lowercased())", value: cur.tidyShort(CrowdStartupRules.stageTarget(p, stage: s)))
                PopupRow(label: "Price of 1% now", value: cur.tidyShort(CrowdStartupRules.pricePerPercent(p, stage: s)))
            }
            Text("The price is set by a fixed rule: the plan cost times a multiple that grows with each stage. The founder cannot change it.").popupText(.caption)
        }
    }
}
