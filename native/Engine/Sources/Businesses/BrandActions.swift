import Foundation
import GameCore
import Countries
import Finance

public enum BrandActions {
    public enum Kind: String, CaseIterable, Sendable, Identifiable {
        case newLook, train
        public var id: String { rawValue }
        public var title: String { self == .newLook ? "New look" : "Train everyone" }
        public var gain: Double { self == .newLook ? 10 : 3 }
        public var cooldownWeeks: Int { self == .newLook ? 52 : 26 }
        var base: Double { self == .newLook ? 90_000 : 6_000 }
    }

    public struct Offer: Equatable, Sendable, Identifiable {
        public var kind: Kind
        public var cost: Double
        public var gain: Double
        public var refusal: String?
        public var id: String { kind.id }
    }

    public static func offer(_ s: GameState, companyID: Int, kind: Kind, data: GameData) -> Offer? {
        guard let co = s.company(companyID), co.status.isLive else { return nil }
        let team: Int = s.staff(of: co).count
        let units: Double = kind == .newLook ? max(1, co.size) : Double(max(1, team))
        let cost: Double = jsRound(World(state: s, data: data).currency(co).scaledPrice(kind.base * units))
        let now: Double = kind == .newLook ? co.awareness : co.reputation
        let gain: Double = max(0, min(kind.gain, 100 - now))
        let last = co.value(CompanyKey.brandActions)[kind.rawValue]
        var refusal: String?
        if co.status != .open {
            refusal = "The company must be open."
        } else if kind == .train && team == 0 {
            refusal = "There is no team to train."
        } else if !last.isNull && s.week - last.int < kind.cooldownWeeks {
            let weeks: Int = kind.cooldownWeeks - (s.week - last.int)
            refusal = "Again in \(weeks) \(weeks == 1 ? "week" : "weeks")."
        } else if gain <= 0 {
            refusal = "It cannot get any better."
        } else if s.cash < cost {
            refusal = "Not enough cash."
        }
        return Offer(kind: kind, cost: cost, gain: gain, refusal: refusal)
    }

    public static func run(_ s: inout GameState, companyID: Int, kind: Kind, data: GameData) -> String? {
        guard let offer = offer(s, companyID: companyID, kind: kind, data: data), let i = s.companyIndex(companyID) else { return "That company no longer exists." }
        if let refusal = offer.refusal { return refusal }
        var record = s.companies[i].value(CompanyKey.brandActions)
        if record.isNull { record = .object([:]) }
        record[kind.rawValue] = .number(Double(s.week))
        s.companies[i].set(CompanyKey.brandActions, record)
        if kind == .newLook {
            s.companies[i].awareness = min(100, s.companies[i].awareness + offer.gain)
        } else {
            s.companies[i].reputation = min(100, s.companies[i].reputation + offer.gain)
        }
        Payments.companyPays(&s, companyID: companyID, amount: offer.cost, category: "mkt", label: kind.title)
        return nil
    }
}
