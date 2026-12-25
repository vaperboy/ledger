import SwiftUI
import GameCore
import Countries
import Property
import Simulation

extension BuildingKind {
    var purpose: String {
        switch self {
        case .house: return "One home to rent to people in town."
        case .apartments: return "Many homes, each rented to people in town."
        case .mansion: return "One large home for a high rent."
        case .hotel: return "A building for a hotel business, or to let whole."
        case .casino: return "A building for a casino business, or to let whole."
        case .restaurant: return "A place to serve food, or to let whole."
        case .factory: return "Turns materials into goods on production lines."
        case .warehouse: return "Keeps your stock."
        case .farm: return "Grows crops and other raw goods."
        case .shop: return "Shop space to rent out or use yourself."
        case .office: return "Office space to rent out or use yourself."
        case .parking: return "Parking spaces rented to people in town."
        case .dataCentre: return "Server racks for your business, or to let whole."
        }
    }
}

extension BuildWorthRead {
    var rentTitle: String {
        income == .townTenants ? "Rent a month" : "Rent a month if let whole"
    }

    var paybackText: String {
        guard let paybackYears else { return "Never" }
        if paybackYears > 100 { return "Over 100 years" }
        let years: Int = max(1, Int(saturating: paybackYears.rounded()))
        return years == 1 ? "1 year" : "\(years) years"
    }
}

extension BuildingSize {
    var footprintText: String { "\(ground.width) x \(ground.depth) m" }
    var areaText: String { "\(BuildText.size(footprintM2)) footprint, \(BuildText.size(floorAreaM2)) floor area" }
    var heightText: String { "\(Int(saturating: heightM.rounded())) m high" }
}

extension GroundSize {
    var text: String { "\(width) x \(depth) m" }
}

struct BuildWorthCard: View {
    var worth: BuildWorthRead
    var title: String = ""
    var identifier: String
    @Environment(GameStore.self) private var store

    private var left: Double {
        store.engine?.homeCurrency.shownDifference(worth.monthlyRent, [worth.monthlyUpkeep]) ?? worth.monthlyRent - worth.monthlyUpkeep
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !title.isEmpty { Text(title).mbFace(17, 700).fixedSize(horizontal: false, vertical: true) }
            BuildNote(text: worth.kind.purpose)
            BuildLine(label: "Price with land", value: store.buildMoney(worth.totalPrice))
            BuildLine(label: worth.rentTitle, value: store.buildMoney(worth.monthlyRent))
            BuildLine(label: "Upkeep a month", value: store.buildMoney(worth.monthlyUpkeep))
            BuildLine(label: "Insurance, if you want it", value: store.buildMoney(worth.monthlyInsurance))
            BuildLine(label: "Left after upkeep", value: store.buildMoney(left), tint: left > 0 ? MB.gain : MB.caution)
            BuildLine(label: "Pays for itself in", value: worth.paybackText, ruled: false)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }
}

struct PremisesPlacePage: View {
    var item: PropertyItemRead
    var district: String
    @Environment(GameStore.self) private var store
    @State private var selling = false
    @State private var letting = false

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.m) {
            Text(item.title).mbFace(22, 700, MB.ink, .title).fixedSize(horizontal: false, vertical: true)
            BuildNote(text: status)
            VStack(spacing: 0) {
                BuildLine(label: "District", value: district)
                if item.sizeM2 > 0 { BuildLine(label: "Floor space", value: BuildText.size(item.sizeM2)) }
                BuildLine(label: "Worth now", value: store.buildMoney(item.value))
                BuildLine(label: "Rent coming in", value: "\(store.buildMoney(item.monthlyRent)) a month", ruled: false)
            }
            Button("Let it out") { letting = true }
                .buttonStyle(BuildButtonStyle())
                .disabled(item.status != .empty)
                .accessibilityIdentifier("premises-let")
            Button("Sell it") { selling = true }
                .buttonStyle(BuildButtonStyle(kind: .outline))
                .disabled(item.status != .empty)
                .accessibilityIdentifier("premises-sell")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mbSheet(isPresented: $letting, title: "Let out a place", detent: .page) {
            TradeListingEditor(target: .place(item.ref), listed: {}).environment(store)
        }
        .mbSheet(isPresented: $selling, title: "Sell the building", detent: .page) {
            TradeListingEditor(target: .property(item.ref), listed: {}).environment(store)
        }
    }

    private var status: String {
        switch item.status {
        case .usedByBusiness(let name): return "\(name) works here."
        case .rentedOut: return "Rented out."
        default: return "Empty, it earns nothing."
        }
    }
}
