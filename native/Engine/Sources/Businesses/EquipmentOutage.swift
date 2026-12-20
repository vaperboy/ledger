import Countries
import Foundation
import GameCore

public enum EquipmentOutage {
    public static let maxLoss = 0.6
    static let kindShare: [String: Double] = ["pos": 0.3, "furn": 0.3]
    public static let otherRequiredShare = 0.4

    public struct Machine: Equatable, Sendable {
        public var id: String
        public var name: String
        public var out: Double
        public var lost: Double
        public var offSale: String?
        public var unitsDown: Int
        public var units: Int
    }

    public struct Result: Equatable, Sendable {
        public var machines: [Machine] = []
        public var kept: Double { machines.reduce(1) { $0 * (1 - $1.lost) } }
        public var lost: Double { 1 - kept }
        public var worst: Machine? { machines.max { $0.lost < $1.lost } }

        public var note: String? {
            guard lost >= 0.005 else { return nil }
            let what = machines.filter { $0.lost > 0 }.sorted { $0.lost > $1.lost }.map { m -> String in
                let all = m.units <= 1 || m.unitsDown >= m.units
                var t = all ? "\(m.name) in repair" : "\(m.name): \(m.unitsDown) of \(m.units) in repair"
                if let off = m.offSale { t += all ? ": \(off) off sale" : ": fewer \(off)" }
                return t
            }
            let pct = Int(saturating: jsRound(lost * 100))
            return what.joined(separator: "; ") + (pct >= 1 ? ", about \(Figures.percentPoints(Double(pct), decimals: 0)) fewer customers served." : ", a few customers fewer served.")
        }
    }

    static func unitsCounted(installed: Double, available: Double, need: Double) -> Double { min(installed, max(available, need)) }

    static func need(_ co: Company, _ bd: Trade, _ e: EquipmentSpec, _ w: World) -> Double {
        if PersonalEquipment.rule(bd, e, tables: w.catalog.tables) != nil { return PersonalEquipment.needed(w.state, co, bd, e, tables: w.catalog.tables) }
        return max(1, jsRound(e.standardCount * co.size))
    }

    static func dependentShare(_ bd: Trade, _ e: EquipmentSpec, _ w: World) -> (share: Double, off: String?) {
        if let link = FoodRecipes.dependentShare(trade: bd.id, equipmentID: e.id) { return (link.share, link.off) }
        if let rl = PersonalEquipment.rule(bd, e, tables: w.catalog.tables) { return (1 - rl.workWithout, nil) }
        let k = EquipmentMarket.kind(e, tradeID: bd.id, tables: w.catalog.tables)
        if let s = kindShare[k] { return (s, nil) }
        if e.vehicleModels != nil || e.limitsCapacity { return (1, nil) }
        return (otherRequiredShare, nil)
    }

    static func unitsDown(_ s: GameState, _ co: Company, _ e: EquipmentSpec) -> Int {
        if e.vehicleModels != nil { return s.vehicles(of: co.id).filter { $0["eq"].string == e.id && $0["down"].double > 0 }.count }
        return s.equipmentUnits(of: co.id)[e.id].array.filter { $0["down"].double > 0 }.count
    }

    public static func compute(_ co: Company, _ bd: Trade, _ w: World) -> Result {
        var r = Result()
        let tables = w.catalog.tables
        for e in bd.equipment where e.isRequired || e.limitsCapacity || PersonalEquipment.rule(bd, e, tables: tables) != nil {
            let installed = CapacityModel.equipmentCount(w.state, co, e)
            guard installed >= 0.01 else { continue }
            let available = CapacityModel.equipmentAvailable(w.state, co, e)
            guard available < installed - 1e-9 else { continue }
            let n = need(co, bd, e, w)
            guard n > 0 else { continue }
            let out = max(0, min(n, installed) - min(n, available)) / n
            guard out > 1e-9 else { continue }
            let dep = dependentShare(bd, e, w)
            let lost = min(maxLoss, out * dep.share)
            guard lost > 0 else { continue }
            r.machines.append(Machine(id: e.id, name: e.name, out: out, lost: lost, offSale: dep.off, unitsDown: unitsDown(w.state, co, e), units: Int(saturating: jsRound(installed))))
        }
        return r
    }
}
