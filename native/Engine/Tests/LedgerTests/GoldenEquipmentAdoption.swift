import GameCore

extension GameState {
    mutating func adoptingGoldenEquipment() {
        for i in companies.indices {
            let id = companies[i].id
            let raw = companies[i].raw
            setEquipmentRecords(raw["eq"] ?? .null, for: id)
            setEquipmentUnits(raw["units"] ?? .null, for: id)
            setLeasedEquipment(raw["lease"] ?? .null, for: id)
            setEquipmentLeaseMonthly(raw["eqL"] ?? .null, for: id)
            setVehicles(raw["veh"]?.array ?? [], for: id)
            setVehicleStock(raw["stk"]?.array ?? [], for: id)
            for key in ["eq", "units", "lease", "veh", "stk", "eqL"] { companies[i].raw.removeValue(forKey: key) }
        }
    }
}
