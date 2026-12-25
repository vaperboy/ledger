import Foundation
import GameCore
import Countries
import Finance
import PlayerMarket

public enum EquipmentMarket {

    static let book: JSONValue = {
        guard let url = Bundle.module.url(forResource: "equipment_brands", withExtension: "json", subdirectory: "Resources"),
              let data = try? Data(contentsOf: url), let json = try? JSONDecoder().decode(JSONValue.self, from: data) else { return .null }
        return json
    }()

    public static var classNames: [String] { book["classNames"].array.map { $0.string } }

    public enum Result: Equatable, Sendable { case ok, notEnoughCash, notPossible }

    public static func newMachinePrice(_ e: EquipmentSpec, company co: Company, _ w: World) -> Double {
        ItemMarket.newPrice(w.state, model: ModelKey.equipment(trade: co.type, equipmentID: e.id), countryCode: co.countryCode,
                            catalogue: UsedPrice.fromBase(e.cost * w.inflationIndex * w.country(co).costIndex, ageYears: 0))
    }

    public static func newVehiclePrice(_ model: String, _ v: TradeTables.VehicleModel, company co: Company, _ w: World) -> Double {
        ItemMarket.newPrice(w.state, model: ModelKey.vehicle(modelID: model), countryCode: co.countryCode,
                            catalogue: UsedPrice.fromBase(v.price * w.inflationIndex * w.country(co).costIndex, ageYears: 0))
    }

    static func wear(_ c: Double) -> String {
        for row in book["wear"].array where c >= row[0].double { return row[1].string }
        return "Heavily worn"
    }
    public static func wearWord(_ c: Double) -> String { wear(c) }

    public static func kind(_ e: EquipmentSpec, tradeID: String, tables: TradeTables) -> String {
        e.vehicleModels != nil ? "veh" : EquipmentUnits.kind(tradeID: tradeID, equipmentID: e.id, tables: tables)
    }

    public static func kindName(_ k: String) -> String {
        ["veh": "Vehicle", "soft": "Software", "svc": "Service", "it": "IT equipment", "pos": "Payment terminal", "tool": "Tools", "furn": "Furniture and fit-out", "mach": "Machine"][k] ?? "Machine"
    }

    public static func canBuyUsed(_ e: EquipmentSpec, tradeID: String, tables: TradeTables) -> Bool {
        let k = kind(e, tradeID: tradeID, tables: tables)
        if e.vehicleModels != nil { return true }
        if k == "soft" || k == "svc" { return false }
        return e.flags.contains("u") || (e.cost < 5_000_000 && e.flags.contains("c") && e.cost > 3000) || ["tool", "it", "furn"].contains(k)
    }

    public static func users(_ state: GameState, _ co: Company) -> Int { state.staff(of: co).count + 1 }

    @discardableResult
    static func openLoan(_ s: inout GameState, name: String, amount: Double, months: Int, extraMargin: Double) -> Int {
        var loan = Loan(raw: [:])
        loan.id = s.makeID()
        loan.kind = "secured"
        loan.name = name
        loan.balance = amount
        loan.originalAmount = amount
        loan.margin = Banking.creditMargin(s.credit) + extraMargin
        loan.termMonths = months
        loan.startWeek = s.week
        loan.monthlyPayment = Banking.payment(principal: amount, margin: loan.margin, months: Double(months), state: s)
        s.loans.append(loan)
        return loan.id
    }

    public static func seen(_ u: JSONValue) -> Double {
        let tc = u["tc"].isNull ? u["cond"].double : u["tc"].double
        let vis = u["vis"].isNull ? tc : u["vis"].double
        let c0 = u["c0"].isNull ? tc : u["c0"].double
        return clamp(vis - (c0 - tc), 0.05, 1)
    }

    public static func endLease(_ s: inout GameState, companyID: Int, equipmentID: String) -> Bool {
        guard let i = s.companyIndex(companyID), !s.leasedEquipment(of: s.companies[i].id)[equipmentID].isNull || !s.equipmentLeaseMonthly(of: s.companies[i].id)[equipmentID].isNull else { return false }
        var lease = s.leasedEquipment(of: s.companies[i].id), eqL = s.equipmentLeaseMonthly(of: s.companies[i].id)
        lease = .object(lease.object.filter { $0.key != equipmentID }); eqL = .object(eqL.object.filter { $0.key != equipmentID })
        s.setLeasedEquipment(lease, for: s.companies[i].id); s.setEquipmentLeaseMonthly(eqL, for: s.companies[i].id)
        return true
    }

    public static func endAllLeases(_ s: inout GameState, companyIndex i: Int) {
        s.setLeasedEquipment(.object([:]), for: s.companies[i].id); s.setEquipmentLeaseMonthly(.object([:]), for: s.companies[i].id)
        s.setVehicles(s.vehicles(of: s.companies[i].id).filter { $0["mode"].string != "lease" }, for: s.companies[i].id)
    }

    public struct Need: Identifiable, Equatable, Sendable {
        public var id: String { equipmentID }
        public var equipmentID: String
        public var name: String
        public var kind: String
        public var have: Double
        public var need: Double
        public var required: Bool
        public var isVehicle: Bool
        public var isSoftware: Bool
        public var newPrice: Double
        public var canUsed: Bool
        public var lifeYears: Double
        public var warrantyYears: Double
        public var ofTrade: Bool = true
        public var essential: Bool = false
    }

    public static func needs(_ s: GameState, companyID: Int, data: GameData) -> [Need] {
        guard let co = s.company(companyID), let bd = data.catalog[co.type] else { return [] }
        let w = World(state: s, data: data)
        let tables = data.catalog.tables
        let std = CompanySetup.standardEquipment(bd, size: co.size)
        return bd.allEquipment.filter { $0.id != "fit" }.map { e in
            let k = kind(e, tradeID: bd.id, tables: tables)
            let price = e.vehicleModels?.first.flatMap { id in tables.vehicles[id].map { newVehiclePrice(id, $0, company: co, w) } } ?? newMachinePrice(e, company: co, w)
            let have = e.vehicleModels != nil ? Double(s.vehicles(of: co.id).filter { $0["eq"].string == e.id }.count) : s.equipmentRecords(of: co.id)[e.id]["n"].double
            let years = EquipmentUnits.warrantyYears(kind: k, vehicleModel: e.vehicleModels?.first, class: 1, price: price, tables: tables, currency: w.currency(co))
            let wanted = PersonalEquipment.rule(bd, e, tables: tables) != nil ? PersonalEquipment.needed(s, co, bd, e, tables: tables) : (std[e.id] ?? (e.isRequired ? 1 : 0))
            return Need(equipmentID: e.id, name: e.name, kind: k, have: have, need: wanted, required: e.isRequired, isVehicle: e.vehicleModels != nil, isSoftware: k == "soft",
                        newPrice: price, canUsed: canBuyUsed(e, tradeID: bd.id, tables: tables), lifeYears: e.lifeYears, warrantyYears: years,
                        ofTrade: !bd.foreignItems.contains(where: { $0.id == e.id }), essential: CompanySetup.opensTheTrade(e, bd, tables: tables))
        }
    }

    public static func health(_ s: GameState, _ co: Company) -> Double? {
        var vals: [Double] = []
        for (_, list) in s.equipmentUnits(of: co.id).object.sorted(by: { $0.key < $1.key }) { for u in list.array { vals.append(seen(u)) } }
        for v in s.vehicles(of: co.id) { vals.append(seen(v)) }
        return vals.isEmpty ? nil : vals.reduce(0, +) / Double(vals.count)
    }
}
