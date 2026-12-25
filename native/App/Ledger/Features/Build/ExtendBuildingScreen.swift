import SwiftUI
import GameCore
import Countries
import Property
import Simulation

enum ExtendKind: String, CaseIterable, Sendable {
    case floors = "Floors", rooms = "Rooms", finish = "Finish"

    static func open(floors: Int, floorsMax: Int, canAddRooms: Bool, luxury: Int) -> [ExtendKind] {
        var list: [ExtendKind] = []
        if floors < floorsMax { list.append(.floors) }
        if canAddRooms { list.append(.rooms) }
        if luxury < 3 { list.append(.finish) }
        return list
    }
}

struct ExtendBuildingScreen: View {
    let buildingID: Int
    @Environment(GameStore.self) private var store
    @State private var kind: ExtendKind = .floors
    @State private var count = 1.0
    @State private var finish = 2

    private var ref: AssetRef { AssetRef(kind: .building, id: buildingID) }

    var body: some View {
        VStack(spacing: 0) {
            BuildHeader(title: "Extend")
            MBScroll {
                if let engine = store.engine, let building = store.buildBuildingNow(buildingID) {
                    content(engine, building)
                } else {
                    MBEmptyState.nothingYet(title: "This building is gone.")
                }
            }
        }
        .buildPage(print: true)
    }

    @ViewBuilder private func content(_ engine: GameEngine, _ building: BuildBuildingRead) -> some View {
        let open: [ExtendKind] = ExtendKind.open(floors: building.floors, floorsMax: building.floorsMax, canAddRooms: building.canAddRooms, luxury: building.luxury)
        if let first = open.first {
            let chosen: ExtendKind = open.contains(kind) ? kind : first
            let work: UpgradeWork = work(chosen, building)
            let target: Int? = chosen == .finish ? max(finish, building.luxury + 1) : nil
            let why: String? = ContractWords.worksRefusal(engine, building: ref, scope: work.scope, luxury: target)
            let storeys: Int = building.floors + (chosen == .floors ? Int(count.rounded()) : 0)
            if building.kind == .house || building.kind == .mansion, let art = store.buildingPicture(ref, kind: building.kind, floors: storeys) {
                BuildingPicture(art: art)
            } else {
                TowerDrawing(floors: storeys, look: .design(finish: target ?? building.luxury))
            }
            quoteNumbers(engine, work: work, luxury: target)
            HStack(spacing: MB.Space.s) {
                ForEach(open, id: \.self) { (k: ExtendKind) in
                    BuildChip(title: k.rawValue, selected: k == chosen, identifier: "upgrade-\(k.rawValue.lowercased())") { kind = k }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if chosen == .floors {
                DesignCountRow(title: "Floors to add", caption: "\(building.floors) now", value: $count, range: 1...Double(max(building.floorsMax - building.floors, 1)))
            } else if chosen == .rooms {
                DesignCountRow(title: "Rooms to add", caption: building.unitCountText + " now", value: $count, range: 1...20)
            } else if building.luxury < 2 {
                DesignFinishPicker(luxury: $finish, levels: Array((building.luxury + 1)...3))
            }
            BuildNote(text: "The building is a work site while it is upgraded.")
            if let why { BuildNote(text: why, color: MB.caution) }
            Button("Choose who builds it") {
                MBHaptics.play(.tick)
                store.push(.whoBuilds(.upgrade(building: buildingID, work: work, luxury: target)))
            }
            .buttonStyle(BuildButtonStyle())
            .disabled(why != nil)
            .accessibilityIdentifier("upgrade-continue")
        } else {
            BuildNote(text: "There is nothing left to upgrade here.")
        }
    }

    @ViewBuilder private func quoteNumbers(_ engine: GameEngine, work: UpgradeWork, luxury: Int?) -> some View {
        if case .success(let q) = engine.quoteUpgradeContract(building: ref, scope: work.scope, luxury: luxury) {
            DesignNumbers(room: q.capacity.map { String($0) } ?? "", roomTitle: q.capacityUnit.map { BuildText.unitTitle($0) } ?? "Room for",
                          days: q.buildDays ?? 0, price: store.buildMoney(q.cashPrice))
        } else if let own = engine.upgradeQuote(building: ref, scope: work.scope, luxury: luxury, mode: .selfManaged) {
            DesignNumbers(room: "", roomTitle: "", days: (own.permitWeeks + own.weeks) * 7, price: store.buildMoney(own.materialCost + own.crewCost + own.permitFee))
        }
    }

    private func work(_ kind: ExtendKind, _ building: BuildBuildingRead) -> UpgradeWork {
        let number: Int = Int(count.rounded())
        switch kind {
        case .floors: return .floors(min(number, max(building.floorsMax - building.floors, 1)))
        case .rooms: return .rooms(number)
        case .finish: return .finish(floors: building.floors, from: building.luxury)
        }
    }
}
