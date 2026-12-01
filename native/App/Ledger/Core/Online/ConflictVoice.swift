import Foundation

enum ConflictContext: Equatable, Sendable {
    case none, auction(endedSoldToOther: Bool), deal, startupOffer, friend, vote, message, queued
}

enum ConflictTone: String, Sendable { case good, warn, bad, info }

struct ConflictVoiceText: Equatable, Sendable {
    var text: String
    var rollBack: Bool
    var refetch: Bool
    var retry: Bool
    var tone: ConflictTone
}

enum ConflictVoice {
    enum TransportKind: Sendable { case offline, timedOut, busy, unknownOutcome, signedOut }

    static let keptKeys: Set<String> = ["already_leading", "deal_open", "already_friends", "request_pending", "already_set"]

    static func voice(serverKey: String, amount: String, context: ConflictContext) -> ConflictVoiceText {
        func make(_ text: String, refetch: Bool = false, retry: Bool = false, tone: ConflictTone = .warn) -> ConflictVoiceText {
            ConflictVoiceText(text: text, rollBack: !keptKeys.contains(serverKey) && serverKey != "changed_meanwhile", refetch: refetch, retry: retry, tone: tone)
        }
        switch serverKey {
        case "not_live":
            if case .auction(let sold) = context, sold { return make("Someone bought it a moment before you. You were not charged.", refetch: true) }
            return make("This auction ended before your bid arrived. You were not charged.", refetch: true)
        case "auction_low", "too_low":
            return make(amount.isEmpty ? "Someone bid first. Check the lowest bid and try again." : "Someone bid first. The lowest bid is now \(amount).", refetch: true)
        case "auction_cash":
            return make("Not enough cash, counting what is held in your bids.")
        case "already_leading":
            return make("You already lead this auction.", tone: .info)
        case "market_refund":
            return make(amount.isEmpty ? "This was sold to someone else. Your money is back." : "\(amount) was sold to someone else. Your money is back.", tone: .info)
        case "listing_closed":
            return make(amount.isEmpty ? "The seller took this off the market. Your money is back." : "The seller took \(amount) off the market. Your money is back.", refetch: true)
        case "offer_expired":
            if context == .startupOffer { return make("Someone took this stake a moment before you.", refetch: true) }
            return make("That offer is no longer open.", refetch: true)
        case "changed_meanwhile":
            return make("This changed while you were looking. Check it and try again.", refetch: true)
        case "gone":
            return make("This is no longer available.", refetch: true)
        case "not_enough_gold":
            return make(amount.isEmpty ? "You do not have enough gold." : "You need \(amount) more gold.")
        case "other_device":
            return make("Ledger is open on another phone. Use this one here to continue.", retry: true)
        case "save_conflict":
            return make("Another phone saved this game more recently.")
        case "rate_limited":
            return make("Too many requests. Wait a moment and try again.", retry: true)
        case "message_rejected":
            return make("That message was not sent.")
        case "not_your_thread":
            return make("That conversation is not yours.")
        default:
            return make("That did not work. Try again.")
        }
    }

    static func transport(_ kind: TransportKind) -> ConflictVoiceText {
        let text: String
        switch kind {
        case .offline: text = "Could not reach the server. Check your connection and try again."
        case .timedOut: text = "The server took too long. Check your connection and try again."
        case .busy: text = "The server is busy. Try again in a moment."
        case .unknownOutcome: text = "Not confirmed. Check your orders before trying again."
        case .signedOut: text = "Sign in to use this."
        }
        return ConflictVoiceText(text: text, rollBack: true, refetch: false, retry: kind != .signedOut, tone: .warn)
    }

    static func queuedRefused(label: String, reason: String) -> String {
        let lowered: String = reason.prefix(1).lowercased() + reason.dropFirst()
        let trimmed: String = lowered.hasSuffix(".") ? String(lowered.dropLast()) : lowered
        return "\(label) was not sent: \(trimmed)."
    }

    static func queuedExpired(label: String) -> String { "\(label) was not sent. It waited too long offline." }

    static func clockOff(minutes: Int) -> String { "Your phone's clock is \(minutes) minutes off. Countdowns follow the server." }
}
