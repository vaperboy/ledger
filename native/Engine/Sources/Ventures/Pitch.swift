import GameCore

public enum PitchStatus: String, Codable, Sendable {
    case open, converted, refunded
}

public struct PitchBacking: Codable, Equatable, Sendable {
    public var owner: OwnerRef
    public var amount: Double
    public var week: Int

    public init(owner: OwnerRef, amount: Double, week: Int) {
        self.owner = owner
        self.amount = amount
        self.week = week
    }
}

public struct PitchBacker: Equatable, Sendable {
    public var owner: OwnerRef
    public var amount: Double
}

public struct Pitch: Codable, Equatable, Sendable {
    public var id: Int
    public var name: String
    public var founder: OwnerRef
    public var style: PitchStyle
    public var goal: Double
    public var startedWeek: Int
    public var deadlineWeek: Int
    public var tradeID: String?
    public var cityID: String?
    public var samplesPaid: Double
    public var marketingPaid: Double
    public var backings: [PitchBacking]
    public var status: PitchStatus
    public var endedWeek: Int?
    public var ventureID: Int?
    public var companyID: Int?

    public init(id: Int, name: String, founder: OwnerRef, style: PitchStyle, goal: Double, startedWeek: Int, deadlineWeek: Int, tradeID: String? = nil, cityID: String? = nil, samplesPaid: Double, marketingPaid: Double) {
        self.id = id
        self.name = name
        self.founder = founder
        self.style = style
        self.goal = goal
        self.startedWeek = startedWeek
        self.deadlineWeek = deadlineWeek
        self.tradeID = tradeID
        self.cityID = cityID
        self.samplesPaid = samplesPaid
        self.marketingPaid = marketingPaid
        self.backings = []
        self.status = .open
    }

    public var raised: Double {
        VentureCents.amount(backings.reduce(0) { $0 + VentureCents.cents($1.amount) })
    }

    public var held: Double { status == .open ? raised : 0 }

    public var room: Double {
        VentureCents.amount(max(0, VentureCents.cents(goal) - VentureCents.cents(raised)))
    }

    public var progress: Double { goal > 0 ? min(1, raised / goal) : 0 }

    public var goalReached: Bool { VentureCents.cents(raised) >= VentureCents.cents(goal) }

    public var canConvert: Bool {
        status == .open && VentureCents.cents(raised) * 100 >= VentureCents.cents(goal) * PitchRules.convertPercent
    }

    public var spent: Double { VentureCents.amount(VentureCents.cents(samplesPaid) + VentureCents.cents(marketingPaid)) }

    public var backers: [PitchBacker] {
        var order: [OwnerRef] = []
        var cents: [OwnerRef: Int] = [:]
        for backing in backings {
            if cents[backing.owner] == nil { order.append(backing.owner) }
            cents[backing.owner, default: 0] += VentureCents.cents(backing.amount)
        }
        return order.map { PitchBacker(owner: $0, amount: VentureCents.amount(cents[$0] ?? 0)) }
            .sorted { $0.amount != $1.amount ? $0.amount > $1.amount : "\($0.owner)" < "\($1.owner)" }
    }

    public func backed(by owner: OwnerRef) -> Double {
        VentureCents.amount(backings.filter { $0.owner == owner }.reduce(0) { $0 + VentureCents.cents($1.amount) })
    }

    public func weeksLeft(now: Int) -> Int { max(0, deadlineWeek - now) }

    public func isDue(now: Int) -> Bool { status == .open && now >= deadlineWeek }
}
