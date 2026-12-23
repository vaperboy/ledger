import Foundation
import GameCore
import Countries
import Businesses

enum CoverRenewal {
    static let noticeableChange = 0.1

    static func run(_ s: inout GameState, data: GameData, marketing: MarketingTables) {
        let day = Claims.today(s)
        for id in s.companies.filter({ $0.status.isLive }).map(\.id) {
            guard let i = s.companyIndex(id), needsWork(s.companies[i], day: day) else { continue }
            let w = World(state: s, data: data)
            for row in CoverPricing.policies(s.companies[i], w, data: data, marketing: marketing) where row.isOn {
                settle(&s, companyIndex: i, row, day: day, data: data)
            }
        }
    }

    private static func needsWork(_ co: Company, day: Int) -> Bool {
        let records = co.value("polNo")
        return co.value(CompanyKey.insurance).object.contains { product, on in
            on.bool && (records[product]["r"].isNull || records[product]["p"].isNull || day >= records[product]["r"].int)
        }
    }

    private static func settle(_ s: inout GameState, companyIndex i: Int, _ row: InsurancePolicyRow, day: Int, data: GameData) {
        let co = s.companies[i]
        var records = co.value("polNo")
        var record = records[row.id].isNull ? JSONValue.object(["no": .string("")]) : records[row.id]
        if record["r"].isNull {
            var next = (record["w"].isNull ? day : record["w"].int * 7 + record["d"].int) + Advisers.renewalDays
            while next <= day { next += Advisers.renewalDays }
            record["r"] = .number(Double(next))
        }
        if record["p"].isNull { record["p"] = .number(row.weeklyPremium) }
        if day >= record["r"].int {
            let before = record["p"].double
            if before > 0, row.weeklyPremium > 0, abs(row.weeklyPremium / before - 1) >= noticeableChange {
                let currency = World(state: s, data: data).currency(co)
                s.addMessage(from: "Your insurer", title: "\(row.name) cover renewed at \(co.name)",
                             body: "It renewed by itself and now costs \(currency.amount(monthly(row.weeklyPremium))) a month. A year ago it was \(currency.amount(monthly(before))).",
                             companyID: co.id)
            }
            var next = record["r"].int
            while next <= day { next += Advisers.renewalDays }
            record["r"] = .number(Double(next))
            record["p"] = .number(row.weeklyPremium)
        }
        records[row.id] = record
        s.companies[i].set("polNo", records)
    }

    static func monthly(_ weekly: Double) -> Double { jsRound(weekly * 52 / 12) }
}
