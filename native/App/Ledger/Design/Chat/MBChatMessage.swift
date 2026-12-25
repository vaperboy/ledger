import Foundation

struct MBChatMessage: Identifiable, Equatable, Codable {
    enum Kind: String, Codable { case theirs, yours, system, offer, figures, payTrack, vote }
    enum Delivery: String, Codable { case local, sending, sent, failed }

    var id: String
    var kind: Kind
    var sender: MBTalkParty? = nil
    var text: String = ""
    var offer: MBChatOffer? = nil
    var figures: [MBChatFigure] = []
    var payTrack: MBPayTrackModel? = nil
    var vote: MBChatVote? = nil
    var day: Int = 0
    var delivery: Delivery = .local
    var receipt: String? = nil
}

struct MBChatOffer: Equatable, Codable {
    enum Decision: String, Codable { case signed, declined, countered }
    struct Detail: Equatable, Codable {
        var label: String
        var value: String
    }

    var kindLine: String
    var amount: Double
    var symbol: String = ""
    var unit: String = ""
    var details: [Detail] = []
    var termTotal: Int? = nil
    var termDone: Int? = nil
    var decision: Decision? = nil
}

struct MBChatFigure: Equatable, Codable, Identifiable {
    enum Tone: String, Codable { case neutral, gain, loss }

    var label: String
    var value: Double
    var currency: String? = nil
    var tone: Tone = .neutral
    var id: String { label }
}

struct MBChatVote: Equatable, Codable {
    struct Seat: Equatable, Codable {
        var face: MBArtKey? = nil
        var name: String
        var yes: Bool?
    }
    enum Result: String, Codable { case carried, rejected }

    var seats: [Seat]
    var yesShare: Double
    var needed: Double
    var result: Result? = nil
}

struct MBPayTrackModel: Equatable, Codable {
    struct Mark: Equatable, Codable {
        var label: String
        var value: Double
    }

    var theirAsk: Double? = nil
    var yourOffer: Double
    var range: ClosedRange<Double>
    var marks: [Mark] = []
    var currency: String = ""
    var asPercent: Bool? = nil
    var gapUnit: String? = nil
}
