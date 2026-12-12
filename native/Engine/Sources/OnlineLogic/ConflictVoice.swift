import Foundation

public enum ConflictContext: Equatable, Sendable {
    case none, auction(endedSoldToOther: Bool), deal, startupOffer, friend, vote, message, queued
}

public enum Tone: String, Sendable {
    case good, warn, bad, info
}

public struct Voice: Equatable, Sendable {
    public var text: String
    public var rollBack: Bool
    public var refetch: Bool
    public var retry: Bool
    public var tone: Tone

    public init(text: String, rollBack: Bool, refetch: Bool, retry: Bool, tone: Tone) {
        self.text = text
        self.rollBack = rollBack
        self.refetch = refetch
        self.retry = retry
        self.tone = tone
    }
}

public enum ConflictVoice {
    public enum TransportKind: Sendable {
        case offline, timedOut, busy, unknownOutcome, signedOut
    }

    public static let knownKeys: [String] = [
        "not_live", "auction_low", "too_low", "auction_cash", "already_leading", "deal_open",
        "already_friends", "request_pending", "already_set", "market_refund", "not_found",
        "listing_closed", "offer_expired", "changed_meanwhile", "gone", "not_enough_gold",
        "other_device", "save_conflict", "rate_limited", "message_rejected", "not_your_thread",
        "replayed", "insufficient_funds", "deposit_limit", "balance_limit", "not_held", "save_older"
    ]

    public static let confirmedKeys: Set<String> = [
        "already_leading", "deal_open", "already_friends", "request_pending", "already_set"
    ]

    public static func voice(serverKey: String, amount: String, context: ConflictContext) -> Voice {
        func v(_ text: String, rollBack: Bool = true, refetch: Bool = false, retry: Bool = false, tone: Tone = .warn) -> Voice {
            Voice(text: text, rollBack: rollBack, refetch: refetch, retry: retry, tone: tone)
        }
        switch serverKey {
        case "not_live":
            if case .auction(let soldToOther) = context, soldToOther {
                return v("Someone bought it a moment before you. You were not charged.", refetch: true)
            }
            return v("This auction ended before your bid arrived. You were not charged.", refetch: true)
        case "auction_low", "too_low":
            return v("Someone bid first. The lowest bid is now \(amount).", refetch: true)
        case "auction_cash":
            return v("Not enough cash, counting what is held in your bids.")
        case "already_leading":
            return v("You already lead this auction.", rollBack: false, tone: .info)
        case "deal_open":
            return v("You already have a deal open on this.", rollBack: false, tone: .info)
        case "already_friends":
            return v("You are already friends.", rollBack: false, tone: .info)
        case "request_pending":
            return v("A friend request is already waiting.", rollBack: false, tone: .info)
        case "already_set":
            return v("That is already set.", rollBack: false, tone: .info)
        case "market_refund":
            return v("\(amount) was sold to someone else. Your money is back.", tone: .info)
        case "not_found", "listing_closed":
            return v("The seller took \(amount) off the market. Your money is back.", refetch: true)
        case "offer_expired":
            if context == .startupOffer {
                return v("Someone took this stake a moment before you.", refetch: true)
            }
            return v("That offer is no longer open.", refetch: true)
        case "changed_meanwhile":
            return v("This changed while you were looking. Check it and try again.", refetch: true)
        case "gone":
            return v("This is no longer available.", refetch: true)
        case "not_enough_gold":
            return v("You need \(amount) more gold.")
        case "other_device":
            return v("Ledger is open on another device. Use this one to continue.", retry: true)
        case "save_conflict":
            return v("Another device saved this game more recently.")
        case "rate_limited":
            return v("Too many requests. Wait a moment and try again.", retry: true)
        case "message_rejected":
            return v("That message could not be sent.")
        case "not_your_thread":
            return v("That conversation is not yours.")
        case "insufficient_funds":
            return v("Your online account does not have enough money. Move cash in first.")
        case "deposit_limit":
            return v("That is more than you can move online today. Try a smaller amount.")
        case "balance_limit":
            return v("Your online account is full.")
        case "not_held":
            return v("You no longer have that to sell.", refetch: true)
        case "save_older":
            return v("The game online is further along than this one.")
        case "replayed":
            return v("Done.", rollBack: false, tone: .good)
        default:
            return v("That did not go through. Try again.", retry: true)
        }
    }

    public static func transport(_ kind: TransportKind) -> Voice {
        switch kind {
        case .offline:
            return Voice(text: "Could not reach the server. Check your connection and try again.", rollBack: true, refetch: false, retry: true, tone: .warn)
        case .timedOut:
            return Voice(text: "The server took too long. Check your connection and try again.", rollBack: true, refetch: false, retry: true, tone: .warn)
        case .busy:
            return Voice(text: "The server is busy. Try again in a moment.", rollBack: true, refetch: false, retry: true, tone: .warn)
        case .unknownOutcome:
            return Voice(text: "We could not confirm that. Check before you try again.", rollBack: false, refetch: true, retry: false, tone: .warn)
        case .signedOut:
            return Voice(text: "You are signed out. Sign in to continue.", rollBack: true, refetch: false, retry: false, tone: .warn)
        }
    }

    public static func queuedFailure(label: String, reason: String) -> String {
        let lowered = reason.prefix(1).lowercased() + reason.dropFirst()
        let trimmed = lowered.hasSuffix(".") ? String(lowered.dropLast()) : lowered
        return "\(label) was not sent: \(trimmed)."
    }

    public static func queuedExpired(label: String) -> String {
        "\(label) was not sent. It waited too long offline."
    }
}
