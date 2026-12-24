import SwiftUI
import UIKit
import GameCore
import Businesses
import Events
import Simulation
import Countries

struct CompaniesView: View {
    @Environment(GameStore.self) var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var player = HomeTurnPlayer()
    @State private var barModel = HomeBarModel()

    private var showsDock: Bool { store.awayReport == nil && sizeClass == .regular }

    var body: some View {
        VStack(spacing: 0) {
            NavigationStack(path: Binding(get: { store.path(for: .company) }, set: { store.setPath($0, for: .company) })) {
                HomeScreen()
                    .id(store.rootToken(.company))
                    .overlay {
                        if store.dayTurn.canSkip {
                            Color.clear
                                .contentShape(Rectangle())
                                .ignoresSafeArea()
                                .onTapGesture {
                                    store.skipDayTurn()
                                }
                        }
                    }
                    .onAppear { store.endVisits() }
                    .navigationTitle("Home")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar(.hidden, for: .navigationBar)
                    .mbTabLive()
                    .companyRouteDestinations()
            }
            if showsDock {
                NextDayDock(player: player, model: barModel)
            }
        }
        .animation(MBMotion.resolved(.fade), value: showsDock)
        .dayTurnTracking(player: player, model: barModel)
    }
}

struct NextDayDock: View {
    @Environment(GameStore.self) private var store
    let player: HomeTurnPlayer
    let model: HomeBarModel

    var body: some View {
        NextDayBar(summary: model.summary, turning: store.isDayTurning, dialProgress: player.dialProgress)
            .padding(.horizontal, MB.Space.page)
            .padding(.vertical, MB.Space.s)
            .background(alignment: .bottom) { MBDockBackdrop(height: NextDayBar.height + MB.Space.l) }
            .transition(.opacity)
    }
}

enum GroupCompanySort: String, CaseIterable, Hashable {
    case value = "Value", profit = "Profit", needs = "Needs you"
}

struct GroupCompaniesSummary: ScreenSummary {
    struct Line: Equatable, Sendable, Identifiable {
        var entity: GroupEntity
        var trade: String
        var crest: MBArtKey
        var mark: EmblemSpec?
        var valueText: String
        var changeText: String
        var profitText: String
        var needsText: String
        var needsRank: Int
        var id: String { entity.id }
    }

    var lines: [Line]

    func sorted(_ sort: GroupCompanySort) -> [Line] {
        lines.sorted { (a: Line, b: Line) -> Bool in
            switch sort {
            case .value: break
            case .profit:
                if a.entity.profit != b.entity.profit { return a.entity.profit > b.entity.profit }
            case .needs:
                if a.needsRank != b.needsRank { return a.needsRank < b.needsRank }
            }
            if a.entity.value != b.entity.value { return a.entity.value > b.entity.value }
            return a.entity.companyID < b.entity.companyID
        }
    }

    static func changeText(hasChange: Bool, share: Double?) -> String {
        guard hasChange, let share else { return "New" }
        return Figures.percentChange(share, decimals: 1)
    }

    static func needs(_ action: StructureNode.Action?) -> (rank: Int, text: String) {
        switch action {
        case .decide(let n)?: return (0, Figures.counted(n, "decision", "decisions"))
        case .fix(let reason)?: return (1, reason)
        case .appointManager?: return (2, "Needs a manager")
        case .open?, nil: return (3, "")
        }
    }

