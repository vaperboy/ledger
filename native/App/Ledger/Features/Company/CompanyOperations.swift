import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum OpsPart: String, CaseIterable, Hashable {
    case premises = "Premises"
    case equipment = "Equipment", licences = "Licences"
}

enum OpsWords {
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
    var lock: LevelFeature? = nil
}

struct ManageSummary: ScreenSummary {
    var stations: [StationSummary]

    static func make(_ e: GameEngine, companyID: Int) -> ManageSummary {
        guard let co = e.state.company(companyID) else { return ManageSummary(stations: []) }
        let family: String? = e.tradeInfo(companyID: companyID)?.family
        let sections: [CompanySection] = CompanyDetailView.availableSections(co, e)
        let gauge: TradeGauge? = e.tradeGauge(companyID: companyID)
        let licences: [LicenceLine] = e.licences(companyID: companyID)
        let relevance = e.equipmentRelevance(companyID: companyID)
        let owned: [EquipmentMarket.Owned] = e.ownedEquipment(companyID: companyID)
        let needs: [EquipmentMarket.Need] = e.equipmentNeeds(companyID: companyID)
        var out: [StationSummary] = []

        let shelves: MBObjectGauge? = family == "retail" ? gauge.map { (g: TradeGauge) -> MBObjectGauge in
            MBObjectGauge(value: g.fraction, label: "Shelves", tone: g.fraction < 0.25 ? .caution : .brass)
        } : nil
        if !licences.isEmpty {
            let held: Int = licences.filter { $0.form.status == "ok" }.count
            let missing: Int = licences.filter { $0.required && $0.form.status != "ok" }.count
            let extras: Int = licences.count - held - missing
            out.append(StationSummary(id: "manage-licences", picture: nil, icon: .licence, name: "Licences", detail: e.licenceCount(companyID: companyID).words + (missing == 0 && extras > 0 ? ", optional" : ""),
                                      gauge: MBObjectGauge(value: Double(held) / Double(licences.count), label: "Held", tone: missing > 0 ? .caution : .brass),
                                      statusText: missing > 0 ? "\(missing) required missing" : extras > 0 ? "\(extras) optional" : "All held", statusState: missing > 0 ? .bad : .ok,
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
        let places: Int = family == "rent" ? 0 : e.locationLines(companyID: companyID).count
        if places > 0 {
            out.append(StationSummary(id: "manage-places", picture: nil, icon: .building, name: "Places",
                                      detail: Figures.counted(places, "place", "places"), gauge: nil,
                                      statusText: nil, statusState: nil, target: .premises, sheet: false, leaf: nil))
        }
        if relevance.machines || relevance.vehicles || relevance.software {
            let short: [EquipmentMarket.Need] = needs.filter { $0.ofTrade && $0.need > 0 && $0.have < $0.need }
            let missing: Int = short.filter { $0.essential }.count
            let extras: Int = short.count - missing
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
                                      name: "Equipment", detail: (owned.isEmpty ? "None owned" : "\(owned.count) kinds owned") + (missing == 0 && extras > 0 ? ", \(extras) optional" : ""),
                                      gauge: seen.isEmpty ? nil : MBObjectGauge(value: mean, label: "Condition", tone: mean < 0.25 ? .loss : mean < 0.48 ? .caution : .brass),
                                      statusText: status.0, statusState: status.1, target: .equipment, sheet: false, leaf: nil))
        }
        if sections.contains(.energy) {
            out.append(StationSummary(id: "manage-plant", picture: TradeArt.hero(tradeID: co.type, premisesKind: nil, squareMetres: 0, companyID: companyID), icon: .factory,
                                      name: CompanySection.energy.rawValue, detail: CompanySectionScreen.title(.energy, tradeID: co.type), gauge: gauge.map { (g: TradeGauge) -> MBObjectGauge in MBObjectGauge(value: g.fraction, label: g.label, tone: .brass) },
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
        let goods: [SupplierGoodRow] = e.supplierGoods(companyID: companyID)
        if !goods.isEmpty {
            let covered: Int = goods.filter { (r: SupplierGoodRow) -> Bool in r.isCovered }.count
            let missing: Int = goods.count - covered
            out.append(StationSummary(id: "manage-suppliers", picture: nil, icon: .truck, name: CompanySection.suppliers.rawValue,
                                      detail: "Who sells you goods",
                                      gauge: MBObjectGauge(value: Double(covered) / Double(goods.count), label: "Supplied", tone: missing > 0 ? .caution : .brass),
                                      statusText: missing > 0 ? "\(missing) missing" : "All supplied",
                                      statusState: missing > 0 ? .bad : .ok,
                                      target: nil, sheet: false, leaf: .suppliers))
        }
        return ManageSummary(stations: out)
    }
}
