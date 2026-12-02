import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum OpsPart: String, CaseIterable, Hashable {
    case setup = "Operations", premises = "Premises"
    case supply = "Suppliers", equipment = "Equipment", insurance = "Insurance and law firm", licences = "Licences"
}

extension Glyph {
    static let cost = "M12 3 A9 9 0 1 0 12 21 A9 9 0 1 0 12 3 M9 12 H15 M9 9 H15 M9 15 H15"
    static let capacity = "M4 18 A8 8 0 0 1 20 18 M12 18 L16 11"
    static let suppliers = "M3 7 H14 V17 H3 Z M14 10 H18 L21 13 V17 H14 M7 19 A1.5 1.5 0 1 0 7 22 M17 19 A1.5 1.5 0 1 0 17 22"
    static let building = "M5 21 V4 H15 V21 M15 9 H19 V21 M3 21 H21 M8 8 H12 M8 12 H12 M8 16 H12"
}

enum OpsWords {
    static let stock: [String] = ["Lean", "Balanced", "Generous"]
    static func name(_ names: [String], _ i: Int) -> String { names[min(names.count - 1, max(0, i))] }
    static func price(_ l: Double) -> String {
        switch l { case ..<(-1.9): return "Bargain"; case ..<(-0.4): return "Below market"; case ..<0.4: return "At market"; case ..<1.9: return "Premium"; default: return "Luxury" }
    }
}

struct StationSummary: Equatable, Sendable, Identifiable {
    var id: String
    var picture: MBArtKey?
    var icon: MBIcon
    var name: String
    var detail: String
    var gauge: MBObjectGauge?
    var statusText: String?
    var statusState: MBStatusPill.State?
    var target: OpsPart?
    var sheet: Bool
    var leaf: CompanySection?
}

struct ManageSummary: ScreenSummary {
    var stations: [StationSummary]
    var performance: PerformanceSummary

