import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

enum GroupHomeTab: String, CaseIterable, Hashable {
    case overview = "Overview", projects = "Projects", people = "People", suppliers = "Suppliers"

    @MainActor static func shown(_ e: GameEngine) -> [GroupHomeTab] {
        allCases.filter { (t: GroupHomeTab) -> Bool in t != .projects || GroupProjectsTab.applies(e) }
    }
}

struct GroupHomeSummary: ScreenSummary {
    struct Waiting: Equatable, Sendable, Identifiable {
        var entity: GroupEntity
        var count: Int
        var id: String { entity.id }
    }

    var card: MBBankCardSummary
    var waiting: [Waiting]
    var totalWaiting: Int
    var trend: [Double]
    var profit: Double
    var staff: Int
    var companyCount: Int

    @MainActor static func make(_ e: GameEngine, list: [GroupEntity]) -> GroupHomeSummary {
        var waiting: [Waiting] = []
        var total: Int = 0
        for g in list {
            guard let key = e.boardKey(companyID: g.companyID) else { continue }
            let n: Int = e.boardOpenDecisions(key: key)
            if n > 0 { waiting.append(Waiting(entity: g, count: n)); total += n }
        }
        let hist: DayHistory = e.dayHistory
        let value: Double = e.netWorth.companies
        let vc = DayHistory.change(hist.companies, days: 30)
        let ov: TeamOverview = e.teamOverview()
        let staff: Int = ov.companies.reduce(0) { (a: Int, l: TeamOverview.CompanyLine) -> Int in a + l.staff }
        let profit: Double = list.reduce(0) { (a: Double, g: GroupEntity) -> Double in a + g.profit }
        let currency: Currency = e.homeCurrency
        let holder: String = e.state.player.name
        let label: String = e.state.loans.isEmpty ? "Group value" : "Group value before loans"
        let count: Int = list.count
        let card = MBBankCardSummary(
            label: label, amount: value, currency: currency, changeMonth: vc?.amount, changeWeek: nil,
            numberLine: "\(count) \(count == 1 ? "COMPANY" : "COMPANIES")  \u{2022}\u{2022}\u{2022}\u{2022}  GROUP",
            holder: holder, holderCaption: "HOLDER", expCaption: "EXP", expText: "",
            spoken: label + ", " + MBMoneyFormat.parts(value, currency: currency, signed: false, short: false).spoken)
        return GroupHomeSummary(card: card, waiting: waiting, totalWaiting: total, trend: Array(hist.companies.suffix(90)),
                                profit: profit, staff: staff, companyCount: count)
    }
}

struct GroupHome: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    @Binding var tab: GroupHomeTab
    var onAdd: () -> Void
    var onPick: (GroupEntity, GroupSection) -> Void

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let sum: GroupHomeSummary? = store.summary("groupHome") { (e: GameEngine) -> GroupHomeSummary in GroupHomeSummary.make(e, list: list) }
        let waiting: Int = sum?.totalWaiting ?? 0
        let tabs: [GroupHomeTab] = GroupHomeTab.shown(engine)
        VStack(spacing: MB.Space.s) {
            MBSegmented(selection: $tab, items: tabs, title: { (t: GroupHomeTab) -> String in t.rawValue }, style: .tabs, label: "Group sections",
                        identifier: { (t: GroupHomeTab) -> String in "group-home-tab-" + t.rawValue },
                        badges: waiting > 0 ? [GroupHomeTab.overview: waiting] : [:])
                .padding(.horizontal, MB.Space.page)
                .padding(.top, MB.Space.s)
            MBPager(items: tabs, selection: $tab) { (t: GroupHomeTab) in
                MBScroll { content(t, sum) }
            }
        }
    }

    @ViewBuilder private func content(_ t: GroupHomeTab, _ sum: GroupHomeSummary?) -> some View {
        switch t {
        case .overview:
            if let sum { GroupOverviewTab(engine: engine, summary: sum, onAdd: onAdd, onPick: onPick) }
        case .projects: GroupProjectsTab(engine: engine)
        case .people: GroupPeopleTab(engine: engine, onPick: onPick)
        case .suppliers: GroupSupplierDirectory(embedded: true)
        }
    }
}

