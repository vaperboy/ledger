import SwiftUI
import GameCore
import Businesses
import Simulation
import Countries

enum GroupPage: Hashable, Identifiable {
    case people, work, brand, structure
    case more([Int])

    var id: Self { self }
}

struct GroupHomeSummary: ScreenSummary {
    struct Waiting: Equatable, Sendable, Identifiable {
        var entity: GroupEntity
        var count: Int
        var id: String { entity.id }
    }

    var waiting: [Waiting]
    var totalWaiting: Int
    var trend: [Double]
    var profit: Double
    var staff: Int
    var companies: Int
    var offers: Int
    var jobs: Int
    var change: HistoryChange?

    @MainActor static func make(_ e: GameEngine, list: [GroupEntity]) -> GroupHomeSummary {
        var waiting: [Waiting] = []
        var total: Int = 0
        for g in list {
            guard let key = e.boardKey(companyID: g.companyID) else { continue }
            let n: Int = e.boardOpenDecisions(key: key)
            if n > 0 { waiting.append(Waiting(entity: g, count: n)); total += n }
        }
        let hist: DayHistory = e.dayHistory
        let ov: TeamOverview = e.teamOverview()
        let staff: Int = ov.companies.reduce(0) { (a: Int, l: TeamOverview.CompanyLine) -> Int in a + l.staff }
        let profit: Double = list.reduce(0) { (a: Double, g: GroupEntity) -> Double in a + g.profit }
        let offers: Int = GroupDealsSummary.make(e, memberIDs: list.map { (g: GroupEntity) -> Int in g.companyID }).asks.count
        return GroupHomeSummary(waiting: waiting, totalWaiting: total, trend: Array(hist.companies.suffix(30)),
                                profit: profit, staff: staff, companies: list.count, offers: offers,
                                jobs: ProjectBoardRows.active(e).count, change: e.companiesChange(days: 30))
    }
}

