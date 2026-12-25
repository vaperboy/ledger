import Foundation
import GameCore
import Countries
import ComputerPlayers

public enum ComputerLandlords {
    static let idMarker = 1 << 52
    static let slotBits = 20
    public static let stateFundName = "State fund"
    public static let governmentImportsName = "Government imports"
    public static let governmentName = "Government"
    public static let helpDeskName = "Government help desk"

    private static let tradingEnds = ["Supply", "& Co", "Trading", "Partners"]
    private static let characters = ["Cooperative", "Family firm", "Large wholesaler", "Local firm"]

    public static func isWholesaler(_ owner: OwnerRef) -> Bool {
        isComputerPlayer(owner) && owner != .player(DeliveryRules.importSeller)
    }

    public static func countryCode(of owner: OwnerRef) -> String {
        if case .player(let id) = owner { return id.split(separator: "-").dropFirst().first.map(String.init) ?? "" }
        return ""
    }

    private static func slot(_ id: String) -> Int {
        id.split(separator: "-").last.flatMap { Int($0) } ?? Int(HashedRandom.first("slot:\(id)") * 1000) + 1
    }

    public static func wholesalerCharacter(_ owner: OwnerRef) -> String {
        guard case .player(let id) = owner else { return "" }
        return characters[(max(1, slot(id)) - 1) % characters.count]
    }

    public static func wholesalerName(_ owner: OwnerRef, countries: CountryBook) -> String {
        guard case .player(let id) = owner else { return "A venture" }
        let code = countryCode(of: owner)
        guard isWholesaler(owner), let country = countries[code] else { return displayName(owner, countries: countries) }
        let wanted = slot(id)
        let starts = country.companyNameStarts
        let ends = country.pack["names"]["coinEnd"].array.map { $0.string }
        let lasts = country.lastNames
        var taken: Set<String> = []
        var name = ""
        for n in 1...max(1, min(wanted, 64)) {
            let end = tradingEnds[(n - 1) % tradingEnds.count]
            var r = DeterministicRandom(seed: Int(HashedRandom.first("wholesaler:\(code):\(n)") * 1_000_000_000))
            var base = ""
            for attempt in 0..<40 {
                base = (n % 2 == 0 || attempt > 20) && !lasts.isEmpty ? r.pick(lasts) : CompanySetup.coined(starts, endings: ends, &r)
                if !taken.contains(base) { break }
            }
            taken.insert(base)
            name = base + " " + end
        }
        return name
    }

    public enum GovernmentRole: Sendable {
        case imports, land, money
    }

    public static func governmentName(for role: GovernmentRole) -> String {
        switch role {
        case .imports: return governmentImportsName
        case .land: return governmentName
        case .money: return stateFundName
        }
    }

    public static let cityOwner = OwnerRef.player("city")

    public static func supplierName(_ owner: OwnerRef, good: GoodID?, countries: CountryBook) -> String {
        if owner == .player(DeliveryRules.importSeller) {
            return good.map(ServiceHelp.isService) == true ? helpDeskName : governmentImportsName
        }
        return isWholesaler(owner) ? wholesalerName(owner, countries: countries) : displayName(owner, countries: countries)
    }

    public static func shownName(_ owner: OwnerRef, role: GovernmentRole, countries: CountryBook) -> String {
        owner == cityOwner ? "The city" : isComputerPlayer(owner) ? governmentName(for: role) : displayName(owner, countries: countries)
    }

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

    public static func offers(_ s: GameState, cityID: String, countryCode: String, kind: String, wantedSquareMetres: Double, tables: TradeTables, country: Country) -> [HoldingRecord] {
        guard kind != "none", kind != "home", tables.premises[kind] != nil else { return [] }
        let wanted = Int(wantedSquareMetres.rounded())
        let tiers = tables.raw["PL_TIERS"].array
        let landlords = owners(countryCode: countryCode, seed: s.seed)
        guard !landlords.isEmpty, !tiers.isEmpty else { return [] }
        let idleHere = idle(s, cityID: cityID, countryCode: countryCode, kind: kind).filter { $0.detail[BuildingDetail.wanted]?.int == wanted }
        return tiers.indices.map { tier in
            if let existing = idleHere.filter({ $0.detail[BuildingDetail.tierIndex]?.int == tier }).min(by: { $0.ref.id < $1.ref.id }) { return existing }
            return fresh(s, cityID: cityID, countryCode: countryCode, kind: kind, wanted: wanted, tier: tier, tables: tables, country: country, landlords: landlords)
        }
    }

    private static func fresh(_ s: GameState, cityID: String, countryCode: String, kind: String, wanted: Int, tier: Int, tables: TradeTables, country: Country, landlords: [OwnerRef]) -> HoldingRecord {
        let tiers = tables.raw["PL_TIERS"].array
        let tierNames = tables.raw["PL_TIERS_B"].array
        let key = "\(countryCode):\(cityID):\(kind):\(wanted):\(tier)"
        var generation = 0
        while s.holdings.contains(AssetRef(kind: .building, id: idMarker | stablePrefix("\(key):\(generation)") << slotBits)) { generation += 1 }
        let group = "\(key):\(generation)"
        let ref = AssetRef(kind: .building, id: idMarker | stablePrefix(group) << slotBits)
        var r = HashedRandom("\(s.seed):cpl:\(group)")
        let m2 = max(10, (Double(wanted) * tiers[tier][1].double * (1 + r.next() * 0.08) / 5).rounded(.up) * 5)
        let rentFactor = tiers[tier][2].double * (0.94 + r.next() * 0.12)
        let cityName = country.city(cityID)?.name ?? cityID
        let title = PlaceNames.title(seed: s.seed, country: country, cityID: cityID, cityName: cityName, tier: tier, group: group, week: 0, kind: kind)
        let detail: [String: JSONValue] = [
            BuildingDetail.placeKind: .string(kind), BuildingDetail.squareMetres: .number(m2), BuildingDetail.city: .string(cityID),
            BuildingDetail.country: .string(countryCode), BuildingDetail.location: .number(tiers[tier][3].double),
            BuildingDetail.tierName: .string(Competition.isFootTraffic(kind) ? tiers[tier][0].string : tierNames[tier].string), BuildingDetail.tierIndex: .number(Double(tier)),
            BuildingDetail.title: .string(title), BuildingDetail.photoSlot: .number(Double(PlaceNames.photoSlot(seed: s.seed, group: group, index: tier))),
            "rf": .number(rentFactor), BuildingDetail.wanted: .number(Double(wanted))
        ]
        var pick = HashedRandom("\(s.seed):cpo:\(group)")
        return HoldingRecord(ref: ref, owner: landlords[Int(pick.next() * Double(landlords.count)) % landlords.count], usedBy: nil, detail: detail)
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

    private static func pick(_ list: [String], _ r: inout HashedRandom) -> String {
        list.isEmpty ? "" : list[min(list.count - 1, Int(r.next() * Double(list.count)))]
    }
}
