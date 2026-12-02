import Foundation
import GameCore
import Countries
import Finance

public enum PlayerStakes {
    static let key = "pstk"

    public struct Stake: Identifiable, Equatable, Sendable {
        public var id: String
        public var company: String
        public var seller: String
        public var share: Double
        public var paid: Double
        public var week: Int
    }

    public static func all(_ s: GameState) -> [Stake] {
        (s.rest[key]?.array ?? []).map { j in
            Stake(id: j["id"].string, company: j["co"].string, seller: j["by"].string, share: j["sh"].double, paid: j["pd"].double, week: j["w"].int)
        }
    }

    public static func value(_ s: GameState) -> Double { all(s).reduce(0) { $0 + $1.paid } }

    @discardableResult
    public static func book(_ s: inout GameState, id: String, company: String, seller: String, share: Double, paid: Double, tax: Double) -> Bool {
        guard !id.isEmpty, paid > 0, share > 0, !all(s).contains(where: { $0.id == id }) else { return false }
        let pct = NumberStyle.home.percent(share, decimals: 0)
        Payments.playerPays(&s, paid, label: "Bought \(pct) of \(company) from \(seller)")
        if tax > 0 { Payments.playerPays(&s, tax, label: "Transfer tax on \(company)") }
        var list = s.rest[key]?.array ?? []
        list.append(.object(["id": .string(id), "co": .string(company), "by": .string(seller), "sh": .number(share), "pd": .number(paid), "w": .number(Double(s.week))]))
        s.rest[key] = .array(list)
        s.note("You now own \(pct) of \(company), bought from \(seller).", tone: "good")
        return true
    }
}
