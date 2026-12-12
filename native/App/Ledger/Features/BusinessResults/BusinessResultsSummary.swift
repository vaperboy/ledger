import Foundation
import GameCore
import Countries
import Simulation

enum CompanyStatsPeriod: String, CaseIterable, Hashable {
    case month = "This month", year = "This year"
    var kind: ReportPeriodKind { self == .month ? .month : .year }
}

struct BusinessResultsSummary: ScreenSummary {
    struct Warning: Equatable, Sendable {
        enum Tone: Sendable { case loss, caution, info }
        var text: String
        var tone: Tone
    }

    var currency: Currency
    var results: BusinessResults
    var stats: CompanyOverviewStats?
    var warnings: [Warning]
    var recordCount: Int

    static func make(_ e: GameEngine, companyID: Int, period: CompanyStatsPeriod) -> BusinessResultsSummary? {
        guard let company = e.state.company(companyID), let results = e.businessResults(companyID: companyID) else { return nil }
        let currency: Currency = e.currency(for: company)
        let cut: Int = company.int("supCut")
        let billsOwed: Double = e.state.bills.owed("rent", by: company.id) + e.state.bills.owed("other", by: company.id)
        var warnings: [Warning] = []
        if cut >= 2 {
            warnings.append(Warning(text: "Suppliers have stopped delivering stock until the overdue bills are paid.", tone: .loss))
        } else if cut == 1 {
            warnings.append(Warning(text: "Suppliers only deliver stock against cash in your account.", tone: .caution))
        }
        if !warnings.isEmpty && billsOwed > 0 {
            warnings.append(Warning(text: "Rent and supplier bills waiting for month end: \(currency.short(billsOwed)).", tone: .info))
        }
        return BusinessResultsSummary(
            currency: currency, results: results, stats: e.companyOverviewStats(companyID: companyID, period: period.kind),
            warnings: warnings, recordCount: e.supplierRecords(companyID: companyID)?.count ?? 0)
    }
}

struct BusinessResultsBox: ScreenSummary {
    let value: BusinessResultsSummary?
}
