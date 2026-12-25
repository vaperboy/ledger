import Foundation
import GameCore
import Finance

public enum CityWork {
    static let keptJobs = 40
    static let travelWeeks = 2
    static let travelFloor = 50

    public static func owed(_ co: Company) -> Double { co.value(CompanyKey.cityWork)["owed"].double }

    public static func room(_ co: Company, sharePercent: Int) -> Double {
        max(0, (co.lastWeek.revenue - co.lastWeek.accountRevenue) * Double(min(max(sharePercent, 0), 100)) / 100 - owed(co))
    }

    @discardableResult
    public static func accept(_ s: inout GameState, companyID: Int, jobID: String, price: Double, sharePercent: Int? = nil) -> Bool {
        guard let i = s.companyIndex(companyID), s.companies[i].status == .open else { return false }
        let amount = jsRound(price)
        let co = s.companies[i]
        var record = co.value(CompanyKey.cityWork)
        var done = record["ids"].array.map { $0.string }
        let fits = sharePercent.map { amount <= room(co, sharePercent: $0) } ?? true
        guard amount > 0, fits, !done.contains(jobID) else { return false }
        done.append(jobID)
        record["owed"] = .number(owed(co) + amount)
        record["ids"] = .array(done.suffix(keptJobs).map { .string($0) })
        s.companies[i].set(CompanyKey.cityWork, record)
        Payments.companyReceives(&s, companyID: companyID, amount: amount, category: "rev", label: "City job")
        return true
    }

    static func displace(_ co: inout Company, takings: Double) -> Double {
        let part = jsRound(min(owed(co), max(0, takings)))
        guard part > 0 else { return 0 }
        var record = co.value(CompanyKey.cityWork)
        record["owed"] = .number(owed(co) - part)
        co.set(CompanyKey.cityWork, record)
        return part
    }

    public static func setTravel(_ s: inout GameState, companyID: Int, percent: Int) {
        guard let i = s.companyIndex(companyID) else { return }
        var record = s.companies[i].value(CompanyKey.cityWork)
        record["trav"] = .number(Double(min(max(percent, travelFloor), 100)))
        record["travW"] = .number(Double(s.week))
        s.companies[i].set(CompanyKey.cityWork, record)
    }

    public static func travelShare(_ co: Company, week: Int) -> Double {
        let record = co.value(CompanyKey.cityWork)
        guard !record["trav"].isNull, week - record["travW"].int <= travelWeeks else { return 1 }
        return record["trav"].double / 100
    }
}