    static func make(_ e: GameEngine, companyID: Int) -> ManageSummary {
        guard let co = e.state.company(companyID) else { return ManageSummary(stations: [], performance: PerformanceSummary.none) }
        let family: String? = e.tradeInfo(companyID: companyID)?.family
        let sections: [CompanySection] = CompanyDetailView.availableSections(co, e)
        let gauge: TradeGauge? = e.tradeGauge(companyID: companyID)
        let licences: [LicenceLine] = e.licences(companyID: companyID)
        let relevance = e.equipmentRelevance(companyID: companyID)
        let owned: [EquipmentMarket.Owned] = e.ownedEquipment(companyID: companyID)
        let needs: [EquipmentMarket.Need] = e.equipmentNeeds(companyID: companyID)
        let cur: Currency = e.currency(for: co)
        var out: [StationSummary] = []

        let level: Int = co.int("stockPol", 1)
        let shelves: MBObjectGauge? = family == "retail" ? gauge.map { (g: TradeGauge) -> MBObjectGauge in
            MBObjectGauge(value: g.fraction, label: "Shelves", tone: g.fraction < 0.25 ? .caution : .brass)
        } : nil
        out.append(StationSummary(id: "manage-stock", picture: .cell(sheet: "items", cell: "warehouse"), icon: .wrench, name: "Stock",
                                  detail: co.inventory > 0 ? cur.short(co.inventory).tidyMoney + " tied up" : "No stock held", gauge: shelves,
                                  statusText: OpsWords.name(OpsWords.stock, level), statusState: .ok, target: nil, sheet: true, leaf: nil))
        out.append(StationSummary(id: "manage-suppliers", picture: .cell(sheet: "items", cell: "van_box"), icon: .wrench, name: "Suppliers",
                                  detail: "Who supplies what you sell", gauge: nil, statusText: nil, statusState: nil, target: .supply, sheet: false, leaf: nil))
        if !licences.isEmpty {
            let held: Int = licences.filter { $0.form.status == "ok" }.count
            let missing: Int = licences.count - held
            out.append(StationSummary(id: "manage-licences", picture: nil, icon: .licence, name: "Licences", detail: "\(held) of \(licences.count) held",
                                      gauge: MBObjectGauge(value: Double(held) / Double(licences.count), label: "Held", tone: missing > 0 ? .caution : .brass),
                                      statusText: missing > 0 ? "\(missing) missing" : "All held", statusState: missing > 0 ? .bad : .ok,
                                      target: .licences, sheet: false, leaf: nil))
        }
        if family == "rent" {
            let portfolio: PropertyPortfolio? = e.propertyPortfolio(companyID: companyID)
            let count: Int = portfolio?.rows.count ?? 0
            out.append(StationSummary(id: "manage-properties", picture: TradeArt.property(kind: co.type, propertyID: 0), icon: .home, name: "Properties",
                                      detail: count == 1 ? "1 property" : "\(count) properties",
                                      gauge: portfolio.map { (p: PropertyPortfolio) -> MBObjectGauge in MBObjectGauge(value: p.occupancy, label: "Let", tone: .brass) },
                                      statusText: nil, statusState: nil, target: .premises, sheet: false, leaf: nil))
        }
        if relevance.machines || relevance.vehicles || relevance.software {
            let missing: Int = needs.filter { $0.ofTrade && $0.need > 0 && $0.have + $0.leased < $0.need }.count
            var seen: [Double] = []
            var worn = 0
            for o in owned {
                for u in o.units {
                    seen.append(u.seenCondition)
                    if u.seenCondition < 0.48 && u.daysInRepair == 0 { worn += 1 }
                }
                for v in o.vehicles {
                    seen.append(v.seenCondition)
                    if v.seenCondition < 0.48 && v.daysInRepair == 0 { worn += 1 }
                }
            }
            let mean: Double = seen.isEmpty ? 0 : seen.reduce(0, +) / Double(seen.count)
            let first: String? = owned.first?.equipmentID
            let status: (String, MBStatusPill.State) = missing > 0 ? ("\(missing) missing", .bad) : worn > 0 ? ("\(worn) need service", .tight) : ("In order", .ok)
            out.append(StationSummary(id: "manage-equipment", picture: first.map { (id: String) -> MBArtKey in TradeArt.equipment(id, tradeID: co.type) }, icon: .wrench,
                                      name: "Equipment", detail: owned.isEmpty ? "None owned" : "\(owned.count) kinds owned",
                                      gauge: seen.isEmpty ? nil : MBObjectGauge(value: mean, label: "Condition", tone: mean < 0.25 ? .loss : mean < 0.48 ? .caution : .brass),
                                      statusText: status.0, statusState: status.1, target: .equipment, sheet: false, leaf: nil))
        }
        if co.status.isLive {
            out.append(StationSummary(id: "manage-protection", picture: .cell(sheet: "items", cell: "security_shield"), icon: .wrench, name: "Protection",
                                      detail: "Insurance, law firm, cyber", gauge: nil, statusText: nil, statusState: nil, target: .insurance, sheet: false, leaf: nil))
        }
        if sections.contains(.energy) {
            out.append(StationSummary(id: "manage-plant", picture: TradeArt.hero(tradeID: co.type, premisesKind: nil, squareMetres: 0, companyID: companyID), icon: .factory,
                                      name: CompanySection.energy.rawValue, detail: "The plant", gauge: gauge.map { (g: TradeGauge) -> MBObjectGauge in MBObjectGauge(value: g.fraction, label: g.label, tone: .brass) },
                                      statusText: nil, statusState: nil, target: nil, sheet: false, leaf: .energy))
        }
        if sections.contains(.salmon) {
            let cohorts = e.salmonCohorts(companyID: companyID)
            let fish: Double = cohorts.reduce(0) { $0 + $1.fish }
            let ready: Double = fish > 0 ? cohorts.reduce(0) { $0 + $1.fish * $1.readyShare } / fish : 0
            out.append(StationSummary(id: "manage-fish", picture: .cell(sheet: "items", cell: "fishing_gear"), icon: .wrench, name: CompanySection.salmon.rawValue,
                                      detail: "The pens", gauge: MBObjectGauge(value: ready, label: "Ready", tone: .brass),
                                      statusText: nil, statusState: nil, target: nil, sheet: false, leaf: .salmon))
        }
        if sections.contains(.club) {
            let fill: Double = e.clubSummary(companyID: companyID)?.fill ?? 0
            out.append(StationSummary(id: "manage-club", picture: TradeArt.hero(tradeID: co.type, premisesKind: nil, squareMetres: 0, companyID: companyID), icon: .team,
                                      name: CompanySection.club.rawValue, detail: "The football club", gauge: MBObjectGauge(value: fill, label: "Stadium full", tone: .brass),
                                      statusText: nil, statusState: nil, target: nil, sheet: false, leaf: .club))
        }
        return ManageSummary(stations: out, performance: PerformanceSummary.make(e.operationsFigures(companyID: companyID)))
    }
}

