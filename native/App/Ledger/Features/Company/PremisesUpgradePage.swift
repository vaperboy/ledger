import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct PremisesImprovePage: View {
    var companyID: Int
    @Environment(GameStore.self) private var store
    @State private var picked: Set<String> = []
    @State private var looks = false

    var body: some View {
        let summary: BuildingLookSummary? = store.summary("buildingLook.\(companyID)") { BuildingLookSummary.make($0, companyID: companyID) } ?? nil
        if let summary, let read = summary.read, read.rented {
            upgrades(summary, read: read)
        } else {
            CompanyLookPage(companyID: companyID)
        }
    }

    private func upgrades(_ summary: BuildingLookSummary, read: PremisesLookRead) -> some View {
        let offers: [PremisesLookChoice] = read.choices.filter { (c: PremisesLookChoice) -> Bool in
            !c.owned && !c.item.isSpecial && c.item.slot != .wall && c.weeksLeft == 0
        }
        let total: Double = offers.filter { picked.contains($0.id) }.reduce(0) { $0 + $1.price }
        let spent: Double = store.engine?.state.buildingSpend(read.building) ?? 0
        return MBScroll {
            VStack(alignment: .leading, spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text("Upgrades stay with the landlord").mbText(.bodyStrong, color: MB.caution)
                    Text(BuildingLookText.stays + (spent > 0 ? " Spent here so far: \(summary.currency.compact(spent))." : "")).mbText(.caption, color: MB.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(MB.Space.m)
                .mbCard()
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("building-look-stays")
                ForEach(offers) { (c: PremisesLookChoice) in row(c, currency: summary.currency) }
                if offers.isEmpty { BuildNote(text: "Everything here is already fitted.") }
                if !offers.isEmpty {
                    Button(total > 0 ? "Upgrade for \(summary.currency.compact(total))" : "Pick upgrades") { buy(offers) }
                        .buttonStyle(BuildButtonStyle())
                        .disabled(total == 0 || total > summary.cash)
                        .accessibilityIdentifier("premises-upgrade")
                    if total > summary.cash { Text("Not enough cash.").mbText(.caption, color: MB.caution) }
                }
                if store.engine?.showsBuildingLooks(companyID: companyID) == true {
                    PlaceLinkRow(icon: .edit, title: "Walls, roof and season", detail: "The rest of the look", identifier: "premises-looks") { looks = true }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .mbScreen(title: "Improve this place", subtitle: summary.name)
        .modifier(CompanyColours(companyID: companyID))
        .navigationDestination(isPresented: $looks) { CompanyLookPage(companyID: companyID) }
    }

    private func row(_ c: PremisesLookChoice, currency: Currency) -> some View {
        let on: Bool = picked.contains(c.id)
        return MBChoiceRow(title: c.item.name, subtitle: effect(c), trailing: currency.compact(c.price), selected: on) {
            if on { picked.remove(c.id) } else { picked.insert(c.id) }
        }
        .accessibilityIdentifier("premises-upgrade-\(c.id)")
    }

    private func effect(_ c: PremisesLookChoice) -> String {
        if c.seats > 0 { return "\(c.seats) more seats" }
        if (c.item.powerCut ?? 0) > 0 { return "Uses less power" }
        return "Looks only"
    }

    private func buy(_ offers: [PremisesLookChoice]) {
        let id: Int = companyID
        for c in offers where picked.contains(c.id) {
            _ = store.act { (e: inout GameEngine) -> SettingResult in e.usePremisesLook(companyID: id, itemID: c.id, styles: []) }
        }
        MBHaptics.play(.sealThud)
        picked = []
    }
}
