import SwiftUI
import GameCore
import Businesses
import Simulation

struct GroupView: View {
    @Environment(GameStore.self) var store
    @State private var showAddMenu = false
    @State private var pendingAdd: GroupAddDestination?
    @State private var tab: GroupHomeTab = .overview

    var body: some View {
        NavigationStack(path: Binding(get: { store.path(for: .group) }, set: { store.setPath($0, for: .group) })) {
            ScrollViewReader { (proxy: ScrollViewProxy) in
                VStack(spacing: 0) {
                    if let e = store.engine {
                        GroupHome(engine: e, tab: $tab, onAdd: { showAddMenu = true },
                                  onPick: { (g: GroupEntity, s: GroupSection) in MBHaptics.play(.tick); store.push(.entity(g.id, s)) })
                            .id(store.rootToken(.group))
                    }
                }
                .mbScreen(title: "Group", showsBack: false, trailing: {
                    MBRoundButton(icon: .plus, label: "Add to group", size: 32) { MBHaptics.play(.tick); showAddMenu = true }
                        .accessibilityIdentifier("group-add")
                })
                .mbTabLive()
                .companyRouteDestinations()
                .mbSheet(isPresented: $showAddMenu, title: "Add to group", detent: .fit, onDismiss: {
                    if let d = pendingAdd { store.push(d.route, here: true); pendingAdd = nil }
                }) {
                    GroupAddMenu(onPick: { (d: GroupAddDestination) in
                        pendingAdd = d
                        showAddMenu = false
                    })
                }
                .onChange(of: store.rootToken(.group)) { _, _ in
                    showAddMenu = false
                    pendingAdd = nil
                    tab = .overview
                    withAnimation(MBMotion.enter) { proxy.scrollTo("group-top", anchor: .top) }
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
