import Foundation

public struct LateTuning: Decodable, Equatable, Sendable {
    public struct NewPlayer: Decodable, Equatable, Sendable {
        public var days: Int
        public var level: Int
        public var reservedShare: Double
        public var starterResaleDays: Int
        public var starterPlaces: Int
    }

    public struct Group: Decodable, Equatable, Sendable {
        public var freeCompanies: Int
        public var midCompanies: Int
        public var midRate: Double
        public var topCompanies: Int
        public var topRate: Double
        public var phaseDays: Int
    }

    public struct LandmarkKind: Decodable, Equatable, Sendable {
        public var price: Int
        public var stages: Int
        public var upkeepMonth: Int
        public var effect: Double
    }

    public struct Landmarks: Decodable, Equatable, Sendable {
        public var materialShare: Double
        public var stageDays: Int
        public var supplierWindowDays: Int
        public var largeGroupCompanies: Int
        public var largeGroupShare: Double
        public var newPlayerShare: Double
        public var oneSupplierShare: Double
        public var unpaidEffect: Double
        public var bridgeCustomers: Double
        public var bridgeReach: Int
        public var kinds: [String: LandmarkKind]
    }

    public struct EventKind: Decodable, Equatable, Sendable {
        public var cost: Int
        public var stands: Int
    }

    public struct Events: Decodable, Equatable, Sendable {
        public var hostEveryDays: Int
        public var cityPerWeek: Int
        public var openStandsDays: Int
        public var stadiumAboveStands: Int
        public var minDaysAhead: Int
        public var maxDaysAhead: Int
        public var visitorsBecomeCustomers: Double
        public var eventDayFootfall: Double
        public var kinds: [String: EventKind]
    }

    public struct Sponsor: Decodable, Equatable, Sendable {
        public var min: Int
        public var max: Int
        public var pairMonth: Int
        public var receiveMonth: Int
        public var newReceiveMonth: Int
        public var returnDays: Int
    }

    public struct Help: Decodable, Equatable, Sendable {
        public var sponsorPoints: Int
        public var standPoints: Int
        public var buyPoints: Int
        public var buyMinimum: Int
        public var pairMonth: Int
        public var windowDays: Int
    }

    public struct DirectorRules: Decodable, Equatable, Sendable {
        public var seatsAbove: Int
        public var groupCut: Double
        public var feeShare: Double
        public var rentCut: Double
    }

    public struct Museum: Decodable, Equatable, Sendable {
        public var minPieces: Int
        public var ticket: Int
        public var ticketPieces: Int
        public var themeSize: Int
    }

    public var museum: Museum
    public var newPlayer: NewPlayer
    public var group: Group
    public var directors: DirectorRules
    public var landmarks: Landmarks
    public var events: Events
    public var sponsor: Sponsor
    public var help: Help

    public static let bundled: LateTuning = {
        guard let url = Bundle.module.url(forResource: "late_game", withExtension: "json", subdirectory: "Resources"),
              let raw = try? Data(contentsOf: url), let tuning = try? JSONDecoder().decode(LateTuning.self, from: raw) else {
            fatalError("late_game.json")
        }
        return tuning
    }()
}
