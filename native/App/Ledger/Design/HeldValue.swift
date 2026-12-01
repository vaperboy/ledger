import SwiftUI

extension GameStore {
    var holdsHomeFigures: Bool {
        isAdvancing || reportSheet != nil || dailySheet != nil || !celebrationQueue.isEmpty || !unlockQueue.isEmpty
    }
}

struct HeldValue<Content: View>: View {
    @EnvironmentObject var store: GameStore
    @Environment(\.scenePhase) private var scenePhase
    var live: Double
    var content: (Double) -> Content
    @State private var held: Double?

    init(live: Double, @ViewBuilder content: @escaping (Double) -> Content) {
        self.live = live
        self.content = content
    }

    var body: some View {
        let blocked: Bool = store.holdsHomeFigures
        let shown: Double = blocked ? (held ?? live) : live
        content(shown)
            .onAppear { if held == nil { held = live } }
            .onChange(of: live) { _, new in if !store.holdsHomeFigures { held = new } }
            .onChange(of: blocked) { _, now in if !now { held = live } }
            .onChange(of: scenePhase) { _, phase in if phase == .active && !store.holdsHomeFigures { held = live } }
    }
}
