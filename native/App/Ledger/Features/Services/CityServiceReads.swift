import Foundation
import GameCore
import Property
import Simulation

struct CityServiceReminder: Equatable, Identifiable {
    var job: CityServiceJob
    var name: String
    var trades: [String]
    var hoursLeft: Int
    var advertFee: Double
    var called: Bool { job.stage == "called" }
    var advertised: Bool { job.stage == "advertised" }
    var id: String { job.id }
}

struct CityServiceOfferRead: Equatable, Identifiable {
    var offer: CityServiceOffer
    var from: String
    var what: String
    var price: Double
    var total: Double
    var hoursLeft: Int
    var onMyBuilding: Bool
    var id: String { offer.id }
}

struct CityServiceStreetRead: Equatable, Identifiable {
    var street: String
    var mine: Bool
    var name: String
    var share: Int
    var places: [String]
    var id: String { street }
}

enum CityServiceReads {
    static func key(_ companyID: Int) -> String { "own.\(companyID)" }

    static func hoursLeft(_ expiresAt: Double, now: Date) -> Int { max(0, Int((expiresAt - now.timeIntervalSince1970) / 3600)) }

    static func jobName(_ kind: String?) -> String { kind.flatMap { CityServicesTuning.bundled.kind($0)?.name } ?? "Service" }

    static func reminders(_ inbox: CityServiceInbox, engine: GameEngine, now: Date = Date()) -> [CityServiceReminder] {
        inbox.jobs.map { (job: CityServiceJob) -> CityServiceReminder in
            let fee = CityServiceJobs.advertFee(market: engine.cityServiceMoney(nok: Double(job.market)))
            return CityServiceReminder(job: job, name: jobName(job.kind), trades: job.trades.map { engine.cityServiceTradeName($0) },
                                       hoursLeft: hoursLeft(job.expiresAt, now: now), advertFee: fee)
        }
    }

    static func offers(_ inbox: CityServiceInbox, engine: GameEngine, goods: [String: String] = [:], now: Date = Date()) -> [CityServiceOfferRead] {
        inbox.toAnswer.filter { $0.status == "open" }.map { (offer: CityServiceOffer) -> CityServiceOfferRead in
            let price = engine.cityServiceMoney(nok: Double(offer.price))
            let count = offer.quantity ?? 1
            let what: String
            if offer.sort == "order" {
                let good = offer.listingID.flatMap { goods[$0] }.map { engine.cityServiceGoodName($0) } ?? "goods"
                what = "\(count) \u{00D7} \(good)"
            } else {
                what = jobName(offer.kind)
            }
            return CityServiceOfferRead(offer: offer, from: offer.fromName ?? "A business", what: what, price: price, total: price * Double(count),
                                        hoursLeft: hoursLeft(offer.expiresAt, now: now),
                                        onMyBuilding: offer.jobID.map { id in inbox.jobs.contains { $0.id == id } } ?? false)
        }
    }

    static func nearby(_ jobs: [CityServiceJob], trade: String, inbox: CityServiceInbox?) -> [CityServiceJob] {
        let mine = Set(inbox?.jobs.map(\.id) ?? [])
        let offered = Set(inbox?.sent.filter { $0.status == "open" }.compactMap(\.jobID) ?? [])
        return jobs.filter { $0.trades.contains(trade) && !mine.contains($0.id) && !offered.contains($0.id) && ($0.government || $0.stage == "advertised") }
    }

    private static func customers(_ rows: [CityServiceCustomerRow], trade: String, ids: [String: Int]) -> [CityServiceCustomer] {
        rows.compactMap { (row: CityServiceCustomerRow) -> CityServiceCustomer? in
            guard let id = ids[row.ownerID + "/" + row.company], let area = CityArea(rawValue: row.area) else { return nil }
            return CityServiceCustomer(companyID: id, trade: trade, street: CityServiceAreas.street(address: row.address, area: area), placeID: row.placeID)
        }
    }

    private static func ids(_ rows: [CityServiceCustomerRow], mine companyID: Int) -> [String: Int] {
        var found: [String: Int] = [:]
        var next = -1
        for row in rows.sorted(by: { ($0.ownerID, $0.company) < ($1.ownerID, $1.company) }) {
            let key = row.ownerID + "/" + row.company
            if found[key] != nil { continue }
            if row.mine {
                found[key] = companyID
            } else {
                found[key] = next
                next -= 1
            }
        }
        return found
    }

    static func minutesAway(placeID: String, company: Company, engine: GameEngine, map: CityNeighbourhood) -> Int? {
        guard let record = engine.state.premisesRecord(ofBusiness: company.id),
              let from = engine.state.cityPlaceID(of: record.ref),
              let distance = map.distance(from, placeID) else { return nil }
        return CityStaffHomes.minutes(distance: distance)
    }

    static func travelPercent(companyID: Int, trade: String, rows: [CityServiceCustomerRow]) -> Int {
        CityServiceAreas.companyTravelPercent(companyID, trade: trade, customers: customers(rows, trade: trade, ids: ids(rows, mine: companyID)))
    }

    static func streets(companyID: Int, trade: String, rows: [CityServiceCustomerRow]) -> [CityServiceStreetRead] {
        let known = ids(rows, mine: companyID)
        var names: [Int: String] = [:]
        for row in rows { if let id = known[row.ownerID + "/" + row.company] { names[id] = row.name ?? "A business" } }
        return CityServiceAreas.holds(customers(rows, trade: trade, ids: known)).map { (hold: CityStreetHold) -> CityServiceStreetRead in
            CityServiceStreetRead(street: hold.street.split(separator: ":").last.map(String.init) ?? hold.street, mine: hold.companyID == companyID,
                                  name: names[hold.companyID] ?? "A business", share: hold.sharePercent, places: hold.placeIDs)
        }
    }
}