struct GroupHome: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var onAdd: () -> Void
    var onPick: (GroupEntity, GroupSection) -> Void
    var onPage: (GroupPage) -> Void
    @State private var spread = false

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let sum: GroupHomeSummary? = store.summary("groupHome") { (e: GameEngine) -> GroupHomeSummary in GroupHomeSummary.make(e, list: list) }
        let background: String = PlayerLook.equippedBackgroundID()
        let look: PlayerLook = PlayerLook.forBackground(id: background)
        VStack(spacing: 0) {
            header(sum)
                .id("group-top")
            MBScroll(lazy: false) {
                LookPanel(look: look) { panel(list, sum, look) }
                    .padding(.horizontal, -MB.Space.page)
            }
        }
        .mbClearsTabBar()
        .background(LookBackdrop(backgroundID: background))
    }

    private func header(_ sum: GroupHomeSummary?) -> some View {
        let currency: Currency = engine.homeCurrency
        let change: HistoryChange? = sum?.change
        let changeText: String = change.map { (c: HistoryChange) -> String in
            ChangeWords.line(currency.compact(abs(c.amount)), amount: c.amount, days: c.days)
        } ?? ""
        return HStack(alignment: .bottom, spacing: MB.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                GroupNameButton(name: engine.groupName)
                VStack(alignment: .leading, spacing: 0) {
                    Text(currency.amount(engine.netWorth.companies))
                        .mbText(.dashFigure, color: .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    if !changeText.isEmpty { Text(changeText).mbText(.body, color: .white).fixedSize(horizontal: false, vertical: true) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("group-value")
            }
            .mbPictureText()
            Spacer(minLength: MB.Space.s)
            Button {
                MBHaptics.play(.tick)
                onAdd()
            } label: {
                MBIconView(.plus, size: MB.Icon.l, color: PlayerLook.current(store).accentInk)
                    .frame(width: 52, height: 52)
                    .background(Circle().fill(PlayerLook.current(store).accent))
                    .contentShape(Circle())
            }
            .buttonStyle(MBScalePressStyle(scale: 0.94))
            .accessibilityLabel("Add to group")
            .accessibilityIdentifier("group-add")
        }
        .padding(.horizontal, MB.Space.page)
        .padding(.top, MB.Space.s)
        .padding(.bottom, MB.Space.l)
    }

    private func panel(_ list: [GroupEntity], _ sum: GroupHomeSummary?, _ look: PlayerLook) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if !list.isEmpty {
                GroupTreemap(blocks: blocks(list), height: 296,
                             open: { (b: GroupBlock) in if let g = list.first(where: { $0.id == b.entityID }) { onPick(g, .overview) } },
                             openRest: { (ids: [Int]) in onPage(.more(ids)) })
                    .coachAnchor(.groupCard)
                Text("The bigger the block, the more it is worth").mbText(.caption, color: look.soft)
            }
            if list.count < 2 {
                MBEmptyState(drawing: .emptyGroup, title: "One company so far. Found or buy another and it joins your group here.",
                             actionTitle: "Add to group", action: onAdd)
                    .mbCard()
                    .accessibilityIdentifier("empty-group")
            }
            if let sum {
                decisions(sum, look)
                rows(sum, look)
                results(sum, look)
            }
            PartnerSharesSection(part: .decisions)
        }
    }

    private func blocks(_ list: [GroupEntity]) -> [GroupBlock] {
        let currency: Currency = engine.homeCurrency
        return list.map { (g: GroupEntity) -> GroupBlock in
            let style: (theme: String, badge: String) = engine.companyStyle(companyID: g.companyID)
            return GroupBlock(id: g.companyID, entityID: g.id, name: g.name, tradeID: engine.state.company(g.companyID)?.type ?? "",
                       hue: style.theme, mark: style.badge, logoID: engine.companyLogoID(companyID: g.companyID),
                       backdropID: engine.companyBackdrop(companyID: g.companyID),
                       value: g.value, valueText: currency.compact(g.value), profit: g.profit, profitText: currency.change(g.profit, compact: true))
        }
    }

    @ViewBuilder private func decisions(_ sum: GroupHomeSummary, _ look: PlayerLook) -> some View {
        if !sum.waiting.isEmpty {
            Button {
                MBHaptics.play(.tick)
                if sum.waiting.count == 1, let only = sum.waiting.first {
                    onPick(only.entity, .board)
                } else {
                    withAnimation(MBMotion.enter) { spread.toggle() }
                }
            } label: {
                HStack(spacing: MB.Space.s) {
                    Text("\(sum.totalWaiting) \(sum.totalWaiting == 1 ? "decision waits" : "decisions wait") for the board")
                        .mbText(.button, color: look.accentInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: MB.Space.s)
                    MBIconView(.chevron, size: 14, color: look.accentInk)
                        .rotationEffect(.degrees(spread ? 90 : 0))
                }
                .padding(.horizontal, MB.Space.l)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(RoundedRectangle(cornerRadius: MB.Radius.card, style: .continuous).fill(look.accent))
                .contentShape(Rectangle())
            }
            .buttonStyle(MBPressStyle())
            .accessibilityIdentifier("group-decisions")
            if spread {
                ForEach(sum.waiting) { (w: GroupHomeSummary.Waiting) in
                    GroupLinkRow(title: "\(w.count) board \(w.count == 1 ? "decision" : "decisions")", detail: w.entity.name, look: look,
                                 identifier: "group-needs-\(w.entity.id)") { onPick(w.entity, .board) }
                }
            }
        }
    }

    private func rows(_ sum: GroupHomeSummary, _ look: PlayerLook) -> some View {
        VStack(spacing: 0) {
            GroupLinkRow(title: "People", detail: "\(sum.staff) staff", look: look, identifier: "group-home-tab-People") { onPage(.people) }
            if GroupProjectsTab.applies(engine) {
                GroupLinkRow(title: "Work", detail: sum.jobs == 1 ? "1 job going" : "\(sum.jobs) jobs going", look: look,
                             identifier: "group-home-tab-Work") { onPage(.work) }
            }
            GroupLinkRow(title: "Brand and franchise", detail: sum.offers == 0 ? BrandWords.label(score: engine.groupBrandValue().score) : (sum.offers == 1 ? "1 offer" : "\(sum.offers) offers"),
                         look: look, identifier: "group-brand") { onPage(.brand) }
            if sum.companies > 1 {
                GroupLinkRow(title: "Who owns what", detail: "", look: look, identifier: "group-structure") { onPage(.structure) }
            }
        }
    }

    private func results(_ sum: GroupHomeSummary, _ look: PlayerLook) -> some View {
        let currency: Currency = engine.homeCurrency
        let low: Double = sum.trend.min() ?? 0
        let high: Double = sum.trend.max() ?? 0
        return VStack(alignment: .leading, spacing: MB.Space.m) {
            MBFigureList(rows: [
                MBFigureItem(label: "Estimated profit this month", value: currency.change(sum.profit, compact: true), tint: MB.change(sum.profit)),
                MBFigureItem(label: "Companies", value: "\(sum.companies)"),
            ], more: sum.trend.count >= 2 ? [MBFigureItem(label: "Lowest in \(sum.trend.count) days", value: currency.compact(low)),
                                            MBFigureItem(label: "Highest in \(sum.trend.count) days", value: currency.compact(high))] : [],
                         identifier: "group-figures")
            if low < high {
                VStack(alignment: .leading, spacing: MB.Space.s) {
                    Text("Group value, last \(sum.trend.count) days").mbText(.cardTitle, color: look.ink)
                    MBSparkline(points: sum.trend, tone: (sum.trend.last ?? 0) >= (sum.trend.first ?? 0) ? .gain : .loss,
                                spoken: "Low \(currency.compact(low)), high \(currency.compact(high))")
                        .frame(height: 44)
                }
                .accessibilityIdentifier("group-value-chart")
            }
        }
    }
}

