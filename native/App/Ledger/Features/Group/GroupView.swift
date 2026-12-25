import SwiftUI
import GameCore
import Businesses
import Simulation

struct GroupView: View {
    @Environment(GameStore.self) var store

    var body: some View {
        NavigationStack(path: Binding(get: { store.path(for: .group) }, set: { store.setPath($0, for: .group) })) {
            Group {
                if let e = store.engine {
                    GroupHome(engine: e, onAdd: { open(.add) },
                              onPick: { (g: GroupEntity, s: GroupSection) in store.push(.entity(g.id, s)) },
                              onPage: { (p: GroupPage) in open(p) })
                        .id(store.rootToken(.group))
                } else {
                    MBGround().ignoresSafeArea()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .mbTabLive()
            .companyRouteDestinations()
            .environment(\.mbSheetLook, PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()))
            .onChange(of: store.appRequest, initial: true) { _, _ in
                if store.takeGroupGoalsRequest() { open(.goals) }
            }
        }
    }

    private func open(_ page: GroupPage) {
        store.push(.groupPage(page), here: true)
    }
}

struct GroupPageScreen: View {
    @Environment(GameStore.self) var store
    var page: GroupPage

    var body: some View {
        Group {
            if let e = store.engine {
                content(e)
            } else {
                LookPage(title: "Group") { EmptyView() }
            }
        }
        .environment(\.mbSheetLook, PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()))
    }

    @ViewBuilder private func content(_ e: GameEngine) -> some View {
        switch page {
        case .people:
            GroupPeoplePage()
        case .results:
            GroupResultsPage(engine: e, onFix: { (id: Int) in store.openCompany(id) })
        case .work:
            LookPage(title: "Work", detail: e.groupName) { GroupProjectsTab(engine: e) }
        case .brand:
            GroupBrandPage(engine: e)
        case .structure:
            LookPage(title: "Who owns what", detail: e.groupName) {
                GroupStructureTab(engine: e, onAdd: { add() },
                                  onPick: { (g: GroupEntity, s: GroupSection) in store.push(.entity(g.id, s)) })
            }
        case .chain:
            GroupChainPage(engine: e)
        case .office:
            GroupHeadOfficePage(engine: e)
        case .goals:
            GroupGoalsPage(engine: e)
        case .partners:
            PartnersPage()
        case .giving:
            GivingView(inGroup: true)
        case .more:
            GroupMorePage(engine: e, onPage: { (p: GroupPage) in store.push(.groupPage(p), here: true) })
        case .companies:
            GroupCompaniesPage(engine: e, onAdd: { add() },
                               onPick: { (g: GroupEntity) in store.push(.entity(g.id, .overview)) })
        case .add:
            GroupGrowPage(onPick: { (d: GroupAddDestination) in pick(d) })
        }
    }

    private func add() {
        store.push(.groupPage(.add), here: true)
    }

    private func pick(_ d: GroupAddDestination) {
        let game: GameStore = store
        let tab: AppTab = game.tab
        game.setPath(Array(game.path(for: tab).dropLast()), for: tab)
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            if let route = d.route { game.push(route, here: true) } else { game.openApp(.marketplace) }
        }
    }
}

struct GroupEntityOwnersScreen: View {
    @Environment(GameStore.self) var store
    var entityID: String

    private var entity: GroupEntity? {
        guard let e = store.engine else { return nil }
        return (GroupEntities.cached(store) ?? GroupEntities.build(e)).first(where: { (g: GroupEntity) -> Bool in g.id == entityID })
    }

    var body: some View {
        LookPage(title: "Owners and sales", detail: entity?.name ?? "") {
            if let e = store.engine, let entity {
                GroupEntityOwnersContent(engine: e, entity: entity)
            }
        }
    }
}

struct GroupEntityScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var entityID: String
    var target: GroupSection
    @State private var section: GroupSection = .overview
    @State private var didLeave = false
    @State private var grow = false
    @State private var targeted = false

    init(entityID: String, section: GroupSection) {
        self.entityID = entityID
        self.target = section
    }

    private var entity: GroupEntity? {
        guard let e = store.engine else { return nil }
        return (GroupEntities.cached(store) ?? GroupEntities.build(e)).first(where: { (g: GroupEntity) -> Bool in g.id == entityID })
    }

    var body: some View {
        Group {
            if let entity {
                GroupEntityPage(entity: entity, section: $section, grow: $grow)
                    .navigationDestination(isPresented: $grow) { GroupGrowScreen(entity: entity) }
                    .task {
                        guard !targeted else { return }
                        targeted = true
                        guard section != target else { return }
                        try? await Task.sleep(for: .milliseconds(120))
                        withAnimation(MBMotion.enter) { section = target }
                    }
            } else {
                MBGround()
                    .task {
                        guard !didLeave else { return }
                        didLeave = true
                        dismiss()
                    }
            }
        }
    }
}
