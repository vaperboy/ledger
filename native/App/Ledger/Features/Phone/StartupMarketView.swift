import SwiftUI
import GameCore
import Countries
import Businesses
import Events
import Simulation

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

    static func health(_ st: CrowdStartup) -> (String, MBStatusPill.State) {
        switch st.status {
        case .failed: return ("Failed", .bad)
        case .closed: return ("Closed", .closed)
        default:
            switch st.milestones {
            case 0: return ("Not open yet", .closed)
            case 1: return ("Open", .live)
            case 2: return ("Selling", .ok)
            default: return ("Profitable", .ok)
            }
        }
    }

    @MainActor private static var tradeKeys: [String: String] = [:]

    @MainActor static func tradeKey(_ name: String, _ e: GameEngine) -> String {
        if let hit = tradeKeys[name] { return hit }
        let low: String = name.lowercased()
        let first: String = low.split(separator: " ").first.map { String($0) } ?? low
        let near: [String: String] = ["fitness": "gym", "games": "gamestudio", "gaming": "gamestudio", "coffee": "cafe", "caf\u{00E9}": "cafe"]
        var found: String?
        for k in [name, low, first, low.replacingOccurrences(of: " ", with: ""), near[first] ?? ""] where found == nil && !k.isEmpty && e.data.catalog[k] != nil { found = k }
        if found == nil, let t = e.data.catalog.all.first(where: { $0.name.lowercased() == low }) { found = t.id }
        let key: String = found ?? e.data.catalog.all.first(where: { low.hasPrefix($0.name.lowercased()) || $0.name.lowercased().hasPrefix(first) })?.id ?? name
        tradeKeys[name] = key
        return key
    }

    static func lockWords(_ weeks: Int) -> String { "\(weeks) game weeks" }
}


enum EmpireSeenStore {
    private static func key(_ id: String) -> String { "mb.empireSeen." + id }

    static func lastSeen(_ id: String) -> Int { UserDefaults.standard.integer(forKey: key(id)) }

    static func markSeen(_ id: String, _ value: Int) {
        UserDefaults.standard.set(max(value, lastSeen(id)), forKey: key(id))
    }
}

struct BrowseSummary: ScreenSummary {
    struct Row: Equatable, Identifiable, Sendable {
        var id: String
        var name: String
        var tradeKey: String
        var subtitle: String
        var planCost: Double
        var milestones: Int
        var fraction: Double
        var health: String
        var healthState: MBStatusPill.State
        var viral: Bool
    }

    var trades: [String]
    var rows: [Row]
    var anyRaising: Bool
}

extension MBStatusPill.State: Sendable {}

struct EscrowTrack: View {
    struct Stage: Equatable, Identifiable {
        var id: Int
        var name: String
        var value: Double
        var releases: String
        var soFar: String
    }

    var stages: [Stage]
    var milestones: Int
    var seenKey: String?
    var onInfo: (() -> Void)?