struct GroupOverviewTab: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var summary: GroupHomeSummary
    var onAdd: () -> Void
    var onPick: (GroupEntity, GroupSection) -> Void

    var body: some View {
        VStack(spacing: MB.Space.gutter) {
            MBBankCard(summary: summary.card, style: .group, size: .group)
                .frame(maxWidth: .infinity)
                .id("group-top")
            figures
            GroupBrandLine(engine: engine)
            Button { MBHaptics.play(.tick); onAdd() } label: {
                HStack(spacing: MB.Space.s) {
                    MBIconView(.plus, size: 16, color: MB.brass)
                    Text("Add to group")
                }
            }
            .buttonStyle(MBSecondaryButtonStyle(size: .regular))
            .accessibilityIdentifier("group-add")
            .coachAnchor(.groupAdd)
            GroupStructureTab(engine: engine, onAdd: onAdd, onPick: onPick)
            decisions
            PartnerSharesSection(part: .decisions)
        }
    }

    private var figures: some View {
        let currency: Currency = summary.card.currency
        return VStack(spacing: MB.Space.s) {
            if summary.trend.count >= 2 {
                MBSparkline(points: summary.trend, tone: (summary.trend.last ?? 0) >= (summary.trend.first ?? 0) ? .gain : .loss)
                    .frame(height: 44)
                    .padding(MB.Space.l)
                    .frame(maxWidth: .infinity)
                    .mbCard()
            }
            HStack(spacing: MB.Space.s) {
                tile("Your account") {
                    MBRollingFigure(value: engine.state.accountBalance, currency: currency, role: .rowFigure)
                }
                tile("Profit this month") {
                    MBMoney(amount: summary.profit, currency: currency, role: .rowFigure, kind: .change)
                }
                tile("Staff") {
                    Text("\(summary.staff)").mbText(.rowFigure, color: MB.inkBright)
                }
            }
        }
    }

    private func tile<V: View>(_ label: String, @ViewBuilder _ value: () -> V) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption, color: MB.inkSoft).lineLimit(1)
            value().lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var decisions: some View {
        if !summary.waiting.isEmpty {
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Decisions waiting").mbText(.cardTitle, color: MB.inkBright)
                MBRowStack {
                    ForEach(summary.waiting) { (w: GroupHomeSummary.Waiting) in
                        Button { MBHaptics.play(.tick); onPick(w.entity, .board) } label: {
                            MBRow(title: "\(w.count) board \(w.count == 1 ? "decision" : "decisions")", subtitle: w.entity.name,
                                  leading: { MBIconView(.boardTable, size: 20, color: MB.brass) },
                                  trailing: { MBBadge(count: w.count) })
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier("group-needs-\(w.entity.id)")
                    }
                }
                .padding(.horizontal, MB.Space.l)
                .mbCard()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

struct GroupPeopleSummary: ScreenSummary {
    enum Open: Equatable, Sendable {
        case none
        case manager(Int)
        case slot(Int, String)
        case entity(GroupEntity, GroupSection)
    }

    struct Line: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var title: String
        var wage: String?
        var face: String?
        var open: Open
    }

    struct Block: Equatable, Sendable, Identifiable {
        var entity: GroupEntity
        var staff: Int
        var wages: String
        var lines: [Line]
        var id: String { entity.id }
    }

    var staff: Int
    var managers: Int
    var wages: String
    var office: [Line]
    var showPosts: Bool
    var blocks: [Block]

    @MainActor static func make(_ e: GameEngine, list: [GroupEntity]) -> GroupPeopleSummary {
        let ov: TeamOverview = e.teamOverview()
        let cur: Currency = e.homeCurrency
        func short(_ v: Double) -> String { cur.short(v).tidyMoney }
        var faces: [Int: String] = [:]
        var byName: [String: String] = [:]
        for (id, p) in e.state.people {
            faces[id] = p.faceKey
            if byName[p.name] == nil { byName[p.name] = p.faceKey }
        }
        func face(_ id: Int?) -> String? { id.flatMap { (i: Int) -> String? in faces[i] } }
        func authority(_ l: TeamOverview.CompanyLine) -> String? {
            switch l.authority {
            case 0: return "Asks you first"
            case 1: return "Within your limits"
            case 2: return "Full control"
            default: return nil
            }
        }
        func memberLine(_ m: TeamOverview.Member, _ g: GroupEntity?) -> Line {
            var open: Open = .none
            if let g {
                if let c = m.companyID, m.id.hasPrefix("slot-\(c)-") { open = .slot(c, String(m.id.dropFirst("slot-\(c)-".count))) } else { open = .entity(g, .overview) }
            }
            return Line(id: "group-staff-\(m.id)", name: m.name, title: m.role, wage: m.monthlyWage > 0 ? short(m.monthlyWage) : nil, face: face(m.personID), open: open)
        }
        let staff: Int = ov.companies.reduce(0) { (a: Int, l: TeamOverview.CompanyLine) -> Int in a + l.staff }
        let managers: Int = ov.companies.filter { (l: TeamOverview.CompanyLine) -> Bool in l.managerTitle != nil }.count + ov.members.count
        let wages: Double = ov.companies.reduce(0) { (a: Double, l: TeamOverview.CompanyLine) -> Double in a + l.monthlyWages }
            + ov.members.reduce(0) { (a: Double, m: TeamOverview.Member) -> Double in a + m.monthlyWage }
        let office: [Line] = ov.members.filter { (m: TeamOverview.Member) -> Bool in m.companyID == nil && m.chainID == nil && m.id != "md" }
            .map { (m: TeamOverview.Member) -> Line in memberLine(m, nil) }
        var issues: [Int: Int] = [:]
        for i in ov.issues where i.beyondAuthority { if let id = i.companyID { issues[id, default: 0] += 1 } }
        var blocks: [Block] = []
        for g in list {
            let ids: Set<Int> = Set(g.isChain ? g.members : [g.companyID])
            let companies: [TeamOverview.CompanyLine] = ov.companies.filter { (l: TeamOverview.CompanyLine) -> Bool in ids.contains(l.id) }
            let execs: [TeamOverview.Member] = ov.members.filter { (m: TeamOverview.Member) -> Bool in
                if m.id.hasPrefix("slot-") { return m.companyID.map { (c: Int) -> Bool in ids.contains(c) } ?? false }
                return g.chainID != nil && m.chainID == g.chainID
            }
            let seats: [ManagerModel.Seat] = e.boardKey(companyID: g.companyID).map { (k: String) -> [ManagerModel.Seat] in e.boardSeats(key: k) } ?? []
            guard !companies.isEmpty || !execs.isEmpty || !seats.isEmpty else { continue }
            var lines: [Line] = execs.map { (m: TeamOverview.Member) -> Line in memberLine(m, g) }
            for l in companies {
                let managerID: Int? = e.state.company(l.id)?.managerID
                let boss: String? = managerID == nil && l.managerTitle != nil ? byName[l.managedBy] : nil
                var parts: [String] = [l.name, l.managerTitle ?? "You run it"]
                if let n = issues[l.id], n > 0 { parts.append("\(n) passed up to you") } else if l.managerTitle != nil, let a = authority(l) { parts.append(a) }
                lines.append(Line(id: "group-who-\(l.id)", name: l.managerTitle == nil ? e.state.player.name : l.managedBy,
                                  title: parts.joined(separator: " \u{00B7} "), wage: "\(l.staff) staff", face: face(managerID) ?? boss,
                                  open: managerID.map { (m: Int) -> Open in .manager(l.id) } ?? .none))
            }
            for s in seats {
                let p = e.state.people[s.id]
                lines.append(Line(id: "group-seat-\(g.id)-\(s.id)", name: p?.name ?? s.title, title: s.title + " \u{00B7} board", wage: nil, face: p?.faceKey, open: .entity(g, .board)))
            }
            let blockStaff: Int = companies.reduce(0) { (a: Int, l: TeamOverview.CompanyLine) -> Int in a + l.staff }
            let blockWages: Double = companies.reduce(0) { (a: Double, l: TeamOverview.CompanyLine) -> Double in a + l.monthlyWages }
                + execs.reduce(0) { (a: Double, m: TeamOverview.Member) -> Double in a + m.monthlyWage }
            blocks.append(Block(entity: g, staff: blockStaff, wages: short(blockWages), lines: lines))
        }
        return GroupPeopleSummary(staff: staff, managers: managers, wages: short(wages), office: office,
                                  showPosts: ov.groupOffice.established || !e.groupManagingDirector.isNull, blocks: blocks)
    }
}

struct GroupPeopleTab: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var onPick: (GroupEntity, GroupSection) -> Void
    @State private var sheet: StaffSheet?
    @State private var candidates: [String: [Int]] = [:]
    @State private var spread: Set<String> = []

    enum StaffSheet: Identifiable, Hashable {
        case manager(Int), slot(Int, String)
        var id: String {
            switch self {
            case .manager(let c): return "m\(c)"
            case .slot(let c, let s): return "s\(c):\(s)"
            }
        }
    }

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let sum: GroupPeopleSummary? = store.summary("groupPeople") { (e: GameEngine) -> GroupPeopleSummary in GroupPeopleSummary.make(e, list: list) }
        VStack(spacing: MB.Space.gutter) {
            if let sum {
                HStack(spacing: MB.Space.s) {
                    stat("Staff", "\(sum.staff)")
                    stat("Managers", "\(sum.managers)")
                    stat("Wages a month", sum.wages)
                }
                .coachAnchor(.groupPeople)
                if sum.showPosts { ExecutivePosts(engine: engine, chainID: nil) }
                if !sum.office.isEmpty {
                    block(title: "Group office", trailing: nil, lines: sum.office, strip: nil)
                }
                ForEach(sum.blocks) { (b: GroupPeopleSummary.Block) in
                    block(title: b.entity.name, trailing: "\(b.staff) staff \u{00B7} \(b.wages) a month", lines: b.lines, strip: b.id)
                }
            }
        }
        .mbSheet(item: $sheet) { (s: StaffSheet) in
            Group {
                switch s {
                case .manager(let c):
                    ManagerSheet(companyID: c, candidates: binding(s.id))
                case .slot(let c, let slot):
                    TeamSlotSheet(companyID: c, slotID: slot, candidates: binding(s.id))
                }
            }
            .environment(store)
        }
    }

    private func binding(_ key: String) -> Binding<[Int]> {
        Binding(get: { candidates[key] ?? [] }, set: { candidates[key] = $0 })
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.xs) {
            Text(label).mbText(.caption, color: MB.inkSoft).lineLimit(1)
            Text(value).mbText(.rowFigure, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(MB.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard()
        .accessibilityElement(children: .combine)
    }

    private func block(title: String, trailing: String?, lines: [GroupPeopleSummary.Line], strip: String?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.cardTitle, color: MB.inkBright).lineLimit(1)
                    if let trailing { Text(trailing).mbText(.caption, color: MB.inkSoft).lineLimit(1) }
                }
                Spacer(minLength: MB.Space.s)
                if let strip { staffStrip(strip, lines) }
            }
            MBRowStack {
                ForEach(lines) { (l: GroupPeopleSummary.Line) in line(l) }
            }
        }
        .padding(MB.Space.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbCard(lift: .flat)
    }

    private func staffStrip(_ id: String, _ lines: [GroupPeopleSummary.Line]) -> some View {
        let open: Bool = spread.contains(id)
        let shown: [GroupPeopleSummary.Line] = Array(lines.prefix(8))
        let extra: Int = lines.count - shown.count
        return Button {
            MBHaptics.play(.tick)
            withAnimation(MBMotion.enter) {
                if open { spread.remove(id) } else { spread.insert(id) }
            }
        } label: {
            HStack(spacing: open ? 4 : -10) {
                ForEach(shown) { (l: GroupPeopleSummary.Line) in
                    MBPortrait(face: l.face.map { (k: String) -> MBArtKey in .face(k) }, name: l.name, mood: nil, size: .xs, label: l.name, ring: .none)
                }
                if extra > 0 { Text("+\(extra)").mbText(.micro, color: MB.inkSoft).padding(.leading, open ? 0 : 14) }
            }
        }
        .buttonStyle(MBPressStyle())
        .accessibilityLabel("\(lines.count) people")
    }

    @ViewBuilder private func line(_ l: GroupPeopleSummary.Line) -> some View {
        let row = MBRow(title: l.name, subtitle: l.title, chevron: l.open != .none,
                        leading: { MBPortrait(face: l.face.map { (k: String) -> MBArtKey in .face(k) }, name: l.name, mood: nil, size: .s, label: l.name, ring: .none) },
                        trailing: { if let w = l.wage { Text(w).mbText(.rowFigure, color: MB.ink) } })
        if l.open == .none {
            row.accessibilityIdentifier(l.id)
        } else {
            Button { MBHaptics.play(.tick); perform(l.open) } label: { row }
                .buttonStyle(MBRowButtonStyle())
                .accessibilityIdentifier(l.id)
        }
    }

    private func perform(_ o: GroupPeopleSummary.Open) {
        switch o {
        case .none: break
        case .manager(let c): sheet = .manager(c)
        case .slot(let c, let s): sheet = .slot(c, s)
        case .entity(let g, let s): onPick(g, s)
        }
    }
}
