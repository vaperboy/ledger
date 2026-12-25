import SwiftUI
import GameCore
import Property
import Simulation

struct TownTenantSummary: ScreenSummary {
    var current: CityLodger?
    var choices: [CityTenantOffer] = []
}

struct TownTenantChoiceSection: View {
    var ref: AssetRef
    @Environment(GameStore.self) private var store
    @State private var picked: String?
    @State private var pending: PendingAction?

    var body: some View {
        let held: TownTenantSummary? = store.summary("tenants.\(ref.id)") { (e: GameEngine) -> TownTenantSummary in
            let current: CityLodger? = e.cityTenant(building: ref)
            return TownTenantSummary(current: current, choices: current == nil ? e.cityTenantOffers(building: ref) : [])
        }
        VStack(alignment: .leading, spacing: MB.Space.m) {
            if let record = held?.current {
                current(record)
            } else if let choices = held?.choices, !choices.isEmpty {
                Text("Who do you want in it?").mbText(.name).accessibilityAddTraits(.isHeader)
                MBRowStack {
                    ForEach(choices) { (choice: CityTenantOffer) in row(choice) }
                }
                if let choice = choices.first(where: { $0.id == picked }) {
                    Button("Let to \(choice.name)") { choose(choice) }
                        .buttonStyle(BuildButtonStyle())
                        .accessibilityIdentifier("tenant-choose")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tenant-section")
        .mbConfirm($pending)
    }

    private func current(_ lodger: CityLodger) -> some View {
        let kind: PeopleTuning.TenantKind? = PeopleTuning.bundled.tenantKind(lodger.kind)
        return VStack(alignment: .leading, spacing: MB.Space.s) {
            Text("Your tenants").mbText(.name).accessibilityAddTraits(.isHeader)
            Text("\(lodger.name), \(kind?.name.lowercased() ?? "tenants"). Pays \(kind?.rentPercent ?? 100) % of your rent.")
                .mbText(.body, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
            Button("Ask them to leave") {
                pending = PendingAction(title: "Ask them to leave", message: "You can choose new tenants afterwards.", button: "Ask them", destructive: true, alwaysAsk: true) {
                    _ = store.act { (e: inout GameEngine) -> Bool in e.endCityTenant(building: ref) }
                }
            }
            .buttonStyle(BuildButtonStyle(kind: .outline))
            .accessibilityIdentifier("tenant-end")
        }
    }

    private func row(_ offer: CityTenantOffer) -> some View {
        let kind: PeopleTuning.TenantKind = offer.kind
        let noise: String = kind.complaintsPerYear < 1 ? "few complaints" : kind.complaintsPerYear < 3 ? "some complaints" : "many complaints"
        let lost: Int = Int(offer.conditionLostPerYear.rounded())
        let wear: String = lost <= 0 ? "no extra wear" : "condition drops \(lost) a year"
        return Button { MBHaptics.play(.select); picked = offer.id } label: {
            MBRow(title: "\(kind.name), \(offer.name)", subtitle: "\(noise), \(wear), stays about \(offer.stayMonths) months",
                  leading: { MBIconView(.check, size: MB.Icon.m, color: picked == offer.id ? MB.brass : MB.inkFaint) },
                  trailing: { Text("\(store.buildMoney(offer.monthlyRent)) a month").mbText(.rowFigure, color: MB.ink) })
        }
        .buttonStyle(MBRowButtonStyle())
        .accessibilityIdentifier("tenant-\(kind.id)")
    }

    private func choose(_ offer: CityTenantOffer) {
        let done: Bool = store.act { (e: inout GameEngine) -> Bool in e.chooseCityTenant(building: ref, offerID: offer.id) } ?? false
        if done {
            MBHaptics.play(.outcomeGood)
            store.show("\(offer.name) moved in.", tone: "good")
        }
    }
}
