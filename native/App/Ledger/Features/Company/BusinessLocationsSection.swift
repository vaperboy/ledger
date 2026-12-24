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
                                  trailing: { pill(l) })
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
                OpenStoreFlow(companyID: companyID, done: { adding = false })
                    .environment(store)
            }
        }
    }

    @ViewBuilder private func pill(_ l: BusinessLocations.Line) -> some View {
        switch l.status {
        case .trading: if l.isFlagship { MBStatusPill(text: "Main", state: .live) }
        case .fittingOut: MBStatusPill(text: "Not open", state: .tight)
        case .noStaff, .noEquipment: MBStatusPill(text: "Closed", state: .bad)
        }
    }

    private func why(_ status: Stores.Status) -> String? {
        switch status {
        case .trading: return nil
        case .fittingOut(let weeks): return "Opens in \(weeks) \(weeks == 1 ? "week" : "weeks")"
        case .noStaff(let role): return "Needs a spare \(role.lowercased())"
        case .noEquipment(let name): return "Needs a spare \(name.lowercased())"
        }
    }

    private func subtitle(_ l: BusinessLocations.Line, _ e: GameEngine) -> String {
        let cur: Currency = e.homeCurrency
        let place: String = l.cityName.isEmpty ? "" : l.cityName + " \u{00B7} "
        let tenure: String = l.owned ? "owned" : cur.compact(l.monthlyRent) + " / month"
        if let why = why(l.status) { return place + why }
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
