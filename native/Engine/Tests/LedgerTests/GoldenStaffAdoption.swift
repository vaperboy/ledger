import GameCore

extension GameState {
    mutating func adoptingGoldenStaff() {
        for i in companies.indices {
            let id = companies[i].id
            let raw = companies[i].raw
            for m in (raw["staff"]?.array ?? []).map({ StaffMember(raw: $0.object) }) { hireStaff(m, intoBusiness: id) }
            if let manager = raw["mgr"], !manager.isNull {
                appointManager(personID: manager.int, ofBusiness: id, monthlyWage: raw["mgrWage"]?.double ?? 0, profitShare: raw["mgrBonus"]?.double ?? 0)
            }
            for key in ["staff", "mgrWage", "mgrBonus"] { companies[i].raw.removeValue(forKey: key) }
        }
    }
}
