import SwiftUI
import GameCore
import Businesses
import Simulation

struct GroupView: View {
    @Environment(GameStore.self) var store
    @State private var showAddMenu = false
    @State private var addDestination: GroupAddDestination?
    @State private var pendingAdd: GroupAddDestination?
    @State private var tab: GroupHomeTab = .overview

    var body: some View {
        NavigationStack(path: Binding(get: { store.path(for: .group) }, set: { store.setPath($0, for: .group) })) {
            ScrollViewReader { (proxy: ScrollViewProxy) in
                VStack(spacing: 0) {
                    if let e = store.engine {
                        GroupHome(engine: e, tab: $tab, onAdd: { showAddMenu = true },
                                  onPick: { (g: GroupEntity, s: GroupSection) in MBHaptics.play(.tick); store.push(.entity(g.id, s), on: .group) })
                    }
                }
                .mbScreen(title: "Group", showsBack: false, isTabRoot: true)
                .mbPageUnder(.group)
                .companyRouteDestinations()
                .navigationDestination(item: $addDestination) { (d: GroupAddDestination) in addScreen(d) }
                .mbSheet(isPresented: $showAddMenu, title: "Add to group", detent: .fit, onDismiss: {
                    if let d = pendingAdd { addDestination = d; pendingAdd = nil }
                }) {
                    GroupAddMenu(onPick: { (d: GroupAddDestination) in
                        pendingAdd = d
                        showAddMenu = false
                    })
                }
                .onChange(of: store.rootToken(.group)) { _, _ in
                    showAddMenu = false
                    addDestination = nil
                    pendingAdd = nil
                    tab = .overview
                    withAnimation(MBMotion.enter) { proxy.scrollTo("group-top", anchor: .top) }
                }
            }
        }
    }

    @ViewBuilder private func addScreen(_ d: GroupAddDestination) -> some View {
        switch d {
        case .newCompany: NewCompanyRoute()
        case .franchise: FranchisesView()
        }
    }
}

struct GroupEntityScreen: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var entityID: String
    @State private var section: GroupSection
    @State private var didLeave = false
    @State private var grow = false

    init(entityID: String, section: GroupSection) {
        self.entityID = entityID
        _section = State(initialValue: section)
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
