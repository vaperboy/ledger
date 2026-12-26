import Foundation
import GameCore
import Countries
import Businesses
import Finance
import Property
import Simulation

enum BusinessPlaceSituation: Equatable {
    case late
    case rentLate
    case closed
    case opening
    case losing
    case paying
    case fine
}

struct PlaceDebt: Equatable {
    var id: Int
    var late: Bool
    var owedNow: Double
    var payoff: Double
    var remaining: Double
    var daily: Double
    var daysLate: Int
}

struct BusinessPlaceSummary: ScreenSummary {
    var exists = true
    var companyName: String = ""
    var tradeID: String = ""
    var tradeName: String = "business"
    var countryCode: String = ""
    var cityID: String = ""
    var cityName: String = ""
    var line: BusinessLocations.Line?
    var address: String = ""
    var subtitle: String = ""
    var landlord: String = ""
    var floors: Int = 1
    var placeID: String = ""
    var rent: Double = 0
    var deposit: Double = 0
    var seats: Int?
    var full = false
    var halfEmpty = false
    var monthsLeft: Int?
    var profit: Double?
    var isLast = true
    var flagship = false
    var steps: Stores.Steps?
    var others: [String] = []
    var debt: PlaceDebt?
    var arrears: Double = 0
    var propertyID: Int?
    var worth: Double = 0
    var rentIn: Double = 0
    var noPlace: NoPlaceRead?
    var canRent = true
    var currency: Currency

    static func make(_ e: GameEngine, companyID: Int, buildingID: Int?, towns: [String: CityTownState]) -> BusinessPlaceSummary {
        guard let co = e.state.company(companyID) else { return BusinessPlaceSummary(exists: false, currency: e.homeCurrency) }
        let lines: [BusinessLocations.Line] = e.locationLines(companyID: companyID)
        var out = BusinessPlaceSummary(currency: e.homeCurrency)
        out.companyName = co.name
        out.tradeID = co.type
        out.tradeName = e.data.catalog[co.type]?.name.lowercased() ?? "business"
        out.countryCode = co.countryCode
        out.cityID = co.cityID
        out.isLast = lines.count < 2
        guard let line = lines.first(where: { (l: BusinessLocations.Line) -> Bool in buildingID.map { l.building.id == $0 } ?? l.isFlagship }) ?? lines.first else {
            out.noPlace = e.noPlaceRead(companyID: companyID, towns: towns)
            out.canRent = BuildingLookSummary.canRent(e, companyID: companyID)
            return out
        }
        out.line = line
        out.flagship = line.isFlagship
        out.cityID = line.cityID
        out.cityName = line.cityName
        out.others = lines.filter { $0.id != line.id && $0.status == .trading }.map { (l: BusinessLocations.Line) -> String in
            e.cityPlace(of: l.building)?.address ?? l.title
        }
        let record = e.state.locationRecords(ofBusiness: companyID).first { $0.ref == line.building }
        if let record { out.countryCode = e.state.countryCode(ofBuilding: record, fallback: co.countryCode) }
        let place: CityPlace? = e.cityPlace(of: line.building)
        out.address = place?.address ?? line.title
        out.floors = place?.floors ?? 1
        out.placeID = e.state.cityPlaceID(of: line.building) ?? ""
        let premises = record.map { e.state.premises(of: $0) }
        out.landlord = premises?.landlord.map { ComputerLandlords.shownName($0, role: .land, countries: e.data.countries) } ?? ""
        if out.landlord.isEmpty && !out.placeID.isEmpty && !line.cityName.isEmpty { out.landlord = "the City of \(line.cityName)" }
        out.rent = line.owned ? 0 : line.monthlyRent
        out.deposit = premises?.deposit ?? 0
        let figures: PlaceFigures? = e.placeFigures(companyID: companyID)[line.id]
        out.seats = figures?.seats
        if let made = figures?.profit {
            out.profit = e.storePayback(companyID: companyID, building: line.id)?.monthly ?? made
        }
        let use: Double? = line.isFlagship ? e.operationsFigures(companyID: companyID)?.capacityUse : nil
        out.full = (use ?? 0) >= 0.95
        out.halfEmpty = use.map { $0 <= 0.5 } ?? false
        out.steps = e.placeSteps(companyID: companyID, building: line.building)
        if !line.owned, let lease = PremisesLease.lease(e.state, building: line.building) {
            out.monthsLeft = max(0, (lease.endsOnDay ?? lease.termEndDay) - PremisesLease.today(e.state)) / MarketCalendar.monthDays
        }
        if !line.owned, let lease = PremisesLease.lease(e.state, building: line.building), lease.missedPayments > 0 {
            out.arrears = lease.arrears
        }
        let open = e.state.openContracts(on: line.building)
        if let contract = open.first(where: { $0.state == .late }) ?? open.first {
            let days: Int = contract.lateSince.map { max(0, PremisesLease.today(e.state) - $0) } ?? 0
            out.debt = PlaceDebt(id: contract.id, late: contract.state == .late, owedNow: contract.owedNow, payoff: contract.payoff,
                                 remaining: contract.remaining, daily: contract.dailyPayment, daysLate: days)
        }
        out.subtitle = line.owned ? (out.debt == nil ? "Yours" : "Yours when it is paid")
            : out.landlord.isEmpty ? "Rented" : "Rented from \(out.landlord)"
        if line.owned {
            if line.building.kind == .building, let built = e.buildBuilding(line.building.id) {
                out.propertyID = built.id
                out.worth = built.value
                switch built.usage {
                case .townTenants, .rentedToPlayer: out.rentIn = built.monthlyRent
                default: break
                }
            }
        }
        return out
    }

