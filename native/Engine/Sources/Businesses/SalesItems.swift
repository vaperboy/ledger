import Foundation
import GameCore
import Countries
import Finance

public enum SalesItems {
    public static let elasticity = -1.5
    public static let ratioRange = 0.3...3.0
    public static let priceFloor = 0.3
    public static let priceCeiling = 1.8
    public static let priceRange = priceFloor...priceCeiling

    static let tradeCeilings: [String: Double] = [
        "bakery": 1.5, "cafe": 1.5, "restaurant": 1.8, "foodtruck": 1.4, "grocery": 1.4, "kiosk": 1.4, "hardware": 1.5, "taxi": 1.4, "courier": 1.5,
        "parking": 1.5, "brewery": 1.6, "barber": 1.6, "carclean": 1.5, "cleaning": 1.5, "handy": 1.6, "gym": 1.7,
        "hotel": 2.2, "nightclub": 2.2, "boutique": 2.2, "cardealer": 1.6, "airline": 2.0, "event": 2.2, "photo": 2.2, "vineyard": 2.2,
        "law": 2.5, "acctfirm": 2.2, "cons": 2.5, "mktg": 2.3, "webdev": 2.2, "dental": 2.2, "physio": 2.0, "security": 1.8, "gamestudio": 2.2,
        "pharmacy": 1.3, "optician": 2.0, "vet": 2.0, "nursery": 1.5, "carehome": 1.5, "florist": 2.0, "butcher": 1.5, "bookshop": 1.3, "jeweller": 2.2,
        "bikeshop": 1.6, "phonerepair": 1.8, "pub": 1.8, "icecream": 1.7, "cinema": 1.6, "theatre": 2.0, "recycling": 1.5, "moving": 1.8, "solar": 1.6, "printer": 1.8,
    ]
    static let familyCeilings: [String: Double] = ["prod": 1.6, "venue": 1.7, "project": 2.0, "logi": 1.5]

    public static func ceiling(for bd: Trade) -> Double { tradeCeilings[bd.id] ?? familyCeilings[bd.family] ?? priceCeiling }
    public static func range(for bd: Trade) -> ClosedRange<Double> { priceFloor...ceiling(for: bd) }
    static let demandRange = 0.02...2.5
    public static let maxItems = 12
    static let key = "items27"

    public struct Item: Equatable, Sendable {
        public var id: String
        public var name: String
        public var isService: Bool
        public var unitShare: Double
        public var ratio: Double
        public var priceMultiplier: Double
        public var discountPercent: Double
        public var discountWeeks: Int
        public var isLocal = false
        public var revenueWeight: Double { unitShare * ratio }
        public var effectiveMultiplier: Double { priceMultiplier * (1 - discountPercent / 100) }
    }

    public enum PriceSetter: Equatable, Sendable {
        case owner
        case advisor
        case manager(name: String)

        public var isOwner: Bool { self == .owner }
        public var label: String {
            switch self { case .owner: return "You"; case .advisor: return "Market advisor"; case .manager(let n): return n }
        }
    }

    public static func priceSetter(_ s: GameState, _ co: Company) -> PriceSetter {
        pricesTakenBack(co) ? .owner : helper(s, co)
    }

    public static func helper(_ s: GameState, _ co: Company) -> PriceSetter {
        if let m = co.managerID { return .manager(name: s.people[m]?.name ?? "Manager") }
        if RoleEffects.filled(s, co, NewItemOptions.advisorRole) { return .advisor }
        return .owner
    }

    static let ownPricesKey = "ownPx"

    public static func pricesTakenBack(_ co: Company) -> Bool { co.value(ownPricesKey).bool }

    public static func setPricesTakenBack(_ s: inout GameState, companyID: Int, _ on: Bool) {
        guard let i = s.companyIndex(companyID) else { return }
        if on { s.companies[i].set(ownPricesKey, true) } else { s.companies[i].raw[ownPricesKey] = nil }
    }

    static let pickKey = "pick1"

    static func localID(_ id: String) -> String {
        guard id.hasPrefix("w"), let sep = id.firstIndex(where: { $0 == "-" || $0 == "_" || $0 == ":" }) else { return id }
        let digits = id[id.index(after: id.startIndex)..<sep]
        guard !digits.isEmpty, digits.allSatisfy(\.isNumber) else { return id }
        return String(id[id.index(after: sep)...])
    }

    static func onSaleNames(_ co: Company, _ bd: Trade) -> Set<String> {
        let hidden = hiddenIDs(co)
        return Set(items(co, bd).filter { !hidden.contains($0.id) }.map { $0.name.lowercased() })
    }


