import Foundation
import GameCore
import Countries
import Finance

public struct FirstYear: Sendable, Equatable {
    public var demandMult: [Double] = [1.25, 1.15, 1.05, 1.0]
    public var competitionAuthorityEnabled = false
    public var competitionAuthorityWeek = 52
    public var noOverdraftWeeks = 12
    public var startRunwayWeeks = 4
    public var startSavings = 100_000.0
    public var startKeepShare = 0.5
    public var startGrantCapShare = 0.3
    public var startLoanCapMultiple = 8.0

    public init() {}

    public init(json j: JSONValue) {
        if j.isNull { return }
        if !j["demandMult"].array.isEmpty { demandMult = j["demandMult"].array.map { $0.double } }
        if !j["competitionAuthorityEnabled"].isNull { competitionAuthorityEnabled = j["competitionAuthorityEnabled"].bool }
        if !j["competitionAuthorityWeek"].isNull { competitionAuthorityWeek = j["competitionAuthorityWeek"].int }
        if !j["noOverdraftWeeks"].isNull { noOverdraftWeeks = j["noOverdraftWeeks"].int }
        if !j["startRunwayWeeks"].isNull { startRunwayWeeks = j["startRunwayWeeks"].int }
        if !j["startSavings"].isNull { startSavings = j["startSavings"].double }
        if !j["startKeepShare"].isNull { startKeepShare = j["startKeepShare"].double }
        if !j["startGrantCapShare"].isNull { startGrantCapShare = j["startGrantCapShare"].double }
        if !j["startLoanCapMultiple"].isNull { startLoanCapMultiple = j["startLoanCapMultiple"].double }
    }

    public static let bundled: FirstYear = (try? Balance.bundled().firstYear) ?? FirstYear()

    public func demandMultiplier(week: Int) -> Double {
        guard week >= 0, week < 52, !demandMult.isEmpty else { return 1 }
        return demandMult[min(demandMult.count - 1, week / 13)]
    }
    public func noOverdraftActive(_ s: GameState) -> Bool { Gates.ladderOn(s) && s.week < noOverdraftWeeks }

    public static let frozenAction = "bankfrz"

    public static func companyAge(_ co: Company, week: Int) -> Int { week - (co.openedWeek ?? co.foundedWeek) }

    public static func noticeSweep(_ s: inout GameState, balance: Balance) {
        let f = balance.firstYear
        var done = s.rest["fyNotes"] ?? .object([:])
        func due(_ key: String, week: Int) -> Bool {
            guard s.week >= week, s.week < week + 2, done[key].isNull else { return false }
            done[key] = .number(1)
            return true
        }
        if Gates.ladderOn(s), due("overdraft", week: f.noOverdraftWeeks) {
            s.addMessage(from: "Your bank", title: "Overdraft protection has ended",
                         body: "Until now the bank held back any bill your cash could not cover. From now on an account can go into overdraft, and that costs interest. Keep some cash in reserve.",
                         tone: "n")
        }
        if done["tax"].isNull, TaxBills.owed(s) > 0 {
            done["tax"] = .number(1)
            s.addMessage(from: "Your accountant", title: "Tax now adds up in Bank",
                         body: "Nothing is taken from your account by itself. At the end of each quarter you get a bill with 30 days to pay it. You can also pay early, so keep the money aside.",
                         tone: "n", ownID: TaxBills.noticeID(&s))
        }
        if !f.competitionAuthorityEnabled, done["authority"].isNull, s.week >= f.competitionAuthorityWeek {
            done["authority"] = .number(1)
            s.addMessage(from: "Your accountant", title: "The competition authority is watching you",
                         body: "After a year in business the competition authority can look into a company that holds a big share of its market.",
                         tone: "n")
        }
        s.rest["fyNotes"] = done
        guard let first = f.demandMult.first, first > 1 else { return }
        for i in s.companies.indices where s.companies[i].status == .open {
            let age = companyAge(s.companies[i], week: s.week)
            guard age >= 52, age < 54, s.companies[i].raw["fyEnd"] == nil else { continue }
            s.companies[i].set("fyEnd", 1)
            let c = s.companies[i]
            s.addMessage(from: "Your accountant", title: "\(c.name) has finished its first year",
                         body: "New businesses draw extra curiosity in their first year. That boost has now faded, so expect fewer customers unless you keep winning them with price, quality and marketing.",
                         companyID: c.id, tone: "n")
        }
    }
}