    @State private var reached = 0
    @State private var full: Set<Int> = []
    @State private var primed = false
    @Environment(\.mbMotion) private var motion

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(stages) { stage in
                    column(stage)
                    if stage.id < stages.count - 1 { connector(stage.id) }
                }
            }
            if let onInfo {
                HStack {
                    Text("Escrow goes back if a stage misses its deadline.").mbText(.caption, color: MB.inkSoft)
                    Spacer(minLength: 0)
                    MBRoundButton(icon: .info, label: "How escrow works", action: onInfo)
                }
            }
        }
        .task(id: milestones) { await advance() }
    }

    private func column(_ stage: Stage) -> some View {
        let done = reached > stage.id
        return VStack(spacing: MB.Space.xs) {
            MBRingGauge(value: done || full.contains(stage.id) ? 1 : stage.value, label: stage.name, tone: .brass, size: .s44)
                .overlay {
                    MBIconView(done ? .check : .lock, size: 16, color: done ? MB.brassHi : MB.inkFaint)
                        .contentTransition(motion.reduceMotion ? .identity : .symbolEffect(.replace))
                }
            Text(stage.releases).mbText(.micro).multilineTextAlignment(.center)
            Text(stage.soFar).mbText(.micro, color: MB.inkFaint).multilineTextAlignment(.center)
        }
        .frame(width: 88)
        .accessibilityElement(children: .combine)
    }

    private func connector(_ i: Int) -> some View {
        ZStack(alignment: .leading) {
            Rectangle().fill(MB.hair).frame(height: 2)
            Rectangle().fill(MB.brassHi).frame(height: 2)
                .scaleEffect(x: reached > i ? 1 : 0, anchor: .leading)
                .animation(motion.reduceMotion ? MBMotion.fade : MBMotion.draw, value: reached)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 21)
        .accessibilityHidden(true)
    }

    private func pause(_ ms: Double) async {
        try? await Task.sleep(for: .milliseconds(ms * TestHooks.shared.slow))
    }

    private func advance() async {
        let target = min(milestones, stages.count)
        if !primed {
            primed = true
            reached = seenKey.map { min(EmpireSeenStore.lastSeen($0), target) } ?? target
        }
        guard target > reached else {
            reached = target
            return
        }
        while reached < target {
            let i = reached
            if motion.reduceMotion {
                withAnimation(MBMotion.fade) { _ = full.insert(i) }
                await pause(150)
            } else {
                withAnimation(MBMotion.gauge) { _ = full.insert(i) }
                await pause(600)
            }
            guard !Task.isCancelled else { return }
            withAnimation(motion.reduceMotion ? MBMotion.fade : MBMotion.enter) { reached = i + 1 }
            MBHaptics.play(.stamp)
            MBSound.play(.stamp)
            await pause(motion.reduceMotion ? 150 : 300)
        }
        if let seenKey { EmpireSeenStore.markSeen(seenKey, target) }
    }
}

private struct StartupMarketCard: View {
    var row: BrowseSummary.Row
    var currency: Currency

    var body: some View {
        HStack(alignment: .top, spacing: MB.Space.m) {
            MBCrestWell(art: .file("trade." + row.tradeKey), size: .s44, label: row.name)
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                Text(row.name).mbText(.name).lineLimit(1)
                Text(row.subtitle).mbText(.caption, color: MB.inkSoft).lineLimit(2)
                HStack(spacing: MB.Space.s) {
                    MBStatusPill(text: row.health, state: row.healthState)
                    if row.viral { MBStatusPill(text: "Viral", state: .live) }
                }
                Capsule().fill(MB.well).frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in
                            Capsule().fill(MB.brassHi).frame(width: geo.size.width * row.fraction)
                        }
                    }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: MB.Space.s) {
                MBMoney(amount: row.planCost, currency: currency, role: .rowFigure)
                MBRingGauge(value: Double(row.milestones) / 3, label: "Escrow", tone: .brass, size: .s28, style: .segments(3))
            }
        }
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("startup-row-\(row.id)")
    }
}

struct StartupBrowseSection: View {
    @Environment(GameStore.self) var store
    @ObservedObject private var market = StartupMarketStore.shared
    @Binding var sheet: StartupSheet?
    @State private var trade = "All trades"
    @State private var stage = -1
    @State private var viralOnly = false
    @State private var info = false

    private func summary(_ e: GameEngine) -> BrowseSummary {
        let today: Int = StartupMarketStore.today(e)
        let all: [CrowdStartup] = market.service.startups().filter { (s: CrowdStartup) -> Bool in
            !StartupMarketStore.isMine(s) && (s.status == .raising || s.status == .live)
        }
        let flagged: [(CrowdStartup, Bool)] = all.map { (s: CrowdStartup) -> (CrowdStartup, Bool) in (s, s.viral(today: today)) }
        let ordered = flagged.filter { (pair: (CrowdStartup, Bool)) -> Bool in
            (trade == "All trades" || pair.0.trade == trade) && (stage < 0 || pair.0.openStage == stage) && (!viralOnly || pair.1)
        }.sorted { (a: (CrowdStartup, Bool), b: (CrowdStartup, Bool)) -> Bool in
            a.1 != b.1 ? a.1 : a.0.createdDay > b.0.createdDay
        }
        let rows: [BrowseSummary.Row] = ordered.map { (pair: (CrowdStartup, Bool)) -> BrowseSummary.Row in
            let s = pair.0
            let health = StartupText.health(s)
            return BrowseSummary.Row(id: s.id, name: s.name, tradeKey: StartupText.tradeKey(s.trade, e),
                                     subtitle: "\(s.trade) \u{00B7} \(s.founderName) \u{00B7} \(CrowdStartupRules.recordWords(exits: s.founderExits, fails: s.founderFails))",
                                     planCost: s.plan.cost, milestones: s.milestones, fraction: StartupText.fraction(s),
                                     health: health.0, healthState: health.1, viral: pair.1)
        }
        return BrowseSummary(trades: ["All trades"] + Array(Set(all.map { $0.trade })).sorted(), rows: rows, anyRaising: !all.isEmpty)
    }