    static func shaped(_ co: Company, _ list: [Item]) -> [Item] {
        let hidden = hiddenIDs(co)
        guard !hidden.isEmpty else { return list }
        let total = list.filter { !hidden.contains($0.id) }.reduce(0.0) { $0 + $1.unitShare }
        return list.map { var it = $0; it.unitShare = hidden.contains(it.id) || total <= 0 ? 0 : it.unitShare / total; return it }
    }

    public static func hiddenIDs(_ co: Company) -> Set<String> {
        let pick = co.value(pickKey)
        var out = Set(pick["hide"].array.map(\.string))
        guard pick["only"].bool else { return out }
        var chosen = Set(pick["keep"].array.map(\.string))
        if !pick["bare"].bool, let core = coreID(co) { chosen.insert(core) }
        for id in co.value(key).array.map({ $0["id"].string }) where !chosen.contains(id) && !isOwnerItemID(id) { out.insert(id) }
        return out
    }

    public static func coreID(_ co: Company) -> String? {
        let first = co.value(key).array.first?["id"].string
        return first?.isEmpty == false ? first : nil
    }

    public static func listedCount(_ co: Company, _ bd: Trade) -> Int {
        let hidden = hiddenIDs(co)
        return stored(co, bd).filter { !hidden.contains($0.id) }.count
    }

    static func rangeFactor(_ co: Company, _ bd: Trade) -> Double {
        let list = stored(co, bd)
        let hidden = hiddenIDs(co)
        let visible = list.filter { !hidden.contains($0.id) }
        guard !visible.isEmpty else { return 0 }
        guard !hidden.isEmpty else { return 1 }
        let total = list.reduce(0.0) { $0 + $1.unitShare }
        guard total > 0 else { return 1 }
        return clamp((visible.reduce(0.0) { $0 + $1.unitShare } / total).squareRoot(), 0.25, 1)
    }

    static func isOwnerItemID(_ id: String) -> Bool {
        if id.hasPrefix(RentalUnits.unitPrefix) { return true }
        return id.count > 1 && id.hasPrefix("n") && id.dropFirst().allSatisfy(\.isNumber)
    }

