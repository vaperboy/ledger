import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct RecordBan: Equatable, Sendable, Identifiable {
    let id: Int
    let title: String
    let until: Int?
    let untilText: String?
}

struct RecordFact: Equatable, Sendable, Identifiable {
    let id: Int
    let label: String
    let value: String
}

struct RecordCase: Equatable, Sendable, Identifiable {
    let id: Int
    let number: String
    let offence: String
    let summary: String
    let grave: Bool
    let quashed: Bool
    let fine: Double
    let decided: String
    let bans: [RecordFact]
    let tradeUntil: Int?
    let officeUntil: Int?
    let voteUntil: Int?
}

struct RecordWatch: Equatable, Sendable, Identifiable {
    let id: Int
    let name: String
    let offence: String
    let summary: String
    let listed: String
}

struct RecordSummary: ScreenSummary {
    let week: Int
    let saveID: String
    let bans: [RecordBan]
    let cases: [RecordCase]
    let standing: Int
    let watchlist: [RecordWatch]

    static func make(_ e: GameEngine, _ r: WorldRead) -> RecordSummary {
        let justice: Justice = r.world.justice
        let own: [PlayerConviction] = justice.own(r.account)
        let scopes: [(String, Justice.Scope)] = [("Trading", .trade), ("Standing for office", .office), ("Voting", .vote)]
        let bans: [RecordBan] = scopes.enumerated().map { (i: Int, row: (String, Justice.Scope)) -> RecordBan in
            let ends: [Int] = own.compactMap { (c: PlayerConviction) -> Int? in
                guard !c.quashed else { return nil }
                switch row.1 { case .trade: return c.tradeBanUntil; case .office: return c.officeBanUntil; case .vote: return c.voteBanUntil }
            }
            let end: Int? = ends.max()
            let on: Bool = justice.barred(r.account, row.1, week: r.week)
            let until: Int? = on ? end : nil
            return RecordBan(id: i, title: row.0, until: until, untilText: until.map { CivicWords.date($0) })
        }
        func banText(_ until: Int, _ c: PlayerConviction) -> String {
            if c.quashed { return "Ended, conviction quashed" }
            return until > r.week ? "Until \(CivicWords.date(until))" : "Served"
        }
        let cases: [RecordCase] = own.map { (c: PlayerConviction) -> RecordCase in
            var facts: [RecordFact] = []
            if let t = c.tradeBanUntil { facts.append(RecordFact(id: 0, label: "Trading ban", value: banText(t, c))) }
            if let o = c.officeBanUntil { facts.append(RecordFact(id: 1, label: "Office ban", value: banText(o, c))) }
            if let v = c.voteBanUntil { facts.append(RecordFact(id: 2, label: "Voting ban", value: banText(v, c))) }
            return RecordCase(
                id: c.id, number: "Case No. " + String(format: "%04d", c.id), offence: CivicWords.offence(c.kind), summary: c.summary,
                grave: c.grave, quashed: c.quashed, fine: c.fine, decided: CivicWords.date(c.week), bans: facts,
                tradeUntil: c.quashed ? nil : c.tradeBanUntil, officeUntil: c.quashed ? nil : c.officeBanUntil, voteUntil: c.quashed ? nil : c.voteBanUntil
            )
        }
        let watch: [RecordWatch] = justice.watchlist.map { (w: WatchlistEntry) -> RecordWatch in
            RecordWatch(id: w.id, name: r.shown(w.name, account: w.account), offence: CivicWords.offence(w.kind), summary: w.summary, listed: "Listed " + CivicWords.date(w.week))
        }
        return RecordSummary(week: r.week, saveID: GameStore.saveID(e.state), bans: bans, cases: cases, standing: justice.count(r.account), watchlist: watch)
    }
}

struct RecordScreen: View {
    enum Tab: Int, Hashable { case mine, watch }

    var e: GameEngine
    var r: WorldRead
    var back: () -> Void
    @Environment(GameStore.self) var store
    @State private var tab: Tab = .mine
    @State private var fresh: Set<Int> = []
    @State private var newlyQuashed: Set<Int> = []
    @State private var entered = true
    @State private var settled = true

    private var summary: RecordSummary {
        store.summary("world.record") { (g: GameEngine) -> RecordSummary in RecordSummary.make(g, r) } ?? RecordSummary.make(e, r)
    }

