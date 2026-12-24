import Foundation
import GameCore
import Countries
import Businesses

enum CoverRenewal {
    static func run(_ s: inout GameState, data: GameData, marketing: MarketingTables) {
        let day = Claims.today(s)
        for id in s.companies.filter({ $0.status.isLive }).map(\.id) {
            guard let i = s.companyIndex(id), needsWork(s.companies[i], day: day) else { continue }
            var reminded: [(name: String, weekly: Double, day: Int)] = []
            for kind in Cover.held(s.companies[i]) {
                if let note = settle(&s, companyIndex: i, kind, day: day, data: data, marketing: marketing) { reminded.append(note) }
            }
            remind(&s, companyIndex: i, reminded, data: data)
        }
    }

    private static func needsWork(_ co: Company, day: Int) -> Bool {
        Cover.held(co).contains { kind in
            let record = Cover.record(co, kind)
            if record["r"].isNull || record["p"].isNull || record["amt"].isNull { return true }
            return day >= record["r"].int || (day >= record["r"].int - Cover.reminderDays && record["rem"].int != record["r"].int)
        }
    }

    private static func settle(_ s: inout GameState, companyIndex i: Int, _ kind: CoverKind, day: Int, data: GameData,
                               marketing: MarketingTables) -> (name: String, weekly: Double, day: Int)? {
        let w = World(state: s, data: data)
        let co = s.companies[i]
        let rate = marketing.coverRate(kind)
        var record = Cover.record(co, kind)
        if record.isNull { record = .object(["no": .string("")]) }
        if record["r"].isNull {
            var next = (record["w"].isNull ? day : record["w"].int * 7 + record["d"].int) + Cover.renewalDays
            while next <= day { next += Cover.renewalDays }
            record["r"] = .number(Double(next))
        }
        let fresh = Cover.amount(co, kind, level: Cover.level(co, kind), w)
        if record["amt"].isNull { record["amt"] = .number(fresh) }
        if record["p"].isNull { record["p"] = .number(Cover.weeklyPrice(co, kind, amount: record["amt"].double, rate: rate, w)) }
        if day >= record["r"].int {
            record["amt"] = .number(fresh)
            record["p"] = .number(Cover.weeklyPrice(co, kind, amount: fresh, rate: rate, w))
            var next = record["r"].int
            while next <= day { next += Cover.renewalDays }
            record["r"] = .number(Double(next))
        }
        var note: (name: String, weekly: Double, day: Int)?
        if day >= record["r"].int - Cover.reminderDays, record["rem"].int != record["r"].int {
            record["rem"] = record["r"]
            note = (marketing.coverName(kind), Cover.weeklyPrice(co, kind, amount: fresh, rate: rate, w), record["r"].int - day)
        }
        Cover.write(&s, i, kind, record)
        return note
    }

    private static func remind(_ s: inout GameState, companyIndex i: Int, _ notes: [(name: String, weekly: Double, day: Int)], data: GameData) {
        guard !notes.isEmpty else { return }
        let co = s.companies[i]
        let currency = World(state: s, data: data).currency(co)
        let lines = notes.map { "\($0.name): \(currency.amount($0.weekly)) a week" }.joined(separator: ", ")
        let days = notes.map(\.day).min() ?? 0
        s.addMessage(from: "Your insurer", title: "Cover at \(co.name) renews in \(Figures.counted(days, "day", "days"))",
                     body: "It renews by itself at these prices: \(lines). Change or cancel it in Atlas before then.", companyID: co.id)
    }
}
