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
    @State private var mode: ConstructionMode = .selfManaged

    var body: some View {
        let engine: GameEngine? = store.engine
        if let building = engine?.buildBuilding(buildingID) {
            let kinds: [Kind] = available(building)
            let chosen: Kind = kinds.contains(kind) ? kind : (kinds.first ?? .floors)
            let scope: ConstructionScope = scopeFor(chosen, building)
            let target: Int? = chosen == .finish ? max(finish, building.luxury + 1) : nil
            let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
            let quote: BuildQuote? = engine?.upgradeQuote(building: ref, scope: scope, luxury: target, mode: mode)
            let why: BuildRefusal? = engine?.upgradeRefusal(building: ref, scope: scope, luxury: target, mode: mode)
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
                    MBSegmented(selection: $mode, items: [ConstructionMode.selfManaged, ConstructionMode.projectManager],
                                title: { (m: ConstructionMode) -> String in m == .selfManaged ? "I run it" : "Project manager" },
                                style: .range, label: "Who runs the work", identifier: { (m: ConstructionMode) -> String in "upgrade-mode-\(m.rawValue)" })
                    if let quote { quoteLines(quote) }
                }
            }
            .mbSheetFooter {
                BuildHoldFooter(title: "Upgrade \u{00B7} \(store.compact(quote?.upfront ?? 0))", doneTitle: "Started", whyNot: kinds.isEmpty ? nil : why?.message) {
                    start(scope, target)
                }
                .disabled(kinds.isEmpty)
            }
        } else {
            MBEmptyState.nothingYet(title: "This building is gone.")
        }
    }

    private func quoteLines(_ quote: BuildQuote) -> some View {
        let feePercent: Int = quote.buildCost > 0 ? Int(saturating: (quote.managerFee / quote.buildCost * 100).rounded()) : 0
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            BuildFigureLine(label: "Build cost", value: store.compact(quote.buildCost))
            if quote.permitFee > 0 { BuildFigureLine(label: "Permit", value: store.compact(quote.permitFee)) }
            if mode == .projectManager { BuildFigureLine(label: "Project manager fee (\(Figures.percentPoints(Double(feePercent), decimals: 0)))", value: store.compact(quote.managerFee), tint: MB.caution) }
            BuildFigureLine(label: "Paid now", value: store.compact(quote.upfront), tint: MB.inkBright)
            BuildFigureLine(label: "Time", value: "\(quote.permitWeeks + quote.weeks) weeks")
        }
        .padding(MB.Space.l)
        .mbGlassPanel(radius: MB.Radius.card)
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

    private func scopeFor(_ kind: Kind, _ building: BuildBuildingRead) -> ConstructionScope {
        let number: Int = Int(count.rounded())
        switch kind {
        case .floors: return .addFloors(count: number)
        case .rooms: return .addRooms(count: number)
        case .finish: return .raiseLuxury(floors: building.floors, from: building.luxury)
        }
    }

    private func start(_ scope: ConstructionScope, _ target: Int?) {
        let ref: AssetRef = AssetRef(kind: .building, id: buildingID)
        let chosenMode: ConstructionMode = mode
        store.buildAction("The upgrade has started.", { (e: inout GameEngine) -> Result<Int, BuildRefusal> in
            e.upgradeBuilding(ref, scope: scope, luxury: target, mode: chosenMode)
        }, then: { (projectID: Int) in
            popupClose?()
            store.push(.buildProject(projectID))
        })
    }
}
