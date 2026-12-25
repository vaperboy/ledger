import Foundation
import GameCore
import Businesses
import Finance
import LateGame

public struct MuseumLendable: Hashable, Sendable, Identifiable {
    public var id: String
    public var kind: String
    public var title: String
    public var artItemID: String
    public var lentUntil: String?
}

public extension GameEngine {
    internal func luxuryRecord(_ thingID: String) -> JSONValue? {
        guard let id = HomeKey.luxuryID(thingID) else { return nil }
        return state.luxuryRecords.first { $0["id"].int == id }
    }

    func purchaseYear(_ thingID: String) -> Int? {
        luxuryRecord(thingID).map { GameCalendar.year(week: $0["w"].int) }
    }

    func lentUntil(_ thingID: String) -> String? {
        luxuryRecord(thingID).flatMap { $0["lent"].isNull ? nil : $0["lent"].string }
    }

    func museumLendable(_ thingID: String) -> MuseumLendable? {
        guard let record = luxuryRecord(thingID), record["co"].int == 0, !(record["use"].string == "museum" && record["until"].int > state.week) else { return nil }
        if let thing = homeThings().first(where: { $0.id == thingID }) {
            return MuseumLendable(id: thingID, kind: thing.kind.rawValue, title: thing.title, artItemID: thing.artItemID, lentUntil: lentUntil(thingID))
        }
        if let car = cars().first(where: { $0.id == thingID }) {
            return MuseumLendable(id: thingID, kind: "car", title: car.title, artItemID: car.artItemID, lentUntil: lentUntil(thingID))
        }
        return nil
    }

    var lentThings: [MuseumLendable] {
        state.luxuryRecords.filter { !$0["lent"].isNull }.compactMap { museumLendable(HomeKey.luxury($0["id"].int)) }
    }

    @discardableResult
    mutating func lendToMuseum(_ thingID: String, until: String) -> Bool {
        guard museumLendable(thingID) != nil, lentUntil(thingID) == nil, let id = HomeKey.luxuryID(thingID), !until.isEmpty else { return false }
        _ = removeHomeThing(thingID)
        _ = unparkCar(thingID)
        update { s, _, _ in
            s.luxuryRecords = s.luxuryRecords.map { (x: JSONValue) -> JSONValue in
                guard x["id"].int == id else { return x }
                var next = x
                next["lent"] = .string(until)
                return next
            }
        }
        return true
    }

    mutating func bringBackLoans(today: String) {
        guard state.luxuryRecords.contains(where: { !$0["lent"].isNull && $0["lent"].string < today }) else { return }
        update { s, _, _ in
            s.luxuryRecords = s.luxuryRecords.map { (x: JSONValue) -> JSONValue in
                guard !x["lent"].isNull, x["lent"].string < today, case .object(var fields) = x else { return x }
                fields["lent"] = nil
                return .object(fields)
            }
        }
    }
}

extension GameState {
    static let museumTicketKey = "museumTickets"
}

public extension GameEngine {
    var museumTicketsLastWeek: Double { state.rest[GameState.museumTicketKey]?.double ?? 0 }

    var museumTicketsAWeek: Double {
        guard museumIsOpen else { return 0 }
        let rules = LateTuning.bundled.museum
        return Double(min(museumShownCount, rules.ticketPieces) * rules.ticket)
    }

    internal mutating func runMuseumTickets() {
        let income = museumTicketsAWeek
        guard income > 0 || museumTicketsLastWeek > 0 else { return }
        update { s, _, _ in
            if income > 0 {
                Payments.playerReceives(&s, income, label: "Museum tickets")
            }
            s.rest[GameState.museumTicketKey] = income > 0 ? .number(income) : nil
        }
    }
}
