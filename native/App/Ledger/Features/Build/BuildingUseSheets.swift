import Countries
import SwiftUI
import GameCore
import Property
import Simulation

struct AssignBusinessSheet: View {
    let buildingID: Int
    @Environment(GameStore.self) private var store
    @Environment(\.popupClose) private var popupClose
    @State private var movedIn = false
    @State private var changing = false
    @State private var selling = false

    private var ref: AssetRef { AssetRef(kind: .building, id: buildingID) }

    var body: some View {
        let choices: [BuildBusinessChoice] = store.engine?.buildBusinessChoices() ?? []
        let current: BuildBusinessChoice? = choices.first { $0.id == store.engine?.state.businessUsing(ref) }
        VStack(alignment: .leading, spacing: MB.Space.l) {
            if selling {
                TradeListingEditor(target: .property(ref), listed: {}).environment(store)
            } else {
                picture
                if let current, movedIn, !changing {
                    moved(current)
                } else if choices.isEmpty {
                    noBusiness
                } else {
                    pick(choices, current: current)
                }
            }
        }
    }

    @ViewBuilder private var picture: some View {
        if let building = store.buildBuildingNow(buildingID), let art = store.buildingPicture(ref, kind: building.kind, floors: building.floors) {
            BuildingPicture(art: art, height: 190)
            Text("\(building.kind.title) in \(building.district)").mbFace(13, 700, MB.inkSoft)
        }
    }

    @ViewBuilder private var noBusiness: some View {
        PlaceHeadline(title: "You have no business yet.", sentence: "Start one on Home. Then it can move into this building. Only one business can use a building.")
        Button("Start one on Home") {
            popupClose?()
            store.selectTab(.company, resetRoot: true)
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .accessibilityIdentifier("assign-start-business")
    }

    @ViewBuilder private func pick(_ choices: [BuildBusinessChoice], current: BuildBusinessChoice?) -> some View {
        PlaceHeadline(title: current.map { "\($0.name) is here." } ?? "Who moves in?",
                      sentence: current == nil ? "Only one business can use a building. It works from here and stays on Home." : "Tap another business to swap. Only one business can use a building.")
        VStack(spacing: 0) {
            ForEach(choices.sorted { ($0.id == current?.id ? 0 : 1) < ($1.id == current?.id ? 0 : 1) }) { (choice: BuildBusinessChoice) in
                MBHairline()
                businessRow(choice, here: choice.id == current?.id)
            }
            MBHairline()
        }
        if current == nil {
            Text("Tap one and it moves in at once.").mbText(.caption, color: MB.inkSoft)
        } else {
            Button("Stop using it") { release() }
                .buttonStyle(MBSecondaryButtonStyle(size: .large))
                .accessibilityIdentifier("assign-stop")
            Text("Then the building is empty and you can let it out.").mbText(.caption, color: MB.inkSoft)
                .frame(maxWidth: .infinity, alignment: .center)
                .multilineTextAlignment(.center)
        }
    }

    private func businessRow(_ choice: BuildBusinessChoice, here: Bool) -> some View {
        Button {
            MBHaptics.play(.tick)
            if !here { assign(choice.id) }
        } label: {
            HStack(spacing: MB.Space.m) {
                logo(choice.id, size: 52)
                VStack(alignment: .leading, spacing: 0) {
                    Text(choice.name).mbFace(16, 800, MB.ink)
                    Text(here ? "Works here now" : whereNow(choice.id)).mbFace(13, here ? 700 : 500, here ? MB.gain : MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                MBIconView(here ? .check : .chevron, size: MB.Icon.s, color: here ? MB.gain : MB.inkSoft)
            }
            .padding(.vertical, MB.Space.s)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("assign-business-\(choice.id)")
    }

    @ViewBuilder private func logo(_ businessID: Int, size: CGFloat) -> some View {
        if let engine = store.engine, let company = engine.state.company(businessID) {
            let look: BusinessLook = BusinessLook.of(engine, company)
            LogoTile(logoID: look.logo, tradeID: company.type, hue: look.hue, mark: look.mark, size: size)
        }
    }

    private func whereNow(_ businessID: Int) -> String {
        guard let engine = store.engine, let record = engine.state.premisesRecord(ofBusiness: businessID) else { return "Now at your home" }
        let title: String? = engine.propertyMap().items.first { $0.ref == record.ref }?.title
        return title.map { "Now at " + $0 } ?? "Now in its own premises"
    }

    @ViewBuilder private func moved(_ business: BuildBusinessChoice) -> some View {
        HStack(spacing: MB.Space.m) {
            logo(business.id, size: 64)
            PlaceHeadline(title: "\(business.name) works here.")
        }
        Text("It stays on Home as before, and pays no rent.").mbFace(15, 500, MB.inkSoft)
        if let building = store.buildBuildingNow(buildingID) {
            MBHairline()
            PlaceFacts(facts: [
                PlaceFact(value: store.buildMoney(0), label: "rent a month"),
                PlaceFact(value: store.buildMoney(BuildingScreen.monthlyCosts(weeklyUpkeep: building.weeklyUpkeep, insured: building.insured, premium: building.monthlyPremium)),
                          label: building.insured ? "upkeep and insurance a month" : "upkeep a month"),
                PlaceFact(value: store.buildMoney(building.value), label: "worth now"),
            ])
            MBHairline()
        }
        Button("Open \(business.name)") {
            popupClose?()
            store.openCompany(business.id)
        }
        .buttonStyle(MBPrimaryButtonStyle(size: .large))
        .accessibilityIdentifier("assign-open-business")
        VStack(spacing: 0) {
            PlaceLinkRow(icon: .group, title: "Change who works here", detail: "Another business, or stop using it", identifier: "assign-change") { changing = true }
            if store.engine?.frozenReason(ref) == nil {
                if store.buildBuildingNow(buildingID)?.upgradeProjectID == nil {
                    PlaceLinkRow(icon: .wrench, title: "Extend it", detail: "More floors or a finer finish", identifier: "assign-extend") {
                        popupClose?()
                        store.push(.extendBuilding(buildingID))
                    }
                }
                PlaceLinkRow(icon: .tag, title: "Sell it", detail: "In Marketplace", identifier: "assign-sell") { selling = true }
            }
            PlaceLinkRow(icon: .info, title: "More about this building", detail: "Insurance, size, condition, what you earn", identifier: "assign-more") { popupClose?() }
        }
    }

    private func assign(_ businessID: Int) {
        let target: AssetRef = ref
        store.buildAction("The business works here now.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.assignBusiness(building: target, businessID: businessID)
        }, then: { (_: Void) in
            movedIn = true
            changing = false
        })
    }

    private func release() {
        let target: AssetRef = ref
        store.buildAction("The building is empty again.", { (e: inout GameEngine) -> Result<Void, BuildRefusal> in
            e.assignBusiness(building: target, businessID: nil)
        }, then: { (_: Void) in popupClose?() })
    }
}
