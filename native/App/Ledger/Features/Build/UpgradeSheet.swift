import Countries
import SwiftUI
import GameCore
import Property
import Simulation

struct UpgradeSheet: View {
    enum Kind: Hashable { case floors, rooms, finish }

    let buildingID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var kind: Kind = .floors
    @State private var count = 1.0
    @State private var finish = 2

    var body: some View {
        let engine: GameEngine? = store.engine
        if let building = engine?.buildBuilding(buildingID) {
            let kinds: [Kind] = available(building)
            let chosen: Kind = kinds.contains(kind) ? kind : (kinds.first ?? .floors)
            let scope: ConstructionScope = work(chosen, building).scope
            let target: Int? = chosen == .finish ? max(finish, building.luxury + 1) : nil
            let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
            let why: String? = kinds.isEmpty ? nil : engine.flatMap { (e: GameEngine) -> String? in ContractWords.worksRefusal(e, building: ref, scope: scope, luxury: target) }
            VStack(alignment: .leading, spacing: MB.Space.l) {
                if kinds.isEmpty {
                    Text("There is nothing left to upgrade here.").mbText(.body, color: MB.inkSoft)
                } else {
                    MBSegmented(selection: Binding(get: { chosen }, set: { (k: Kind) in kind = k }), items: kinds, title: { (k: Kind) -> String in title(k) },
                                style: .range, label: "Upgrade", identifier: { (k: Kind) -> String in "upgrade-\(title(k).lowercased())" })
                    if chosen != .finish {
                        HStack {
                            Text(chosen == .floors ? "Floors to add" : "Rooms to add").mbText(.name)
                            Spacer()
                            MBStepper(value: $count, range: 1...(chosen == .floors ? Double(max(building.floorsMax - building.floors, 1)) : 20), label: "How many")
                        }
                    } else if building.luxury < 2 {
                        MBSegmented(selection: $finish, items: Array((building.luxury + 1)...3), title: { (l: Int) -> String in l == 2 ? "Comfort" : "Luxury" }, style: .range, label: "New finish")
                    }
                }
            }
            .mbSheetFooter {
                VStack(spacing: MB.Space.s) {
                    if let why {
                        Text(why).mbText(.caption, color: MB.caution).multilineTextAlignment(.center)
                    }
                    Button("Continue") {
                        let picked: UpgradeWork = work(chosen, building)
                        popupClose?()
                        store.push(.contractDeal(.upgrade(building: buildingID, work: picked, luxury: target)))
                    }
                    .buttonStyle(MBPrimaryButtonStyle(size: .large))
                    .disabled(kinds.isEmpty || why != nil)
                    .accessibilityIdentifier("upgrade-continue")
                }
            }
        } else {
            MBEmptyState.nothingYet(title: "This building is gone.")
        }
    }

    private func title(_ kind: Kind) -> String {
        switch kind {
        case .floors: return "Floors"
        case .rooms: return "Rooms"
        case .finish: return "Finish"
        }
    }

    private func available(_ building: BuildBuildingRead) -> [Kind] {
        var list: [Kind] = []
        if building.floors < building.floorsMax { list.append(.floors) }
        if building.canAddRooms { list.append(.rooms) }
        if building.luxury < 3 { list.append(.finish) }
        return list
    }

    private func work(_ kind: Kind, _ building: BuildBuildingRead) -> UpgradeWork {
        let number: Int = Int(count.rounded())
        switch kind {
        case .floors: return .floors(number)
        case .rooms: return .rooms(number)
        case .finish: return .finish(floors: building.floors, from: building.luxury)
        }
    }
}
