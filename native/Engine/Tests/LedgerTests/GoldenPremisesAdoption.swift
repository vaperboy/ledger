import GameCore
import Businesses

extension GameState {
    mutating func adoptingGoldenPremises() {
        for i in companies.indices {
            let id = companies[i].id
            let raw = companies[i].raw
            if let prem = raw["prem"], prem["m2"].double > 0 {
                let ref = AssetRef(kind: .building, id: (1 << 51) + id)
                let owned = prem["owned"].bool
                var detail: [String: JSONValue] = [
                    BuildingDetail.placeKind: .string(prem["kind"].isNull ? "office" : prem["kind"].string),
                    BuildingDetail.squareMetres: prem["m2"]
                ]
                for (legacy, key) in [("val", BuildingDetail.value), ("cost", BuildingDetail.cost), ("loan", BuildingDetail.loan), ("dep", BuildingDetail.deposit),
                                      ("loc", BuildingDetail.location), ("lname", BuildingDetail.tierName), ("hw", BuildingDetail.housing)] where !prem[legacy].isNull {
                    detail[key] = prem[legacy]
                }
                try? holdings.add(HoldingRecord(ref: ref, owner: owned ? playerOwner : .player("cp-golden-1"), usedBy: id, detail: detail))
                if !owned {
                    startLease(on: ref, tenant: playerOwner, monthlyRent: prem["rent"].double * prem["m2"].double / 12, termMonths: 600)
                }
            }
            let props = raw["props"]?.array ?? []
            setProperties(props.map { Property(raw: $0.object) }, ofBusiness: id)
            for key in ["prem", "props"] { companies[i].raw.removeValue(forKey: key) }
        }
    }
}
