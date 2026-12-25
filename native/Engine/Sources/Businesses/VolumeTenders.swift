import Foundation
import GameCore
import Countries
import Finance

public enum VolumeTenders {
    static let offers: [String: [ProjectTenders.Offer]] = [
        "cleaning": [vol("Cleaning of schools and offices", "muni", true), vol("Cleaning of the hospital wards", "health", true)],
        "webdev": [vol("A booking system for the municipality", "muni", false), vol("Maintenance of a state agency’s website", "state", false)],
        "mktg": [vol("The health trust’s recruitment campaign", "health", false)],
        "acctfirm": [vol("Accounting for the municipal companies", "muni", true)],
        "law": [vol("Legal framework agreement for the county", "county", false)],
        "staffing": [vol("Temporary nurses for the health trust", "health", false), vol("Temporary staff for the municipality", "muni", true)],
        "physio": [vol("Physiotherapy in nursing homes", "muni", true)],
        "dental": [vol("Dental care for the county’s children", "county", true)],
        "security": [vol("Guarding of the municipal buildings", "muni", true), vol("Security at the state offices", "state", false)],
        "carrental": [vol("Pool cars for the municipality", "muni", true)],
        "restaurant": [vol("Meals for the nursing homes", "muni", true)],
        "cafe": [vol("Canteen for the town hall", "muni", true)],
        "foodtruck": [vol("Lunch for the university campus", "uni", true)],
        "hotel": [vol("Rooms for travelling state staff", "state", true), vol("Conference rooms for the county", "county", true)],
        "bakery": [vol("Bread for schools and nursing homes", "muni", true)],
        "taxi": [vol("Patient transport for the health trust", "health", true), vol("School transport", "muni", true)],
        "courier": [vol("Lab samples and internal mail", "health", true)],
        "trucking": [vol("Gravel and road salt transport", "road", false)],
        "airline": [vol("A subsidised regional route", "state", false)],
        "carrepair": [vol("Service of the municipal vehicles", "muni", true)],
        "wh3pl": [vol("Storage and distribution for the health trust", "health", false)],
        "skires": [vol("Ski days for the schools", "muni", true)],
        "indoorski": [vol("Training slots for the ski federation", "state", true)],
        "furniture": [vol("Furniture for a new school", "muni", true)],
        "carehome": [vol("Care places for the municipality", "muni", true)],
        "nursery": [vol("Nursery places for the municipality", "muni", true)],
        "recycling": [vol("Waste collection from municipal buildings", "muni", true)],
        "moving": [vol("Moving services for the county offices", "county", true)],
        "printer": [vol("Printed matter for the municipality", "muni", true)],
        "vet": [vol("Animal care for the shelter", "muni", true)],
    ]

    static func vol(_ title: String, _ buyer: String, _ local: Bool) -> ProjectTenders.Offer {
        ProjectTenders.Offer(title: title, buyer: buyer, local: local, volume: true)
    }

    static let paymentWeeks = 4

    static func capacity(_ co: Company, _ bd: Trade) -> Double {
        let cap = co.lastWeek.capacity
        return max(0.5, cap > 0 ? cap : (bd.normalDemand == 0 ? 1 : bd.normalDemand))
    }

    static func size(_ t: inout ProjectTenders.Tender, _ s: inout GameState, _ co: Company, _ bd: Trade, _ w: World, home: Currency) {
        let tk = Pricing.ticket(co, bd, w)
        let u = max(0.5, jsRound(capacity(co, bd) * (0.1 + s.random.next() * 0.25) * 10) / 10)
        let val = jsRound(u * tk * 52 * 2)
        t.set("u", u); t.set("yrs", 2); t.set("ext", 2); t.set("val", val)
        t.set("cost", home.roundedStep(max(w.currency(co).scaledPrice(4000), val * 0.0015), about: 500))
    }

    static func noRoom(_ t: ProjectTenders.Tender, _ c: Company) -> Bool {
        guard t.isVolume else { return false }
        let room = 1 - c.lastWeek.utilization
        let cap = max(0.5, c.lastWeek.capacity > 0 ? c.lastWeek.capacity : 1)
        return t.unitsPerWeek > cap * room
    }

    static func startText(_ t: ProjectTenders.Tender) -> String {
        "The contract runs \(t.years) years, with up to \(t.extensions) one-year extensions, from next week."
    }

    static func startContract(_ s: inout GameState, _ t: ProjectTenders.Tender, _ co: Company, priceFactor pf: Double, higherQuality: Bool) {
        let terms = VolumeContracts.Terms(name: t.title, customer: t.buyer, units: t.unitsPerWeek, discount: 1 - pf, weeks: 1 + t.years * 52,
                                          paymentWeeks: paymentWeeks, reliability: 1, isPublic: true,
                                          tenderID: t.id, extensions: t.extensions, higherQuality: higherQuality)
        guard VolumeContracts.sign(&s, companyID: co.id, terms: terms) != nil else { return }
        s.note("Won \(t.title.lowercased()): \(jsRound(t.unitsPerWeek * 10) / 10) a week for \(t.years) years.", tone: "good", companyID: co.id)
    }

    static func newRound(_ s: inout GameState, contract c: JSONValue, companyID: Int, data: GameData) {
        guard let co = s.company(companyID), ProjectTenders.catalog[co.type] != nil, let bd = data.catalog[co.type] else { return }
        let w = World(state: s, data: data)
        let home = w.currency(co)
        var t = ProjectTenders.make(&s, co, data: data, home: home)
        t.set("kind", "vol")
        size(&t, &s, co, bd, w, home: home)
        let u = c["u"].double
        t.set("title", c["n"].string); t.set("buyer", c["who"].string); t.set("bk", "muni"); t.set("inc", companyID)
        t.set("u", u); t.set("val", jsRound(u * Pricing.ticket(co, bd, w) * 52 * 2))
        var st = ProjectTenders.load(s)
        st.list.append(t)
        ProjectTenders.save(&s, st)
        s.addMessage(from: c["who"].string, title: "New round: \(c["n"].string)",
                     body: "The contract ends and the work goes out to tender again. \(co.name) can bid as the company that does it today.", companyID: companyID, tone: "n")
    }

    static func qualityUplift(_ co: Company) -> Double {
        let list = co.value(CompanyKey.salesWays)["ct"].array
        if list.isEmpty { return 1 }
        let u = list.filter { !$0["tnd"].isNull && $0["q"].bool }.reduce(0) { $0 + $1["u"].double }
        let all = max(u, co.lastWeek.units)
        return u > 0 && all > 0 ? 1 + 0.03 * u / all : 1
    }
}

extension ProjectTenders.Tender {
    public var isVolume: Bool { str("kind") == "vol" }
    public var unitsPerWeek: Double { num("u") }
    public var years: Int { int("yrs") }
    public var extensions: Int { int("ext") }
    public var incumbentCompanyID: Int { int("inc") }
}
