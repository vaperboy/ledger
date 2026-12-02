import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

struct OpsPageDestination: View {
    @Environment(GameStore.self) var store
    @Environment(\.dismiss) private var dismiss
    var part: OpsPart
    var companyID: Int

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            page(e, co)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Company")
        }
    }

    @ViewBuilder private func page(_ e: GameEngine, _ co: Company) -> some View {
        switch part {
        case .setup:
            MBEmptyState(drawing: .nothingFound, title: "Nothing here", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Operations", subtitle: co.name)
        case .premises: premisesPage(e, co)
        case .equipment: CompanyEquipmentScreen(companyID: co.id)
        case .insurance: CompanyCoverageScreen(companyID: co.id)
        case .supply: CompanySupply(engine: e, company: co).mbScreen(title: "Suppliers", subtitle: co.name)
        case .licences: CompanyLicences(engine: e, company: co).mbScreen(title: "Licences", subtitle: co.name)
        }
    }

    @ViewBuilder private func premisesPage(_ e: GameEngine, _ co: Company) -> some View {
        if e.tradeInfo(companyID: co.id)?.family == "rent" {
            CompanyProperties(engine: e, company: co).mbScreen(title: "Properties", subtitle: co.name)
        } else {
            MBEmptyState(drawing: .nothingYet, title: "Premises are in AirStay", actionTitle: "Find a place in AirStay", action: { store.openAirStay(companyID: co.id) })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .mbScreen(title: "Premises", subtitle: co.name)
        }
    }
}

struct StockSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(GameStore.self) var store
    var companyID: Int

    private static let notes: [String] = [
        "Less cash tied up; runs out sooner",
        "Covers a normal week",
        "Rarely runs out; ties up about 40% more cash"
    ]

    var body: some View {
        if let e = store.engine, let co = e.state.company(companyID) {
            content(e, co)
        } else {
            MBEmptyState(drawing: .emptyCompanyGone, title: "This company no longer exists.", actionTitle: "Back", action: { dismiss() })
                .frame(maxWidth: .infinity, minHeight: 360)
                .padding(.top, MB.Space.xxl)
                .accessibilityIdentifier("empty-companyGone")
        }
    }

    private func content(_ e: GameEngine, _ co: Company) -> some View {
        let level: Int = co.int("stockPol", 1)
        let binding = Binding<Int>(get: { level }, set: { (l: Int) in
            store.act { $0.setStockPolicy(companyID: co.id, level: l) }
            store.saved("Stock: \(OpsWords.name(OpsWords.stock, l).lowercased())")
        })
        return VStack(alignment: .leading, spacing: MB.Space.l) {
            MBSegmented(selection: binding, items: [0, 1, 2], title: { (i: Int) -> String in OpsWords.name(OpsWords.stock, i) }, style: .tabs, label: "Stock level")
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                MBRollingFigure(value: co.inventory, currency: e.currency(for: co), role: .cardFigure, kind: .amount)
                Text("tied up in stock").mbText(.caption, color: MB.inkSoft)
            }
            VStack(alignment: .leading, spacing: MB.Space.xs) {
                ForEach(0..<3, id: \.self) { (i: Int) in
                    Text(OpsWords.name(OpsWords.stock, i) + ": " + Self.notes[i])
                        .mbText(.caption, color: i == level ? MB.ink : MB.inkFaint)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