struct GroupLinkRow: View {
    let title: String
    let detail: String
    let look: PlayerLook
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button {
            MBHaptics.play(.tick)
            action()
        } label: {
            HStack(spacing: MB.Space.s) {
                Text(title).mbText(.name, color: look.ink).multilineTextAlignment(.leading)
                Spacer(minLength: MB.Space.s)
                Text(detail).mbText(.body, color: look.soft).multilineTextAlignment(.trailing)
                MBIconView(.chevron, size: 14, color: look.soft)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .overlay(alignment: .bottom) { Rectangle().fill(look.line).frame(height: 1) }
        .accessibilityIdentifier(identifier)
    }
}

struct GroupBrandPage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let franchisors: [GroupEntity] = list.filter { (g: GroupEntity) -> Bool in engine.isFranchisor(companyID: g.companyID) }
        LookPage(title: "Brand and franchise") {
            VStack(alignment: .leading, spacing: MB.Space.l) {
                GroupBrandLine(engine: engine)
                ForEach(franchisors) { (g: GroupEntity) in
                    VStack(alignment: .leading, spacing: MB.Space.s) {
                        Text(g.name).mbText(.cardTitle, color: MB.ink)
                        FranchisingEntry(companyID: g.companyID)
                    }
                }
                Button("Franchise brands") { MBHaptics.play(.tick); store.push(.franchises) }
                    .buttonStyle(MBSecondaryButtonStyle(size: .regular))
                    .accessibilityIdentifier("group-franchises")
                ForEach(list) { (g: GroupEntity) in
                    GroupEntityOffers(engine: engine, entity: g)
                }
                HostingSection(engine: engine)
            }
        }
    }
}

struct GroupPeopleSummary: ScreenSummary {
    struct Line: Equatable, Sendable, Identifiable {
        var id: String
        var name: String
        var title: String
        var wage: String?
        var face: String?
    }

    struct Block: Equatable, Sendable, Identifiable {
        var entity: GroupEntity
        var staff: Int
        var wages: String
        var crew: String
        var lines: [Line]
        var id: String { entity.id }
    }

    var staff: Int
    var managers: Int
    var wages: String
    var office: [Line]
    var blocks: [Block]

