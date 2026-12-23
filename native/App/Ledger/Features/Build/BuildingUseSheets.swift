import Countries
import SwiftUI
import GameCore
import Property
import Simulation

struct AssignBusinessSheet: View {
    let buildingID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose

    var body: some View {
        let engine: GameEngine? = store.engine
        let choices: [BuildBusinessChoice] = engine?.buildBusinessChoices() ?? []
        let current: Int? = engine?.state.businessUsing(AssetRef(kind: .building, id: buildingID))
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text("The business works from this building. It stays on Home. Only one business can use a building.")
                .mbText(.caption, color: MB.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if choices.isEmpty {
                MBEmptyState.nothingYet(title: "You have no business yet. Start one on Home.")
            }
            ForEach(choices) { (choice: BuildBusinessChoice) in
                MBChoiceRow(title: choice.name, subtitle: choice.id == current ? "Works here now" : "", selected: choice.id == current) { assign(choice.id) }
                    .accessibilityIdentifier("assign-business-\(choice.id)")
            }
        }
    }

    private func assign(_ businessID: Int) {
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        store.buildAction("The business works here now.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.assignBusiness(building: ref, businessID: businessID)
        }, then: { (_: Void) in popupClose?() })
    }
}