    var situation: BusinessPlaceSituation {
        guard let line else { return .fine }
        if debt?.late == true { return .late }
        if arrears > 0 { return .rentLate }
        switch line.status {
        case .noStaff, .noEquipment: return .closed
        case .fittingOut: return .opening
        case .trading: break
        }
        if let profit, profit < 0 { return .losing }
        return debt == nil ? .fine : .paying
    }

    var headline: String {
        guard let line else {
            if noPlace?.atHome == true { return "It works from your home" }
            return canRent ? "This business has no place yet" : "This business needs no place"
        }
        switch situation {
        case .late: return "A payment is late"
        case .rentLate: return "The rent is late"
        case .closed: return "This \(tradeName) is closed today"
        case .opening:
            guard case .fittingOut(let weeks) = line.status, weeks > 0 else { return "It opens soon" }
            return weeks == 1 ? "It opens in 1 week" : "It opens in \(weeks) weeks"
        case .losing: return "It loses \(currency.compact(abs(profit ?? 0))) a month"
        case .paying: return "You are still paying for this one"
        case .fine:
            if let profit, profit >= 1 { return "It makes \(currency.compact(profit)) a month" }
            return line.owned ? "\(companyName) works here." : "\(companyName) is here."
        }
    }

    var sentence: String {
        guard let line else {
            guard let noPlace else { return "" }
            if noPlace.atHome { return "That costs nothing. With \(noPlace.crowdedFrom) people or more, the team gets unhappy until it moves to an office." }
            return canRent ? "Find a place, or build your own." : ""
        }
        switch situation {
        case .late: return "Pay it, and everything works again. Until then you cannot sell or close this place."
        case .rentLate: return "It is taken from your account when rent is next due. If it stays unpaid, the landlord can end the lease."
        case .closed: return closedSentence(line)
        case .opening: return openingSentence
        case .losing:
            if line.owned { return "It spends more than it takes in. Look at prices and pay." }
            return (profit ?? 0) + rent >= 0 ? "The rent is more than it earns. More customers would help."
                : "It spends more than it takes in. Look at prices and pay."
        case .paying: return "You can close or sell it when it is paid off."
        case .fine:
            if line.owned { return "You own the place, so it pays no rent." }
            let what: String = floors > 1 ? "the street floor" : "the place"
            return landlord.isEmpty ? "You rent \(what)." : "You rent \(what) from \(landlord)."
        }
    }

    private func closedSentence(_ line: BusinessLocations.Line) -> String {
        let missing: String
        switch line.status {
        case .noStaff(let role): missing = role.lowercased()
        case .noEquipment(let name): missing = name.lowercased()
        default: return ""
        }
        var out: String = "It needs one more \(missing)."
        if let other = others.first { out += others.count == 1 ? " Your other one is on \(other)." : " Your others are still open." }
        return out
    }

    private var openingSentence: String {
        guard let steps else { return "" }
        if !steps.team, let role = steps.role { return "Your new \(tradeName) needs \(Self.a(role.lowercased())) before then." }
        if !steps.equipment { return "Your new \(tradeName) needs its equipment before then." }
        return "The rooms are being fitted out."
    }

    static func a(_ noun: String) -> String {
        guard let first = noun.first else { return noun }
        return ("aeiou".contains(first) ? "an " : "a ") + noun
    }
}
