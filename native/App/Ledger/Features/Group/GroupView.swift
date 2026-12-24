import SwiftUI
import GameCore
import Businesses
import Simulation

struct GroupView: View {
    @Environment(GameStore.self) var store
    @State private var showAddMenu = false
    @State private var pendingAdd: GroupAddDestination?
    @State private var page: GroupPage?

    var body: some View {
        NavigationStack(path: Binding(get: { store.path(for: .group) }, set: { store.setPath($0, for: .group) })) {
            Group {
                if let e = store.engine {
                    GroupHome(engine: e, onAdd: { showAddMenu = true },
                              onPick: { (g: GroupEntity, s: GroupSection) in store.push(.entity(g.id, s)) },
                              onPage: { (p: GroupPage) in page = p })
                        .id(store.rootToken(.group))
                } else {
                    MBGround().ignoresSafeArea()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $page) { (p: GroupPage) in destination(p) }
            .mbTabLive()
            .companyRouteDestinations()
            .navigationDestination(isPresented: $showAddMenu) {
                GroupGrowPage(onPick: { (d: GroupAddDestination) in
                    pendingAdd = d
                    showAddMenu = false
                })
            }
            .onChange(of: showAddMenu) { _, shown in
                guard !shown, let d = pendingAdd else { return }
                pendingAdd = nil
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(450))
                    if let route = d.route { store.push(route, here: true) } else { store.openApp(.marketplace) }
                }
            }
            .environment(\.mbSheetLook, PlayerLook.forBackground(id: PlayerLook.equippedBackgroundID()))
            .onChange(of: store.rootToken(.group)) { _, _ in
                showAddMenu = false
                pendingAdd = nil
                page = nil
            }
        }
    }

    @ViewBuilder private func destination(_ p: GroupPage) -> some View {
        if let e = store.engine {
            switch p {
            case .people:
                GroupPeoplePage()
            case .results:
                GroupResultsPage(engine: e, onFix: { (id: Int) in page = nil; store.openCompany(id) })
            case .work:
                LookPage(title: "Work", detail: e.groupName) { GroupProjectsTab(engine: e) }
            case .brand:
                GroupBrandPage(engine: e)
            case .structure:
                LookPage(title: "Who owns what") {
                    GroupStructureTab(engine: e, onAdd: { showAddMenu = true },
                                      onPick: { (g: GroupEntity, s: GroupSection) in page = nil; store.push(.entity(g.id, s)) })
                }
            case .partners:
                PartnersPage()
            case .giving:
                GivingView()
            case .more(let ids):
                GroupRestPage(engine: e, ids: ids, onPick: { (g: GroupEntity) in page = nil; store.push(.entity(g.id, .overview)) })
            }
        }
    }
}

struct GroupRestPage: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var ids: [Int]
    var onPick: (GroupEntity) -> Void

    var body: some View {
        let list: [GroupEntity] = GroupEntities.cached(store) ?? GroupEntities.build(engine)
        let shown: [GroupEntity] = list.filter { (g: GroupEntity) -> Bool in ids.contains(g.companyID) }
        LookPage(title: "\(shown.count) more businesses") {
            VStack(spacing: 0) {
                ForEach(shown) { (g: GroupEntity) in
                    Button { MBHaptics.play(.tick); onPick(g) } label: {
                        MBRow(title: g.name, subtitle: g.kind, chevron: true,
                              leading: { MBArt(EmpireArt.company(g.companyID, in: engine), contentMode: .fit) },
                              trailing: { Text(engine.homeCurrency.compact(g.value)).mbText(.rowFigure, color: MB.ink) })
                    }
                    .buttonStyle(MBRowButtonStyle())
                    .accessibilityIdentifier("group-entity-\(g.id)")
                }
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
