import Foundation
import GameCore

extension GameState {
    public func properties(ofBusiness businessID: Int) -> [Property] {
        holdings.used(by: businessID, kind: .building).filter { $0.detail[BuildingDetail.placeKind] == nil }.map { Property(raw: $0.detail) }
    }

    public func properties(of company: Company) -> [Property] { properties(ofBusiness: company.id) }

    public mutating func setProperties(_ list: [Property], ofBusiness businessID: Int) {
        let kept = Set(list.map(\.id))
        for r in holdings.used(by: businessID, kind: .building) where r.detail[BuildingDetail.placeKind] == nil && !kept.contains(r.ref.id) {
            _ = try? holdings.remove(r.ref)
        }
        for p in list {
            let ref = AssetRef(kind: .building, id: p.id)
            if let existing = holdings.record(ref) {
                if existing.detail != p.raw { try? holdings.setDetail(ref, p.raw) }
            } else {
                try? holdings.add(HoldingRecord(ref: ref, owner: playerOwner, usedBy: businessID, detail: p.raw))
            }
        }
    }
}