    static let tradeNouns: [String: [(String, Double, Double)]] = [
        "bakery": [("sourdough", 1.0, 3), ("croissants", 0.8, 4), ("celebration cake", 4.0, 0.6), ("sandwich", 1.3, 2)],
        "cafe": [("coffee", 0.9, 5), ("pastry", 0.8, 3), ("lunch plate", 2.2, 1.5)],
        "restaurant": [("starter", 0.6, 2), ("main course", 1.5, 4), ("dessert", 0.6, 2), ("wine", 1.2, 1.5)],
        "foodtruck": [("signature wrap", 1.2, 4), ("fries", 0.6, 3), ("drink", 0.5, 3)],
        "barber": [("haircut", 1.0, 5), ("beard trim", 0.6, 2), ("full style", 1.8, 1)],
        "gym": [("membership", 1.0, 4), ("class pack", 0.8, 3), ("personal training", 2.5, 1)],
        "cons": [("advisory hour", 1.0, 5), ("workshop", 2.5, 1), ("audit", 3.0, 0.6)],
        "webdev": [("website build", 3.0, 1), ("maintenance plan", 0.5, 4), ("custom feature", 1.5, 2)],
        "grocery": [("fresh produce", 0.8, 4), ("pantry basket", 1.2, 3), ("ready meals", 1.0, 2)],
        "boutique": [("everyday piece", 0.7, 4), ("signature piece", 1.4, 2), ("accessory", 0.4, 3)],
        "wholesale": [("food and drink range", 1.0, 4), ("household and care range", 0.9, 2), ("clothing and goods range", 1.3, 1.5)],
        "fuelstation": [("petrol", 1.0, 4), ("diesel", 1.1, 3), ("shop basket", 0.3, 2)],
        "laundry": [("hotel linen", 1.0, 4), ("restaurant linen", 0.7, 2), ("uniform wash", 0.5, 2)],
        "tutor": [("one-to-one lesson", 1.0, 4), ("group class", 1.6, 2), ("exam course", 2.4, 1)],
        "carclean": [("exterior wash", 1.0, 4), ("full valet", 1.6, 2), ("interior deep clean", 2.4, 1)],
        "photo": [("portrait session", 1.0, 4), ("wedding day", 1.6, 2), ("product shoot", 2.4, 1)],
        "handy": [("flat-pack assembly", 1.0, 4), ("small repairs visit", 1.6, 2), ("painting job", 2.4, 1)],
        "cleaning": [("home cleaning", 1.0, 4), ("office cleaning", 1.6, 2), ("kitchen deep clean", 2.4, 1)],
        "mktg": [("campaign setup", 1.0, 4), ("monthly retainer", 1.6, 2), ("content pack", 2.4, 1)],
        "law": [("contract review", 1.0, 4), ("company formation", 1.6, 2), ("dispute case", 2.4, 1)],
        "acctfirm": [("bookkeeping", 1.0, 4), ("annual accounts", 1.6, 2), ("business advice", 2.4, 1)],
        "staffing": [("temp staffing", 1.0, 4), ("permanent placement", 1.6, 2), ("executive search", 2.4, 1)],
        "drivsk": [("driving lesson", 1.0, 4), ("automatic lesson", 1.6, 2), ("10-lesson block", 2.4, 1)],
        "physio": [("first assessment", 1.0, 4), ("treatment session", 1.6, 2), ("sports massage", 2.4, 1)],
        "estate": [("property valuation", 1.0, 4), ("lettings management", 1.6, 2), ("sales listing", 2.4, 1)],
        "pets": [("dog walk", 1.0, 4), ("grooming", 1.6, 2), ("daycare day", 2.4, 1)],
        "carrepair": [("annual service", 1.0, 4), ("brake and tyre job", 1.6, 2), ("inspection check", 2.4, 1)],
        "dental": [("check-up", 1.0, 4), ("filling", 1.6, 2), ("emergency visit", 2.4, 1)],
        "gamestudio": [("contract coding", 1.0, 4), ("PC game", 1.6, 2), ("mobile game", 2.4, 1)],
        "security": [("guard contract", 1.0, 4), ("site security", 1.6, 2), ("event security", 2.4, 1)],
        "travel": [("package holiday", 1.0, 4), ("flight booking", 1.6, 2), ("hotel stay", 2.4, 1)],
        "insbroker": [("car insurance", 1.0, 4), ("home insurance", 1.6, 2), ("work insurance", 2.4, 1)],
        "finbroker": [("home loan", 1.0, 4), ("buy-to-let loan", 1.6, 2), ("personal loan", 2.4, 1)],
        "optician": [("eye test", 1.0, 4), ("glasses", 1.6, 2), ("designer glasses", 2.4, 1)],
        "vet": [("consultation", 1.0, 4), ("pet vaccination", 1.6, 2), ("operation", 2.4, 1)],
    ]
    static let familyNouns: [String: [(String, Double, Double)]] = [
        "prod": [("classic", 1.0, 4), ("signature", 1.5, 2), ("premium", 2.4, 1)],
        "venue": [("standard", 1.0, 4), ("favourite", 1.4, 2), ("special", 2.0, 1)],
        "retail": [("everyday range", 0.8, 4), ("signature range", 1.3, 2), ("premium range", 2.2, 1)],
        "svc": [("standard service", 1.0, 4), ("extended service", 1.6, 2), ("premium service", 2.4, 1)],
        "project": [("small job", 0.6, 4), ("standard job", 1.0, 3), ("large job", 2.2, 1)],
        "logi": [("standard run", 1.0, 4), ("express run", 1.6, 2), ("bulk run", 2.2, 1)],
        "rent": [("standard let", 1.0, 4), ("premium let", 1.6, 2)],
        "fin": [("basic plan", 1.0, 4), ("plus plan", 1.6, 2)],
        "energy": [("standard supply", 1.0, 4), ("green supply", 1.3, 2)],
        "club": [("entry", 1.0, 4), ("night out", 1.5, 2), ("table", 3.5, 0.5)],
    ]
    static let goodsVenues: Set<String> = ["cafe", "restaurant", "foodtruck", "pub", "icecream"]
    static let productFamilies: Set<String> = ["prod", "retail"]

    public static func isService(_ bd: Trade) -> Bool {
        if productFamilies.contains(bd.family) { return false }
        return !goodsVenues.contains(bd.id)
    }

    static func shortName(_ co: Company) -> String {
        let first = co.name.split(separator: " ").first.map(String.init) ?? co.name
        return first.count >= 2 ? first : co.name
    }

    static func defaults(_ co: Company, _ bd: Trade) -> [Item] {
        let rows = tradeNouns[bd.id] ?? familyNouns[bd.family] ?? [("standard", 1.0, 1)]
        let sumQ = rows.reduce(0.0) { $0 + $1.2 }
        let qs = rows.map { $0.2 / sumQ }
        let norm = zip(rows, qs).reduce(0.0) { $0 + $1.0.1 * $1.1 }
        let short = shortName(co)
        let svc = isService(bd)
        return rows.indices.map { k in
            Item(id: "d\(k)", name: "\(short) \(rows[k].0)", isService: svc, unitShare: qs[k], ratio: rows[k].1 / norm,
                 priceMultiplier: 1, discountPercent: 0, discountWeeks: 0)
        }
    }

