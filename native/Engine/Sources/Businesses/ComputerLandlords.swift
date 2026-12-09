import Foundation
import GameCore
import Countries
import ComputerPlayers

public enum ComputerLandlords {
    public static let sizeLadder: [Double] = [0.3, 0.45, 0.6, 0.8, 1.0, 1.3, 1.7, 2.2, 3.0]
    static let idMarker = 1 << 52
    static let slotBits = 20

    public static func owners(countryCode: String, seed: Int) -> [OwnerRef] {
        ComputerPlayerSeeder.profiles(countryCodes: [countryCode], seed: seed).map(\.owner)
    }

    public static func isComputerPlayer(_ owner: OwnerRef) -> Bool {
        if case .player(let id) = owner { return id.hasPrefix("cp-") }
        return false
    }

    public static func displayName(_ owner: OwnerRef, countries: CountryBook) -> String {
        switch owner {
        case .venture: return "A venture"
        case .player(let id):
            guard id.hasPrefix("cp-") else { return id }
            let code = id.split(separator: "-").dropFirst().first.map(String.init) ?? ""
            var r = HashedRandom("landlord:\(id)")
            let country = countries[code]
            let first = pick(country?.firstNames ?? [], &r)
            let last = pick(country?.lastNames ?? [], &r)
            return [first, last].filter { !$0.isEmpty }.joined(separator: " ")
        }
    }

    public static func idle(_ s: GameState, cityID: String, countryCode: String, kind: String) -> [HoldingRecord] {
        s.holdings.records.filter { r in
            r.ref.kind == .building && r.usedBy == nil && isComputerPlayer(r.owner)
                && r.detail[BuildingDetail.city]?.string == cityID && r.detail[BuildingDetail.country]?.string == countryCode
                && r.detail[BuildingDetail.placeKind]?.string == kind && s.lease(on: r.ref) == nil
        }
    }

    static let bucketsPerDoubling = 3.0

    public static func sizeBucket(_ squareMetres: Double) -> Int { Int((log2(max(1, squareMetres)) * bucketsPerDoubling).rounded()) }

    public static func ensureListings(_ s: inout GameState, cityID: String, countryCode: String, kind: String, wantedSquareMetres: Double, data: GameData) {
        guard kind != "none", kind != "home", data.catalog.tables.premises[kind] != nil, let country = data.countries[countryCode] else { return }
        let bucket = sizeBucket(wantedSquareMetres)
        let base = pow(2, Double(bucket) / bucketsPerDoubling)
        let present = Set(idle(s, cityID: cityID, countryCode: countryCode, kind: kind).filter { $0.detail["bucket"]?.int == bucket }.compactMap { $0.detail["step"]?.int })
        let tiers = data.catalog.tables.raw["PL_TIERS"].array
        let tierNames = data.catalog.tables.raw["PL_TIERS_B"].array
        let landlords = owners(countryCode: countryCode, seed: s.seed)
        guard !landlords.isEmpty, !tiers.isEmpty else { return }
        let cityName = country.city(cityID)?.name ?? cityID
        let foot = Competition.isFootTraffic(kind)
        let prefix = stablePrefix("\(countryCode):\(cityID):\(kind)")
        for step in sizeLadder.indices where !present.contains(step) {
            let slot = nextSlot(s, prefix: prefix)
            var r = HashedRandom("\(s.seed):cpl:\(countryCode):\(cityID):\(kind):\(slot)")
            let tier = min(tiers.count - 1, Int(r.next() * Double(tiers.count)))
            let m2 = max(10, jsRound(base * sizeLadder[step] * (0.92 + r.next() * 0.16) / 5) * 5)
            let rentFactor = tiers[tier][2].double * (0.94 + r.next() * 0.12)
            let title = PlaceNames.title(seed: s.seed, country: country, cityID: cityID, cityName: cityName, tier: tier, group: "\(kind):\(slot)", week: 0, kind: kind)
            let detail: [String: JSONValue] = [
                BuildingDetail.placeKind: .string(kind), BuildingDetail.squareMetres: .number(m2), BuildingDetail.city: .string(cityID),
                BuildingDetail.country: .string(countryCode), BuildingDetail.location: .number(tiers[tier][3].double),
                BuildingDetail.tierName: .string(foot ? tiers[tier][0].string : tierNames[tier].string), BuildingDetail.tierIndex: .number(Double(tier)),
                BuildingDetail.title: .string(title), BuildingDetail.photoSlot: .number(Double(PlaceNames.photoSlot(seed: s.seed, group: "\(kind):\(cityID):\(slot)", index: tier))),
                "rf": .number(rentFactor), "step": .number(Double(step)), "bucket": .number(Double(bucket))
            ]
            let ref = AssetRef(kind: .building, id: idMarker | prefix << slotBits | slot)
            try? s.holdings.add(HoldingRecord(ref: ref, owner: landlords[slot % landlords.count], usedBy: nil, detail: detail))
        }
    }

    public static func takeOver(_ s: inout GameState, building: AssetRef, countryCode: String) {
        guard let landlord = owners(countryCode: countryCode, seed: s.seed).first, let record = s.holdings.record(building) else { return }
        try? s.holdings.transfer(building, to: landlord)
        for i in s.loans.indices where s.loans[i].security == building { s.loans[i].security = nil }
        for key in [BuildingDetail.value, BuildingDetail.cost, BuildingDetail.loan, BuildingDetail.housing, "insured"] where record.detail[key] != nil {
            s.setBuildingDetail(building, key, nil)
        }
    }

    private static func stablePrefix(_ text: String) -> Int {
        var hash: UInt32 = 2166136261
        for unit in text.utf16 { hash ^= UInt32(unit); hash = hash &* 16777619 }
        return Int(hash & 0x0FFF_FFFF)
    }

    private static func nextSlot(_ s: GameState, prefix: Int) -> Int {
        var slot = 0
        while s.holdings.contains(AssetRef(kind: .building, id: idMarker | prefix << slotBits | slot)) { slot += 1 }
        return slot
    }

    private static func pick(_ list: [String], _ r: inout HashedRandom) -> String {
        list.isEmpty ? "" : list[min(list.count - 1, Int(r.next() * Double(list.count)))]
    }
}
