import SwiftUI
import GameCore
import Countries
import Finance
import Businesses
import Simulation

struct BusinessLocationsSection: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    @State private var picked: BusinessLocations.Line?
    @State private var adding = false

    var body: some View {
        if let e = store.engine, e.state.company(companyID) != nil {
            let lines: [BusinessLocations.Line] = e.locationLines(companyID: companyID)
            VStack(alignment: .leading, spacing: MB.Space.m) {
                Text(lines.count > 1 ? "Locations" : "Location").mbText(.cardTitle, color: MB.inkBright)
                MBRowStack {
                    ForEach(lines) { (l: BusinessLocations.Line) in
                        Button { MBHaptics.play(.tick); picked = l } label: {
                            MBRow(title: l.title, subtitle: subtitle(l, e), chevron: true,
                                  leading: { MBIconView(.store, size: 20, color: MB.brass) },
                                  trailing: { if l.isFlagship { MBStatusPill(text: "Main", state: .live) } })
                        }
                        .buttonStyle(MBRowButtonStyle())
                        .accessibilityIdentifier("location-\(l.id)")
                    }
                }
                addRow(e)
            }
            .padding(MB.Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("business-locations")
            .mbSheet(item: $picked, title: { (l: BusinessLocations.Line) -> String in l.title }, detent: .full) { (l: BusinessLocations.Line) in
                LocationSheet(companyID: companyID, building: l.building)
                    .environment(store)
            }
            .mbSheet(isPresented: $adding, title: "Add a location", detent: .full) {
                AddLocationSheet(companyID: companyID, done: { adding = false })
                    .environment(store)
            }
        }
    }

    private func subtitle(_ l: BusinessLocations.Line, _ e: GameEngine) -> String {
        let cur: Currency = e.homeCurrency
        let place: String = l.cityName.isEmpty ? "" : l.cityName + " \u{00B7} "
        let tenure: String = l.owned ? "owned" : cur.short(l.monthlyRent) + " / month"
        return place + "\(Int(l.squareMetres.rounded())) m\u{00B2} \u{00B7} " + tenure + " \u{00B7} " + (l.staffCount == 0 ? "no staff named" : "\(l.staffCount) staff")
    }

    @ViewBuilder private func addRow(_ e: GameEngine) -> some View {
        if e.canOpenLocations {
            Button { MBHaptics.play(.tick); adding = true } label: {
                MBRow(title: "Add a location", subtitle: "Another building for the same business", chevron: true,
                      leading: { MBIconView(.plus, size: 20, color: MB.brass) })
            }
            .buttonStyle(MBRowButtonStyle())
            .accessibilityIdentifier("location-add")
        } else {
            let p: LevelGates.Progress = LevelGates.progress(.chain, e.state)
            MBLockedCard(title: "More locations", requirement: LevelGates.lockLine(.chain), progress: p.fraction, progressText: "\(p.xpToGo) XP to go") {
                MBIconView(.store, size: 28, color: MB.inkFaint).padding(MB.Space.l)
            }
        }
    }
}

private struct LocationSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var building: AssetRef
    @State private var confirming = false

    var body: some View {
        if let e = store.engine {
            let staff: [StaffMember] = e.state.staff(ofBusiness: companyID)
            let isLast: Bool = e.locationLines(companyID: companyID).count < 2
            VStack(alignment: .leading, spacing: MB.Space.l) {
                Text("Staff here").mbText(.cardTitle, color: MB.inkBright)
                if e.state.company(companyID)?.managerID != nil {
                    Text("The manager places staff across the locations. You can still move someone.").mbText(.caption, color: MB.inkSoft)
                }
                if staff.isEmpty {
                    Text("Nobody is hired yet.").mbText(.caption, color: MB.inkSoft)
                } else {
                    MBRowStack {
                        ForEach(staff) { (m: StaffMember) in
                            let here: Bool = m.locationBuildingID == building.id
                            Button { assign(m, here: here) } label: {
                                MBRow(title: e.state.people[m.id]?.name ?? m.role, subtitle: m.role,
                                      leading: { MBIconView(here ? .check : .person, size: 18, color: here ? MB.gain : MB.inkFaint) },
                                      trailing: { Text(here ? "Here" : m.locationBuildingID == nil ? "Whole business" : "Elsewhere").mbText(.caption, color: MB.inkSoft) })
                            }
                            .buttonStyle(MBRowButtonStyle())
                            .accessibilityIdentifier("location-staff-\(m.id)")
                        }
                    }
                }
                if !isLast { closing(e) }
            }
            .padding(MB.Space.l)
        }
    }

    @ViewBuilder private func closing(_ e: GameEngine) -> some View {
        if case .success(let plan) = e.locationClosurePlan(companyID: companyID, building: building) {
            let cur: Currency = e.homeCurrency
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Close this location").mbText(.cardTitle, color: MB.inkBright)
                MBFigureList(rows: [
                    MBFigureItem(label: "Deposit back", value: cur.short(plan.depositBack)),
                    MBFigureItem(label: "Sale of the building", value: cur.short(plan.premisesSale)),
                    MBFigureItem(label: "Mortgage repaid", value: cur.short(plan.mortgageRepaid)),
                    MBFigureItem(label: "Lease exit cost", value: cur.short(plan.leaseExit)),
                    MBFigureItem(label: "Net", value: cur.short(plan.net, signed: true), tint: MB.change(plan.net)),
                ], identifier: "location-close-figures")
                MBConfirmButton(title: "Close", doneTitle: "Closed", tone: .danger, identifier: "location-close") { close() }
            }
        }
    }

    private func assign(_ m: StaffMember, here: Bool) {
        MBHaptics.play(.tick)
        store.act { (e: inout GameEngine) in e.assignStaff(companyID: companyID, personID: m.id, to: here ? nil : building) }
    }

    private func close() {
        switch store.act({ (e: inout GameEngine) in e.closeLocation(companyID: companyID, building: building) }) {
        case .success?: store.show("The location is closed.", tone: "good")
        default: MBHaptics.play(.refuse); store.show("This location cannot be closed.", tone: "warn")
        }
    }
}