    var body: some View {
        let s: RecordSummary = summary
        return VStack(spacing: MB.Space.gutter) {
            WorldBackRow(action: back)
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.m)
            MBSegmented(selection: $tab, items: [Tab.mine, Tab.watch], title: { (t: Tab) -> String in t == .mine ? "My record" : "Watchlist" }, style: .tabs, label: "Record view")
                .padding(.horizontal, MB.Space.page)
            MBPager(items: [Tab.mine, Tab.watch], selection: $tab) { (t: Tab) in
                MBScroll {
                    if t == .mine { mine(s) } else { watch(s) }
                }
            }
        }
        .accessibilityIdentifier("world-record")
        .mbScreen(title: "Record", subtitle: "Convictions and the public watchlist", accent: MBAccent.docket, showsBack: false)
        .task(id: s.saveID + String(s.cases.count) + String(s.cases.filter(\.quashed).count)) { markSeen(s) }
    }

    private func markSeen(_ s: RecordSummary) {
        let key: String = "world.casesSeen." + s.saveID
        var seen: [Int: Bool] = [:]
        if let data = UserDefaults.standard.data(forKey: key), let decoded = try? JSONDecoder().decode([Int: Bool].self, from: data) { seen = decoded }
        let hadAny: Bool = UserDefaults.standard.data(forKey: key) != nil
        let isFresh: Set<Int> = hadAny ? Set(s.cases.filter { seen[$0.id] == nil }.map(\.id)) : []
        let isQuashed: Set<Int> = Set(s.cases.filter { $0.quashed && seen[$0.id] == false }.map(\.id))
        if !isFresh.isEmpty || !isQuashed.isEmpty {
            fresh = isFresh
            newlyQuashed = isQuashed
            entered = false
            settled = isQuashed.isEmpty
            withAnimation(MBMotion.enter) { entered = true }
            withAnimation(MBMotion.fade.delay(MBMotion.quick * MBMotion.speed)) { settled = true }
        }
        var next: [Int: Bool] = [:]
        for c in s.cases { next[c.id] = c.quashed }
        if let data = try? JSONEncoder().encode(next) { UserDefaults.standard.set(data, forKey: key) }
    }

    private func mine(_ s: RecordSummary) -> some View {
        VStack(spacing: MB.Space.gutter) {
            bans(s)
            HStack {
                Text("Cases").mbText(.cardTitle, color: MB.ink)
                Spacer(minLength: MB.Space.s)
                Text("\(s.standing) standing").mbText(.caption, color: s.standing > 0 ? MB.loss : MB.inkSoft)
            }
            if s.cases.isEmpty {
                MBEmptyState(drawing: .check, title: "A clean record. No convictions stand against you.")
            } else {
                ForEach(s.cases) { (c: RecordCase) in caseCard(c) }
            }
            Text("Other players see only how many convictions stand against you. Only grave cases are named on the watchlist.")
                .mbText(.caption, color: MB.inkFaint).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func bans(_ s: RecordSummary) -> some View {
        VStack(spacing: 0) {
            ForEach(s.bans) { (b: RecordBan) in
                let before: Int? = settled ? nil : priorEnd(b, s)
                let shownUntil: Int? = before ?? b.until
                MBRow(title: b.title) {
                    if let u = shownUntil {
                        MBStatusPill(text: "Barred until \(CivicWords.date(u))", state: .bad)
                    } else {
                        MBStatusPill(text: "Free", state: .ok)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .mbCard()
    }

    private func priorEnd(_ b: RecordBan, _ s: RecordSummary) -> Int? {
        let ends: [Int] = s.cases.filter { newlyQuashed.contains($0.id) }.compactMap { (c: RecordCase) -> Int? in
            let q: Int? = b.id == 0 ? c.tradeUntil : b.id == 1 ? c.officeUntil : c.voteUntil
            return q
        }
        return ([b.until].compactMap { $0 } + ends.filter { $0 > s.week }).max()
    }

    private func caseCard(_ c: RecordCase) -> some View {
        let isFresh: Bool = fresh.contains(c.id)
        let isNewQuash: Bool = newlyQuashed.contains(c.id)
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            HStack {
                Text(c.number).mbText(.micro, color: MB.inkFaint).monospacedDigit()
                Spacer(minLength: MB.Space.s)
                if c.grave { MBStatusPill(text: "Grave", state: .bad) }
            }
            Text(c.offence).mbText(.cardTitle, color: MB.ink)
            Text(c.summary).mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            MBRow(title: "Decided") { Text(c.decided).mbText(.rowFigure, color: MB.ink).monospacedDigit() }
            MBRow(title: "Fine") {
                if c.fine > 0 { MBMoney(amount: c.fine, currency: r.cur, role: .rowFigure, kind: .amount) } else { Text("None").mbText(.rowFigure, color: MB.ink) }
            }
            ForEach(c.bans) { (f: RecordFact) in
                MBRow(title: f.label) { Text(f.value).mbText(.rowFigure, color: MB.ink).multilineTextAlignment(.trailing) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .overlay(alignment: .topTrailing) {
            if c.quashed {
                MBSeal(text: "Quashed", tone: .gold, feel: isNewQuash ? .sealThud : nil, cue: isNewQuash ? .stamp : nil)
                    .padding(.top, MB.Space.xl).padding(.trailing, MB.Space.l)
            } else if isFresh {
                MBSeal(text: "Guilty", tone: .alarm)
                    .padding(.top, MB.Space.xl).padding(.trailing, MB.Space.l)
                    .transition(.opacity)
            }
        }
        .opacity(c.quashed ? 0.8 : 1)
        .opacity(isFresh && !entered ? 0 : 1)
        .offset(y: isFresh && !entered ? 8 : 0)
    }

    private func watch(_ s: RecordSummary) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.gutter) {
            Text("Anyone convicted of a grave offence is named here. A conviction that is overturned removes the name.")
                .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            if s.watchlist.isEmpty {
                Text("No one is on the list.").mbText(.body, color: MB.inkSoft)
            } else {
                VStack(spacing: 0) {
                    ForEach(s.watchlist) { (w: RecordWatch) in
                        MBRow(title: w.name, subtitle: nil, leading: {
                            MBIconView(.person, size: MB.Icon.m, color: MB.inkSoft)
                                .frame(width: 36, height: 36)
                                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(MB.well))
                        }, trailing: { EmptyView() })
                        VStack(alignment: .leading, spacing: MB.Space.xxs) {
                            Text(w.offence).mbText(.caption, color: MB.loss)
                            Text(w.summary).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
                            Text(w.listed).mbText(.caption, color: MB.inkFaint)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, MB.Space.xl + MB.Space.m)
                        .padding(.bottom, MB.Space.m)
                    }
                }
                .frame(maxWidth: .infinity)
                .mbCard()
            }
        }
    }
}