    static func decode(_ j: JSONValue) -> Item {
        Item(id: j["id"].string, name: j["n"].string, isService: j["svc"].bool, unitShare: j["q"].double, ratio: j["r"].double,
             priceMultiplier: j["pm"].isNull ? 1 : j["pm"].double, discountPercent: j["dp"].double, discountWeeks: j["dw"].int, isLocal: j["loc"].bool)
    }

    static func encode(_ it: Item) -> JSONValue {
        var out: [String: JSONValue] = ["id": .string(it.id), "n": .string(it.name), "svc": .bool(it.isService), "q": .number(it.unitShare), "r": .number(it.ratio),
                                        "pm": .number(it.priceMultiplier), "dp": .number(it.discountPercent), "dw": .number(Double(it.discountWeeks))]
        if it.isLocal { out["loc"] = .bool(true) }
        return .object(out)
    }

    static func stored(_ co: Company, _ bd: Trade) -> [Item] {
        let raw = co.value(key)
        return raw.isNull ? defaults(co, bd) : raw.array.map { renamed(decode($0), bd) }
    }

    static func renamed(_ item: Item, _ bd: Trade) -> Item {
        guard isPlaceholderID(item.id), let nouns = tradeNouns[bd.id], let filler = familyNouns["svc"], bd.family == "svc" else { return item }
        for (old, new) in zip(filler, nouns) where item.name.hasSuffix(" " + old.0) {
            var out = item
            out.name = String(item.name.dropLast(old.0.count)) + new.0
            return out
        }
        return item
    }

    public static func items(_ co: Company, _ bd: Trade) -> [Item] { shaped(co, stored(co, bd)) }

    static func isStarterList(_ co: Company, _ bd: Trade) -> Bool {
        let now = stored(co, bd), starter = defaults(co, bd)
        return now.count == starter.count && zip(now, starter).allSatisfy { $0.id == $1.id && $0.name == $1.name && $0.unitShare == $1.unitShare && $0.ratio == $1.ratio && $0.priceMultiplier == $1.priceMultiplier }
    }

    static func isPlaceholderID(_ id: String) -> Bool { id.count > 1 && id.hasPrefix("d") && id.dropFirst().allSatisfy(\.isNumber) }

    static func carryingPrices(_ list: [Item], from old: [Item]) -> [Item] {
        list.enumerated().map { k, it in
            let sameSlot = old.indices.contains(k) && isPlaceholderID(old[k].id) ? old[k] : nil
            guard let was = old.first(where: { $0.id == it.id }) ?? sameSlot else { return it }
            var kept = it
            kept.priceMultiplier = was.priceMultiplier
            kept.discountPercent = was.discountPercent
            kept.discountWeeks = was.discountWeeks
            kept.isLocal = was.isLocal
            return kept
        }
    }

    public static func hasOwnPrices(_ co: Company) -> Bool {
        co.value(key).array.contains { (j: JSONValue) -> Bool in (!j["pm"].isNull && j["pm"].double != 1) || j["dp"].double > 0 }
    }

    static func store(_ s: inout GameState, _ i: Int, _ items: [Item]) {
        if isBare(s.companies[i]), isStarterPlaceholder(s.companies[i]) { carryPicks(&s, i, to: items.map(\.id)) }
        s.companies[i].set(key, .array(items.map(encode)))
    }

    private static func carryPicks(_ s: inout GameState, _ i: Int, to ids: [String]) {
        let old = s.companies[i].value(key).array.map { $0["id"].string }
        var pick = s.companies[i].value(pickKey).object
        for list in ["keep", "hide"] {
            pick[list] = .array((pick[list]?.array ?? []).map { entry in
                guard let at = old.firstIndex(of: entry.string), ids.indices.contains(at) else { return entry }
                return .string(ids[at])
            })
        }
        s.companies[i].set(pickKey, .object(pick))
    }

    public struct DemandShape: Equatable, Sendable {
        public var elasticity: Double
        public var reference: Double
        public var brand: Double
        public init(elasticity: Double, reference: Double, brand: Double = 0) { self.elasticity = elasticity; self.reference = reference; self.brand = brand }
        public static let standard = DemandShape(elasticity: 1.5, reference: 1)
        static let belowFactor = 0.75, aboveFactor = 1.3, brandSoftening = 0.3
    }