private struct AddLocationSheet: View {
    @Environment(GameStore.self) var store
    var companyID: Int
    var done: () -> Void
    @State private var cityID = ""
    @State private var buy = false
    @State private var listingIndex = 0

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            let cities = e.data.countries[co.countryCode]?.cities ?? []
            let city: String = cityID.isEmpty ? (cities.first?.id ?? "") : cityID
            let listings: [CompanySetup.Listing] = e.locationListings(companyID: companyID, cityID: city)
            let listing: CompanySetup.Listing? = listings.first(where: { (l: CompanySetup.Listing) -> Bool in l.index == listingIndex }) ?? listings.first
            VStack(alignment: .leading, spacing: MB.Space.m) {
                ScrollView(.horizontal) {
                    HStack(spacing: MB.Space.s) {
                        ForEach(cities) { c in
                            MBChip(title: c.name, isSelected: c.id == city) { cityID = c.id; listingIndex = 0 }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                if listings.isEmpty {
                    Text("No building is available in this city.").mbText(.caption, color: MB.inkFaint)
                } else {
                    MBRowStack {
                        ForEach(listings) { (l: CompanySetup.Listing) in
                            Button { MBHaptics.play(.select); listingIndex = l.index } label: {
                                MBRow(title: l.title.isEmpty ? l.name : l.title, subtitle: "\(Int(l.squareMetres.rounded())) m\u{00B2} \u{00B7} \(l.landlord)",
                                      leading: { MBIconView(l.index == listing?.index ? .check : .store, size: 18, color: MB.brass) })
                            }
                            .buttonStyle(MBRowButtonStyle())
                        }
                    }
                    if let listing, let t = e.locationTerms(companyID: companyID, cityID: city, listing: listing) { terms(e, listing, t, city) }
                }
            }
            .padding(MB.Space.l)
        }
    }

    @ViewBuilder private func terms(_ e: GameEngine, _ listing: CompanySetup.Listing, _ t: CompanySetup.PremisesTerms, _ city: String) -> some View {
        let cur: Currency = e.homeCurrency
        let upfront: Double = buy ? t.downPayment + t.fitOut : t.deposit + t.fitOut
        MBSegmented(selection: $buy, items: [false, true], title: { (b: Bool) -> String in b ? "Buy" : "Lease" }, style: .range, label: "Lease or buy")
        MBFigureList(rows: [
            MBFigureItem(label: buy ? "Down payment" : "Deposit", value: cur.short(buy ? t.downPayment : t.deposit)),
            MBFigureItem(label: "Fit-out", value: cur.short(t.fitOut)),
            MBFigureItem(label: buy ? "Price" : "Rent a month", value: cur.short(buy ? t.purchasePrice : t.monthlyRent)),
            MBFigureItem(label: "Needed now", value: cur.short(upfront)),
        ], identifier: "location-terms")
        MBConfirmButton(title: "Open", doneTitle: "Opening", tone: .gold, identifier: "location-open") { open(listing, city) }
            .disabled(Payments.liquid(e.state) < upfront)
    }

    private func open(_ listing: CompanySetup.Listing, _ city: String) {
        switch store.act({ (e: inout GameEngine) in e.openLocation(companyID: companyID, cityID: city, listing: listing, buy: buy) }) {
        case .ok?:
            MBHaptics.play(.cardLand)
            store.show("The new location is open.", tone: "good")
            done()
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("You don't have enough for a new location.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("A new location is not possible here.", tone: "warn")
        }
    }
}
