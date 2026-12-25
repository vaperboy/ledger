import Foundation

public enum SponsorRules {
    public enum Refusal: String, Equatable, Sendable {
        case ownCompany, linkedAccount, badAmount, pairLimit, recipientLimit, moneyBack
    }

    public struct Request: Equatable, Sendable {
        public var amount: Int
        public var ownCompany: Bool
        public var linkedAccount: Bool
        public var pairThisMonth: Int
        public var recipientThisMonth: Int
        public var recipientNewPlayer: Bool
        public var recipientSponsoredSponsor: Bool

        public init(amount: Int, ownCompany: Bool = false, linkedAccount: Bool = false, pairThisMonth: Int = 0, recipientThisMonth: Int = 0,
                    recipientNewPlayer: Bool = false, recipientSponsoredSponsor: Bool = false) {
            self.amount = amount
            self.ownCompany = ownCompany
            self.linkedAccount = linkedAccount
            self.pairThisMonth = pairThisMonth
            self.recipientThisMonth = recipientThisMonth
            self.recipientNewPlayer = recipientNewPlayer
            self.recipientSponsoredSponsor = recipientSponsoredSponsor
        }
    }

    public static func refusal(_ r: Request, tuning: LateTuning = .bundled) -> Refusal? {
        let rules = tuning.sponsor
        if r.ownCompany { return .ownCompany }
        if r.linkedAccount { return .linkedAccount }
        if r.amount < rules.min || r.amount > rules.max { return .badAmount }
        if r.recipientSponsoredSponsor { return .moneyBack }
        if r.pairThisMonth + r.amount > rules.pairMonth { return .pairLimit }
        if r.recipientThisMonth + r.amount > (r.recipientNewPlayer ? rules.newReceiveMonth : rules.receiveMonth) { return .recipientLimit }
        return nil
    }
}

public enum HelpRules {
    public enum Kind: String, CaseIterable, Sendable {
        case sponsor, stand, buy
    }

    public static func points(_ kind: Kind, helpedIsNew: Bool, ownAccount: Bool, friends: Bool, sameDevice: Bool, moneyCameBack: Bool,
                              pairPointsThisMonth: Int, tuning: LateTuning = .bundled) -> Int {
        guard helpedIsNew, !ownAccount, !friends, !sameDevice, !moneyCameBack else { return 0 }
        let rules = tuning.help
        let base: Int
        switch kind {
        case .sponsor: base = rules.sponsorPoints
        case .stand: base = rules.standPoints
        case .buy: base = rules.buyPoints
        }
        return max(0, min(base, rules.pairMonth - pairPointsThisMonth))
    }
}