    @MainActor static func make(_ e: GameEngine, list: [GroupEntity]) -> GroupCompaniesSummary {
        var actions: [Int: StructureNode.Action] = [:]
        for n in e.structureTree() {
            if let c = n.companyID { actions[c] = n.primaryAction }
        }
        let currency: Currency = e.homeCurrency
        let lines: [Line] = list.map { (g: GroupEntity) -> Line in
            let company: Company? = e.state.company(g.companyID)
            let need: (rank: Int, text: String) = GroupCompaniesSummary.needs(actions[g.companyID])
            return Line(entity: g,
                        trade: company.map { (c: Company) -> String in e.tradeName(c) } ?? "",
                        crest: EmpireArt.company(g.companyID, in: e),
                        mark: company.flatMap { (c: Company) -> EmblemSpec? in e.businessMark(c) },
                        valueText: currency.compact(g.value),
                        changeText: GroupCompaniesSummary.changeText(hasChange: g.hasChange, share: g.changeShare),
                        profitText: currency.change(g.profit, compact: true),
                        needsText: need.text,
                        needsRank: need.rank)
        }
        return GroupCompaniesSummary(lines: lines)
    }
}

struct GroupCompaniesPage: View {
    @Environment(GameStore.self) private var store
    var engine: GameEngine
    var canAdd: Bool = true
    var onAdd: () -> Void
    var onPick: (GroupEntity) -> Void
    @State private var sort: GroupCompanySort = .value

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let sum: GroupCompaniesSummary? = store.summary("groupCompanies") { (e: GameEngine) -> GroupCompaniesSummary in GroupCompaniesSummary.make(e, list: list) }
        let look: PlayerLook = PlayerLook.current(store)
        LookPage(title: "Companies", detail: "\(list.count) in your group") {
            VStack(spacing: MB.Space.m) {
                if canAdd {
                    HStack(spacing: MB.Space.m) {
                        Spacer(minLength: MB.Space.s)
                        Button {
                            MBHaptics.play(.tick)
                            onAdd()
                        } label: {
                            MBIconView(.plus, size: MB.Icon.l, color: look.buttonInk)
                                .frame(width: MB.Space.touch, height: MB.Space.touch)
                                .background(Circle().fill(look.button))
                                .contentShape(Circle())
                        }
                        .buttonStyle(MBScalePressStyle(scale: 0.94))
                        .accessibilityLabel("Add to group")
                        .accessibilityIdentifier("group-companies-add")
                    }
                }
                MBSegmented(selection: $sort, items: GroupCompanySort.allCases, title: { (s: GroupCompanySort) -> String in s.rawValue },
                            label: "Sort", identifier: { (s: GroupCompanySort) -> String in "group-companies-sort-\(s)" })
                if let sum {
                    LazyVStack(spacing: 0) {
                        ForEach(sum.sorted(sort)) { (line: GroupCompaniesSummary.Line) in
                            row(line)
                        }
                    }
                }
            }
        }
    }

    private func row(_ line: GroupCompaniesSummary.Line) -> some View {
        let detail: String = sort == .needs && !line.needsText.isEmpty ? line.needsText : line.trade
        let identity = CompanyIdentity(id: line.id, name: line.entity.name, crest: line.crest, mark: line.mark, tradeID: "", trade: line.trade, city: "",
                                       ownerName: "", foundedWeek: nil, standing: .unknown, weekProfit: nil, weekProfitText: nil)
        return Button {
            MBHaptics.play(.tick)
            onPick(line.entity)
        } label: {
            CompanyRow(identity: identity, detail: detail) {
                VStack(alignment: .trailing, spacing: MB.Space.xxs) {
                    Text(sort == .profit ? line.profitText : line.valueText).mbText(.rowFigure, color: MB.ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text(sort == .profit ? "this month" : line.changeText).mbText(.caption, color: MB.inkSoft).lineLimit(1)
                }
            }
            .overlay(alignment: .bottom) { Rectangle().fill(MBPageInk(MB.hair)).frame(height: 1) }
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("group-entity-\(line.entity.id)")
    }
}

struct HomeCompaniesRoute: View {
    @Environment(GameStore.self) private var store

    var body: some View {
        if let e = store.engine {
            GroupCompaniesPage(engine: e, canAdd: e.canStartCompany, onAdd: { store.push(.newCompany) },
                               onPick: { (g: GroupEntity) in store.push(.company(g.companyID)) })
        }
    }
}
