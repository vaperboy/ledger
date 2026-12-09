import GameCore

public enum PropertyMoneyCategory: String, Codable, Sendable, CaseIterable {
    case plotPurchase, permitFee, constructionMaterials, constructionCrew, projectManagerFee
    case upkeep, repair, insurancePremium, insuranceClaim, rentIncome
}

public enum PropertyNoticeKind: String, Codable, Sendable, CaseIterable {
    case permitGranted, materialsShort, crewShort, constructionDone
    case fire, storm, claimPaid, conditionLow
}

public struct PropertyNotice: Hashable, Codable, Sendable {
    public var kind: PropertyNoticeKind
    public var subjectID: Int

    public init(kind: PropertyNoticeKind, subjectID: Int) {
        self.kind = kind
        self.subjectID = subjectID
    }
}

public enum PropertyEffect: Equatable, Codable, Sendable {
    case pay(Double, PropertyMoneyCategory)
    case receive(Double, PropertyMoneyCategory)
    case purchaseGoods(GoodID, quantity: Int, cost: Double)
    case needGoods(GoodID, quantity: Int)
    case notice(PropertyNotice)
}

extension Array where Element == PropertyEffect {
    public func total(paid category: PropertyMoneyCategory) -> Double {
        reduce(0) { sum, effect in
            switch effect {
            case .pay(let amount, category): return sum + amount
            case .purchaseGoods(_, _, let cost) where category == .constructionMaterials: return sum + cost
            default: return sum
            }
        }
    }

    public func total(received category: PropertyMoneyCategory) -> Double {
        reduce(0) { sum, effect in
            if case .receive(let amount, category) = effect { return sum + amount }
            return sum
        }
    }

    public func hasNotice(_ kind: PropertyNoticeKind) -> Bool {
        contains { if case .notice(let n) = $0 { return n.kind == kind } else { return false } }
    }
}