    var body: some View {
        if let e = store.engine {
            let data = summary(e)
            VStack(alignment: .leading, spacing: MB.Space.l) {
                HStack {
                    Text("Startups of other players").mbText(.cardTitle).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    MBRoundButton(icon: .info, label: "How investing works") { info = true }
                }
                filters(data.trades)
                if data.rows.isEmpty {
                    MBEmptyState(drawing: data.anyRaising ? .nothingFound : .nothingYet,
                                 title: data.anyRaising ? "No startup matches. Change a filter to see more." : "No startup is raising. New ones open every week.")
                } else {
                    LazyVStack(spacing: MB.Space.m) {
                        ForEach(data.rows) { row in
                            Button { store.push(.startup(row.id)) } label: { StartupMarketCard(row: row, currency: e.homeCurrency) }
                                .buttonStyle(MBRowButtonStyle())
                                .mbGrowSource(.startup(row.id))
                        }
                    }
                }
            }
            .mbSheet(isPresented: $info, title: "How investing works", detent: .fit) {
                Text("Put money into a stage for a share. It waits in escrow and goes to the startup when the stage reaches its milestone. If the stage fails first, the escrow comes back. Most startups fail.")
                    .mbText(.body).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func filters(_ trades: [String]) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: MB.Space.s) {
                    ForEach(trades, id: \.self) { (t: String) in
                        MBChip(title: t, isSelected: trade == t) { trade = t }
                    }
                    MBChip(title: "Viral", isSelected: viralOnly) { viralOnly.toggle() }
                }
            }
            MBSegmented(selection: $stage, items: [-1, 0, 1, 2], title: { (s: Int) -> String in s < 0 ? "Any" : CrowdStartupRules.stageNames[s] }, style: .range, label: "Stage")
        }
    }
}

private struct StartupCardBlock<Content: View>: View {
    var title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(title).mbText(.overline, color: MB.inkSoft).accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(MB.Space.l)
        .mbCard(lift: .flat)
    }
}

struct StartupPageView: View {
    @Environment(GameStore.self) var store
    @Environment(OnlineSession.self) private var online
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var market = StartupMarketStore.shared
    var startupID: String
    @State private var sheet: StartupSheet?
    @State private var loadingOffers = true
    @State private var escrowInfo = false

    var body: some View {
        let found = market.service.startup(startupID)
        Group {
            if let s = found, let e = store.engine {
                ScrollView {
                    content(s, e)
                        .padding(.horizontal, MB.Space.l).padding(.vertical, MB.Space.m)
                        .frame(maxWidth: 640).frame(maxWidth: .infinity)
                }
                .scrollIndicators(.hidden)
            } else {
                MBEmptyState(drawing: .nothingYet, title: "This startup is gone.", actionTitle: "Back") { dismiss() }
            }
        }
        .mbScreen(title: found?.name ?? "Startup", subtitle: found.map { "\($0.trade) \u{00B7} \(StartupText.stageName($0))" } ?? "", showsBack: true)
        .mbSheet(item: $sheet, title: "", detent: .fit) { (s: StartupSheet) in StartupSheetContent(sheet: s).environment(store).environment(online) }
        .mbSheet(isPresented: $escrowInfo, title: "Escrow", detent: .fit) {
            Text("If a stage does not reach its milestone in \(CrowdStartupRules.stageDeadlineWeeks) weeks, or the startup fails first, the money in escrow goes back to the investors.")
                .mbText(.body).fixedSize(horizontal: false, vertical: true)
        }
        .task {
            await market.loadOffers(startupID: startupID)
            loadingOffers = false
        }
    }

