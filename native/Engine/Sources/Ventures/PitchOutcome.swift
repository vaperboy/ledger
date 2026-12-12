import GameCore

public enum PitchPaymentReason: String, Codable, Sendable {
    case samples, marketing, backing, refund
}

public struct PitchPayment: Equatable, Sendable {
    public var owner: OwnerRef
    public var amount: Double
    public var reason: PitchPaymentReason

    public init(owner: OwnerRef, amount: Double, reason: PitchPaymentReason) {
        self.owner = owner
        self.amount = amount
        self.reason = reason
    }
}

public struct PitchOutcome: Equatable, Sendable {
    public var pitch: Pitch
    public var payments: [PitchPayment]
}

public struct PitchConversion: Equatable, Sendable {
    public var pitch: Pitch
    public var venture: Venture
}

public enum PitchError: Error, Equatable, Sendable {
    case emptyName
    case goalTooSmall(least: Double)
    case deadlineNotAllowed
    case notOpen
    case pastDeadline
    case backingTooSmall(least: Double)
    case overGoal(room: Double)
    case belowConvertLine
    case tooManyShares
    case notFounder
}