    public static func shape(_ co: Company, _ bd: Trade, _ w: World) -> DemandShape {
        let members = Competitors.members(w.state, for: co).filter { !$0.cheapEntrant }
        let size = members.reduce(0.0) { $0 + max(0.05, $1.size) }
        let avg = size > 0 ? members.reduce(0.0) { $0 + max(0.05, $1.size) * $1.priceFactor } / size : 1
        let quality = 1 + 0.2 * clamp((co.quality - 50) / 50, -1, 1)
        return DemandShape(elasticity: max(0.8, bd.elasticity), reference: clamp(pow(max(0.1, avg), 0.6) * quality, 0.8, 1.3), brand: Pricing.brandPull(co))
    }

    public static func position(priceRatio r: Double, shape: DemandShape) -> Double { r / shape.reference - 1 }

    static func curve(_ r: Double, _ shape: DemandShape) -> Double {
        let x = r / shape.reference
        let factor = x < 1 ? DemandShape.belowFactor : DemandShape.aboveFactor * (1 - DemandShape.brandSoftening * shape.brand)
        return pow(x, -shape.elasticity * factor)
    }

    public static func demandMultiplier(priceRatio r: Double, shape: DemandShape = .standard) -> Double {
        if abs(r - 1) < 1e-12 { return 1 }
        let c = curve(clamp(r, ratioRange.lowerBound, ratioRange.upperBound), shape) / curve(1, shape)
        return clamp(c, demandRange.lowerBound, demandRange.upperBound)
    }

    static func isNeutral(_ items: [Item]) -> Bool { items.allSatisfy { $0.effectiveMultiplier == 1 } }

    static func loaded(_ co: Company) -> [Item]? {
        let raw = co.value(key)
        return raw.isNull ? nil : shaped(co, raw.array.map(decode))
    }

    public static func demandFactor(_ co: Company, _ bd: Trade? = nil, _ w: World? = nil) -> Double {
        guard let items = loaded(co) else { return 1 }
        guard !isNeutral(items) else { return 1 }
        let sh = bd.flatMap { b in w.map { shape(co, b, $0) } } ?? .standard
        return items.reduce(0.0) { $0 + $1.unitShare * demandMultiplier(priceRatio: $1.effectiveMultiplier, shape: sh) }
    }

    public static func ticketFactor(_ co: Company, _ bd: Trade? = nil, _ w: World? = nil) -> Double {
        guard let items = loaded(co) else { return 1 }
        guard !isNeutral(items) || !hiddenIDs(co).isEmpty else { return 1 }
        let sh = bd.flatMap { b in w.map { shape(co, b, $0) } } ?? .standard
        var g = 0.0, rev = 0.0
        for it in items {
            let d = it.unitShare * demandMultiplier(priceRatio: it.effectiveMultiplier, shape: sh)
            g += d; rev += d * it.ratio * it.effectiveMultiplier
        }
        return g > 0 ? rev / g : 1
    }

    static func weeklyTick(_ s: inout GameState, _ i: Int) {
        let raw = s.companies[i].value(key)
        guard !raw.isNull else { return }
        var items = raw.array.map(decode), changed = false
        for k in items.indices where items[k].discountWeeks > 0 {
            items[k].discountWeeks -= 1
            changed = true
            if items[k].discountWeeks == 0 {
                items[k].discountPercent = 0
                s.note("The discount on \(items[k].name) has ended.", tone: "n", companyID: s.companies[i].id)
            }
        }
        if changed { store(&s, i, items) }
    }

    public static func marketTicket(_ co: Company, _ bd: Trade, _ w: World) -> Double { Pricing.ticket(co, bd, w, withItems: false) }

    static func baseUnits(_ co: Company, _ bd: Trade, _ w: World) -> Double {
        let lw = co.lastWeek
        let g = demandFactor(co)
        let units = (lw.reportedUnits ?? DemandModel.compute(co, bd, w).customers)
        return g > 0 ? units / g : units
    }

    public static func suggestedName(_ co: Company, _ bd: Trade, isService svc: Bool, seed: Int) -> String {
        let existing = Set(items(co, bd).map { $0.name.lowercased() })
        let pool = svc ? ["consultation", "express service", "care plan", "workshop", "premium package", "weekend special"]
                       : ["limited edition", "house special", "seasonal pick", "bestseller", "gift box", "family pack"]
        var h = HashedRandom("\(seed):itemname:\(co.id):\(items(co, bd).count)")
        let start = Int(h.next() * Double(pool.count))
        for k in pool.indices {
            let n = "\(shortName(co)) \(pool[(start + k) % pool.count])"
            if !existing.contains(n.lowercased()) { return n }
        }
        return "\(shortName(co)) item \(items(co, bd).count + 1)"
    }
}
