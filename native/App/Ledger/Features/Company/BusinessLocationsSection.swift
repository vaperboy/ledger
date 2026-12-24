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
            .frame(maxWidth: .infinity, alignment: .leading)
            .mbCard()
            .accessibilityIdentifier("business-locations")
            .mbSheet(item: $picked, title: { (l: BusinessLocations.Line) -> String in l.title }, detent: .full) { (l: BusinessLocations.Line) in
                LocationSheet(companyID: companyID, line: l)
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
        let tenure: String = l.owned ? "owned" : cur.compact(l.monthlyRent) + " / month"
        return place + "\(Int(l.squareMetres.rounded())) m\u{00B2} \u{00B7} " + tenure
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
    var line: BusinessLocations.Line
    @State private var confirming = false
    private var building: AssetRef { line.building }

    var body: some View {
        if let e = store.engine {
            let isLast: Bool = e.locationLines(companyID: companyID).count < 2
            VStack(alignment: .leading, spacing: MB.Space.l) {
                MBFigureList(rows: [
                    MBFigureItem(label: "Place", value: line.cityName.isEmpty ? line.title : line.cityName),
                    MBFigureItem(label: "Size", value: "\(Int(line.squareMetres.rounded())) m\u{00B2}"),
                    MBFigureItem(label: line.owned ? "Premises" : "Rent", value: line.owned ? "Owned" : e.homeCurrency.compact(line.monthlyRent) + " / month"),
                ], identifier: "location-figures")
                FrozenNotice(asset: building)
                if !isLast { closing(e) }
            }
        }
    }

    @ViewBuilder private func closing(_ e: GameEngine) -> some View {
        if case .success(let plan) = e.locationClosurePlan(companyID: companyID, building: building) {
            let cur: Currency = e.homeCurrency
            VStack(alignment: .leading, spacing: MB.Space.s) {
                Text("Close this location").mbText(.cardTitle, color: MB.inkBright)
                MBFigureList(rows: [
                    MBFigureItem(label: "Deposit back", value: cur.compact(plan.depositBack)),
                    MBFigureItem(label: "Sale of the building", value: cur.compact(plan.premisesSale)),
                    MBFigureItem(label: "Mortgage repaid", value: cur.compact(plan.mortgageRepaid)),
                    MBFigureItem(label: "Lease exit cost", value: cur.compact(plan.leaseExit)),
                    MBFigureItem(label: "Net", value: cur.change(plan.net, compact: true), tint: MB.change(plan.net)),
                ], identifier: "location-close-figures")
                MBConfirmButton(title: "Close", doneTitle: "Closed", tone: .danger, identifier: "location-close") { close() }
            }
        } else if case .failure(.unpaidContract) = e.locationClosurePlan(companyID: companyID, building: building) {
            Text(BusinessLocations.CloseRefusal.unpaidContract.text).mbText(.caption, color: MB.caution)
                .fixedSize(horizontal: false, vertical: true)
        }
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
                    VStack(spacing: 0) {
                        ForEach(listings) { (l: CompanySetup.Listing) in listingRow(l, chosen: l.index == listing?.index) }
                    }
                    if let listing, let t = e.locationTerms(companyID: companyID, cityID: city, listing: listing) { terms(e, listing, t, city) }
                }
            }
        }
    }

    private func listingRow(_ l: CompanySetup.Listing, chosen: Bool) -> some View {
        Button { MBHaptics.play(.select); listingIndex = l.index } label: {
            HStack(spacing: MB.Space.m) {
                VStack(alignment: .leading, spacing: MB.Space.xxs) {
                    Text(l.title.isEmpty ? l.name : l.title).mbText(.bodyStrong, color: MB.ink).fixedSize(horizontal: false, vertical: true)
                    Text("\(Int(l.squareMetres.rounded())) m\u{00B2} \u{00B7} \(l.landlord)").mbText(.caption, color: MB.inkSoft)
                }
                Spacer(minLength: MB.Space.s)
                if chosen { MBIconView(.check, size: 18, color: MB.brass) }
            }
            .padding(.vertical, MB.Space.xs)
            .frame(maxWidth: .infinity, minHeight: MB.Space.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(MBRowButtonStyle())
        .overlay(alignment: .bottom) { MBHairline() }
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    @ViewBuilder private func terms(_ e: GameEngine, _ listing: CompanySetup.Listing, _ t: CompanySetup.PremisesTerms, _ city: String) -> some View {
        let cur: Currency = e.homeCurrency
        let upfront: Double = t.deposit + t.fitOut
        MBSegmented(selection: $buy, items: [false, true], title: { (b: Bool) -> String in b ? "Buy" : "Lease" }, style: .range, label: "Lease or buy")
        if buy {
            termFigures([
                MBFigureItem(label: "Price", value: cur.compact(t.purchasePrice)),
                MBFigureItem(label: "Fit-out", value: cur.compact(t.fitOut)),
            ])
            Button("Continue") {
                let purchase: ContractPurchase = .premises(company: companyID, listing: listing.index, city: city)
                done()
                store.push(.contractDeal(purchase))
            }
            .buttonStyle(MBPrimaryButtonStyle(size: .large))
            .accessibilityIdentifier("location-continue")
        } else {
            termFigures([
                MBFigureItem(label: "Deposit", value: cur.compact(t.deposit)),
                MBFigureItem(label: "Fit-out", value: cur.compact(t.fitOut)),
                MBFigureItem(label: "Rent a month", value: cur.compact(t.monthlyRent)),
                MBFigureItem(label: "Needed now", value: cur.compact(upfront)),
            ])
            MBConfirmButton(title: "Open", doneTitle: "Opening", tone: .gold, identifier: "location-open") { open(listing, city) }
                .disabled(Payments.liquid(e.state) < upfront)
        }
    }

    private func termFigures(_ items: [MBFigureItem]) -> some View {
        MBFigureGrid(items: items, columns: 2)
            .mbCard(lift: .flat)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("location-terms")
    }

    private func open(_ listing: CompanySetup.Listing, _ city: String) {
        switch store.act({ (e: inout GameEngine) in e.openLocation(companyID: companyID, cityID: city, listing: listing, buy: false) }) {
        case .ok?:
            MBHaptics.play(.cardLand)
            store.show("The new location is open.", tone: "good")
            done()
        case .notEnoughCash?: MBHaptics.play(.refuse); store.show("You don't have enough for a new location.", tone: "warn")
        default: MBHaptics.play(.refuse); store.show("A new location is not possible here.", tone: "warn")
        }
    }
}