    @ViewBuilder private func content(_ s: CrowdStartup, _ e: GameEngine) -> some View {
        let cur: Currency = e.homeCurrency
        let today: Int = StartupMarketStore.today(e)
        let mine: Bool = StartupMarketStore.isMine(s)
        let hold: CrowdHolding? = market.service.myHoldings().first { $0.startupID == s.id }
        let viral: Bool = s.viral(today: today)
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if viral { MBStatusPill(text: "Viral", state: .live) }
            if !s.pitch.isEmpty { Text(s.pitch).mbText(.body).fixedSize(horizontal: false, vertical: true) }
            StartupCardBlock(title: "The plan") { planRows(s, cur) }
            StartupCardBlock(title: "Raised so far") {
                Text(StartupText.raiseWords(s)).mbText(.body)
                Capsule().fill(MB.well).frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { geo in Capsule().fill(MB.brassHi).frame(width: geo.size.width * StartupText.fraction(s)) }
                    }
                Text(s.escrowHeld > 0 ? "\(cur.tidyShort(s.escrowHeld)) is waiting in escrow." : "Nothing is waiting in escrow.").mbText(.caption, color: MB.inkSoft)
                if viral {
                    Text("Many players invested in a short time. More people see it; that is all it changes.").mbText(.caption, color: MB.inkSoft)
                }
            }
            StartupCardBlock(title: "The founder") { founderRow(s, cur, mine: mine) }
            StartupCardBlock(title: "Escrow milestones") { escrow(s, cur) }
            if let h = hold { holding(s, h, cur, today) }
            actions(s, mine: mine, held: hold != nil, e)
        }
    }

    private func planRows(_ s: CrowdStartup, _ cur: Currency) -> some View {
        let p: CrowdStartupRules.Plan = s.plan
        return VStack(alignment: .leading, spacing: 0) {
            MBRowStack {
                MBRow(title: "Plan cost") { MBMoney(amount: p.cost, currency: cur) }
                MBRow(title: "The founder puts in") { MBMoney(amount: p.founderPutIn, currency: cur) }
                MBRow(title: "Investors are asked for") { MBMoney(amount: p.investorTarget, currency: cur) }
                if let st = s.openStage {
                    MBRow(title: "Stage \(st + 1): \(CrowdStartupRules.stageNames[st].lowercased())") {
                        MBMoney(amount: CrowdStartupRules.stageTarget(p, stage: st), currency: cur)
                    }
                    MBRow(title: "Price of 1% now") { MBMoney(amount: CrowdStartupRules.pricePerPercent(p, stage: st), currency: cur) }
                }
            }
            Text("The price is set by a fixed rule: the plan cost times a multiple that grows with each stage. The founder cannot change it.")
                .mbText(.caption, color: MB.inkSoft).padding(.top, MB.Space.s)
        }
    }

    @ViewBuilder private func founderRow(_ s: CrowdStartup, _ cur: Currency, mine: Bool) -> some View {
        let row = MBRow(title: s.founderName,
                        subtitle: CrowdStartupRules.recordWords(exits: s.founderExits, fails: s.founderFails) + " \u{00B7} puts in \(cur.tidyShort(s.plan.founderPutIn)) of their own money",
                        chevron: !mine) {
            MBPortrait(face: nil, name: s.founderName, mood: nil, size: .s, label: s.founderName, ring: .none)
        }
        if mine {
            row
        } else {
            NavigationLink { PlayerProfileView(playerID: s.founderID, knownName: s.founderName) } label: { row }
                .buttonStyle(MBRowButtonStyle())
        }
    }

    private func escrow(_ s: CrowdStartup, _ cur: Currency) -> some View {
        let stages: [EscrowTrack.Stage] = (0..<3).map { (i: Int) -> EscrowTrack.Stage in
            let target: Double = CrowdStartupRules.stageTarget(s.plan, stage: i)
            return EscrowTrack.Stage(id: i, name: CrowdStartupRules.milestoneNames[i], value: target > 0 ? min(1, s.raised(stage: i) / target) : 0,
                                     releases: "Releases \(cur.tidyShort(target))", soFar: "\(cur.tidyShort(s.raised(stage: i))) in so far")
        }
        return EscrowTrack(stages: stages, milestones: s.milestones, seenKey: "escrow.\(s.id)") { escrowInfo = true }
    }

    private func holding(_ s: CrowdStartup, _ h: CrowdHolding, _ cur: Currency, _ today: Int) -> some View {
        let value: Double = s.status == .failed ? 0 : CrowdStartupRules.fairPrice(s, percent: h.percent)
        let locked: Bool = today < h.lockedUntil()
        let inEscrow: Double = s.investments.filter { $0.investorID == CrowdStartups.me && !$0.released && !$0.refunded }.reduce(0) { $0 + $1.amount }
        let gain: Double = value - h.paid
        return StartupCardBlock(title: "Your holding") {
            MBRow(title: String(format: "%.1f%% of %@", h.percent, s.name), subtitle: "Paid \(cur.tidyShort(h.paid))") {
                VStack(alignment: .trailing, spacing: MB.Space.xs) {
                    MBMoney(amount: value, currency: cur)
                    MBPill(text: (gain >= 0 ? "+" : "\u{2212}") + cur.tidyShort(abs(gain)), direction: gain > 0 ? .up : gain < 0 ? .down : .flat)
                }
            }
            Text("Worth about \(cur.tidyShort(value)) by assets and recent profit.").mbText(.caption, color: MB.inkSoft)
            if inEscrow > 0 { Text("\(cur.tidyShort(inEscrow)) of it is still in escrow.").mbText(.caption, color: MB.inkSoft) }
            if market.offered(startupID: s.id) > 0 {
                Text(String(format: "%.1f%% is on offer to other players.", market.offered(startupID: s.id))).mbText(.caption, color: MB.inkSoft)
            }
            Text(locked ? "Locked: you can resell in \(max(1, (h.lockedUntil() - today + 6) / 7)) game weeks." : "The lock-up is over; you can resell.")
                .mbText(.caption, color: locked ? MB.caution : MB.inkSoft)
        }
    }

    @ViewBuilder private func actions(_ s: CrowdStartup, mine: Bool, held: Bool, _ e: GameEngine) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if mine {
                Text("This is your startup. You cannot invest in it, and nobody linked to you can either.").mbText(.caption, color: MB.inkSoft)
            } else {
                Button("Invest") { sheet = .invest(s.id) }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(s.openStage == nil)
                    .accessibilityIdentifier("startup-invest")
                if s.openStage == nil { Text("No stage is open.").mbText(.caption, color: MB.inkSoft) }
            }
            if held {
                if market.offered(startupID: s.id) > 0 {
                    Button("Take your shares off offer") {
                        Task { @MainActor in
                            switch await market.cancelOffer(store, startupID: s.id) {
                            case .done(let w): store.show(w, tone: "good")
                            case .refused(let w): store.show(w, tone: "warn")
                            }
                        }
                    }
                    .buttonStyle(MBQuietButtonStyle()).disabled(market.busy).accessibilityIdentifier("startup-unoffer")
                } else {
                    Button("Sell shares") { sheet = .sell(s.id) }
                        .buttonStyle(MBSecondaryButtonStyle(size: .regular)).accessibilityIdentifier("startup-sell")
                }
            }
            if loadingOffers && !mine {
                MBSkeletonCard(kind: .strip)
            } else {
                let offers: [StartupShareOffer] = mine ? [] : market.service.offers(startupID: s.id)
                if !offers.isEmpty {
                    Text("Shares for sale by other players").mbText(.overline, color: MB.inkSoft).padding(.top, MB.Space.s)
                    MBRowStack {
                        ForEach(offers) { (o: StartupShareOffer) in
                            MBRow(title: String(format: "%.1f%% from %@", o.percent, o.sellerName), subtitle: "Price \(e.homeCurrency.tidyShort(o.price))") {
                                MBChip(title: "Buy") { sheet = .buy(o.id) }
                            }
                        }
                    }
                }
            }
        }
    }
}