struct CompanyOperations: View {
    @Environment(GameStore.self) var store
    var engine: GameEngine
    var company: Company
    @Binding var part: OpsPart
    @State private var stockOpen = false

    var body: some View {
        let id: Int = company.id
        let summary: ManageSummary? = store.summary("manage.\(id)") { (e: GameEngine) -> ManageSummary in ManageSummary.make(e, companyID: id) }
        VStack(alignment: .leading, spacing: MB.Space.xxl) {
            if let summary {
                grid(summary)
            }
            CompanyOtherSections(engine: engine, company: company)
        }
        .mbSheet(isPresented: $stockOpen, title: "Stock", detent: .fit) { StockSheet(companyID: id) }
    }

    private func grid(_ s: ManageSummary) -> some View {
        let flat: Bool = s.stations.count > 8
        var items: [MBGridItem] = [MBGridItem(id: "manage-busy", span: .full, kind: .fit, priority: 0)]
        for (n, st) in s.stations.enumerated() { items.append(MBGridItem(id: st.id, span: .half, kind: .half, priority: n + 1)) }
        return MBCardGrid(items: items) { (item: MBGridItem) in
            if item.id == "manage-busy" {
                CompanyPerformance(figures: s.performance)
            } else if let index = s.stations.firstIndex(where: { $0.id == item.id }) {
                let st: StationSummary = s.stations[index]
                MBObjectCard(picture: st.picture, icon: st.icon, name: st.name, detail: st.detail, gauge: st.gauge,
                             statusText: st.statusText, statusState: st.statusState, lift: flat ? .flat : .card, action: { open(st) })
                    .mbStagger(index)
                    .accessibilityIdentifier(st.id)
            }
        }
    }

    private func open(_ st: StationSummary) {
        if st.sheet {
            stockOpen = true
        } else if let target = st.target {
            part = target
        } else if let leaf = st.leaf {
            store.openCompany(company.id, section: leaf)
        }
    }
}

extension Glyph {
    static let opsPrice = "M3 12 L12 3 H20 V11 L11 20 Z M16 8 V8.5"
    static let opsWrench = "M14 4 L20 10 L17 13 L11 7 Z M12 9 L4 18 L6 20 L15 12"
    static let opsBox = "M4 8 L12 4 L20 8 V17 L12 21 L4 17 Z M4 8 L12 12 L20 8 M12 12 V21"
    static let opsRoute = "M3 7 H14 V17 H3 Z M14 10 H18 L21 13 V17 H14"
    static let opsMega = "M4 10 V14 H8 L15 18 V6 L8 10 Z M18 9 C19.5 10.5 19.5 13.5 18 15"
    static let opsPin = "M12 21 C7 15 5 12 5 9 A7 7 0 0 1 19 9 C19 12 17 15 12 21 M12 7 A2 2 0 1 0 12 11 A2 2 0 1 0 12 7"
    static let opsShield = "M12 3 L19 6 V12 C19 16 16 19 12 21 C8 19 5 16 5 12 V6 Z"
}