    @MainActor static func make(_ e: GameEngine, list: [GroupEntity]) -> GroupPeopleSummary {
        let ov: TeamOverview = e.teamOverview()
        let cur: Currency = e.homeCurrency
        func short(_ v: Double) -> String { cur.compact(v) }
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
        func memberLine(_ m: TeamOverview.Member) -> Line {
            Line(id: "group-staff-\(m.id)", name: m.name, title: m.role, wage: m.monthlyWage > 0 ? short(m.monthlyWage) : nil, face: face(m.personID))
        }
        let staff: Int = ov.companies.reduce(0) { (a: Int, l: TeamOverview.CompanyLine) -> Int in a + l.staff }
        let managers: Int = ov.companies.filter { (l: TeamOverview.CompanyLine) -> Bool in l.managerTitle != nil }.count
        let wages: Double = ov.companies.reduce(0) { (a: Double, l: TeamOverview.CompanyLine) -> Double in a + l.monthlyWages }
            + ov.members.reduce(0) { (a: Double, m: TeamOverview.Member) -> Double in a + m.monthlyWage }
        let office: [Line] = ov.members.filter { (m: TeamOverview.Member) -> Bool in m.companyID == nil }
            .map { (m: TeamOverview.Member) -> Line in memberLine(m) }
        var issues: [Int: Int] = [:]
        for i in ov.issues where i.beyondAuthority { if let id = i.companyID { issues[id, default: 0] += 1 } }
        var blocks: [Block] = []
        for g in list {
            let ids: Set<Int> = Set([g.companyID])
            let companies: [TeamOverview.CompanyLine] = ov.companies.filter { (l: TeamOverview.CompanyLine) -> Bool in ids.contains(l.id) }
            guard !companies.isEmpty else { continue }
            var lines: [Line] = []
            for l in companies {
                let managerID: Int? = e.state.company(l.id)?.managerID
                let boss: String? = managerID == nil && l.managerTitle != nil ? byName[l.managedBy] : nil
                var parts: [String] = [l.name, l.managerTitle ?? (l.staff == 0 ? "You run it alone" : "You run it")]
                if let n = issues[l.id], n > 0 { parts.append("\(n) passed up to you") } else if l.managerTitle != nil, let a = authority(l) { parts.append(a) }
                lines.append(Line(id: "group-who-\(l.id)", name: l.managerTitle == nil ? ProfileLocal.shared.shown(e.state.player.name) : l.managedBy,
                                  title: parts.joined(separator: " \u{00B7} "), wage: l.staff > 0 ? "\(l.staff) staff" : nil, face: face(managerID) ?? boss))
            }
            let blockStaff: Int = companies.reduce(0) { (a: Int, l: TeamOverview.CompanyLine) -> Int in a + l.staff }
            let blockWages: Double = companies.reduce(0) { (a: Double, l: TeamOverview.CompanyLine) -> Double in a + l.monthlyWages }
            let alone: Bool = blockStaff == 0 && companies.allSatisfy { (l: TeamOverview.CompanyLine) -> Bool in l.managerTitle == nil }
            let crew: String = alone ? "You run it alone" : "\(blockStaff) staff"
            blocks.append(Block(entity: g, staff: blockStaff, wages: short(blockWages), crew: crew, lines: lines))
        }
        return GroupPeopleSummary(staff: staff, managers: managers, wages: short(wages), office: office, blocks: blocks)
    }
}

struct GroupPeopleTab: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    @State private var spread: Set<String> = []

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let sum: GroupPeopleSummary? = store.summary("groupPeople") { (e: GameEngine) -> GroupPeopleSummary in GroupPeopleSummary.make(e, list: list) }
        VStack(spacing: MB.Space.gutter) {
            if let sum {
                VStack(alignment: .leading, spacing: MB.Space.m) {
                    MBHeadline(label: "Staff across the group") {
                        Text("\(sum.staff)").mbText(.displayFigure)
                    }
                    MBFigureList(rows: [
                        MBFigureItem(label: "Managers", value: "\(sum.managers)"),
                        MBFigureItem(label: "Wages a month", value: sum.wages),
                    ], identifier: "group-people-figures")
                }
                if !sum.office.isEmpty {
                    block(title: "Group office", trailing: nil, lines: sum.office, strip: nil)
                }
                ForEach(sum.blocks) { (b: GroupPeopleSummary.Block) in
                    block(title: b.entity.name, trailing: "\(b.crew) \u{00B7} \(b.wages) / month", lines: b.lines, strip: b.id)
                }
            }
        }
    }

    private func block(title: String, trailing: String?, lines: [GroupPeopleSummary.Line], strip: String?) -> some View {
        VStack(alignment: .leading, spacing: MB.Space.s) {
            HStack(alignment: .center, spacing: MB.Space.s) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(title).mbText(.cardTitle, color: MB.inkBright)
                    if let trailing { Text(trailing).mbText(.caption, color: MB.inkSoft) }
                }
                Spacer(minLength: MB.Space.s)
                if let strip, lines.count > 1 { staffStrip(strip, lines) }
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

    private func line(_ l: GroupPeopleSummary.Line) -> some View {
        MBRow(title: l.name, subtitle: l.title,
              leading: { MBPortrait(face: l.face.map { (k: String) -> MBArtKey in .face(k) }, name: l.name, mood: nil, size: .s, label: l.name, ring: .none) },
              trailing: { if let w = l.wage { Text(w).mbText(.rowFigure, color: MB.ink) } })
            .accessibilityIdentifier(l.id)
    }
}
