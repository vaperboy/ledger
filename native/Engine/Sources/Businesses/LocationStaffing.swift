import Foundation
import GameCore
import Countries

enum LocationStaffing {
    static func spread(_ s: inout GameState, businessID: Int, data: GameData) {
        guard let co = s.company(businessID), Delegation.hasManager(co) else { return }
        let records = s.locationRecords(ofBusiness: businessID)
        guard records.count > 1 else { return }
        let staff = s.staff(ofBusiness: businessID).sorted { $0.id < $1.id }
        let ids = records.map { $0.ref.id }
        let want = targets(s, co, records, total: staff.count, data: data)
        var have = [Int](repeating: 0, count: ids.count)
        var movable: [StaffMember] = []
        for m in staff {
            if m.placedByOwner, let loc = m.locationBuildingID, let i = ids.firstIndex(of: loc) { have[i] += 1 } else { movable.append(m) }
        }
        var pool: [StaffMember] = []
        for m in movable {
            if let loc = m.locationBuildingID, let i = ids.firstIndex(of: loc), have[i] < want[i] { have[i] += 1 } else { pool.append(m) }
        }
        for m in pool {
            let i = biggestGap(have: have, want: want)
            have[i] += 1
            if m.locationBuildingID != ids[i] { s.assignStaff(personID: m.id, toBuilding: records[i].ref, byOwner: false) }
        }
    }

    static func place(_ s: inout GameState, businessID: Int, personID: Int, data: GameData) {
        guard let co = s.company(businessID), Delegation.hasManager(co) else { return }
        let records = s.locationRecords(ofBusiness: businessID)
        guard records.count > 1 else { return }
        let staff = s.staff(ofBusiness: businessID)
        let ids = records.map { $0.ref.id }
        let want = targets(s, co, records, total: staff.count, data: data)
        var have = [Int](repeating: 0, count: ids.count)
        for m in staff where m.id != personID { if let loc = m.locationBuildingID, let i = ids.firstIndex(of: loc) { have[i] += 1 } }
        s.assignStaff(personID: personID, toBuilding: records[biggestGap(have: have, want: want)].ref, byOwner: false)
    }

    private static func biggestGap(have: [Int], want: [Int]) -> Int {
        var best = 0
        for i in have.indices where want[i] - have[i] > want[best] - have[best] { best = i }
        return best
    }

    private static func targets(_ s: GameState, _ co: Company, _ records: [HoldingRecord], total: Int, data: GameData) -> [Int] {
        let weights = LocationDemand.weights(records, co, World(state: s, data: data))
        let sum = weights.reduce(0, +)
        guard sum > 0, total > 0 else { return [Int](repeating: 0, count: records.count) }
        let exact = weights.map { $0 / sum * Double(total) }
        var out = exact.map { Int($0) }
        let order = exact.indices.sorted { a, b in
            let ra = exact[a] - Double(out[a]), rb = exact[b] - Double(out[b])
            return ra != rb ? ra > rb : a < b
        }
        for i in order.prefix(max(0, total - out.reduce(0, +))) { out[i] += 1 }
        return out
    }
}
