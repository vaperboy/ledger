import XCTest
import Foundation
import GameCore
import Countries
import Finance
import Employees
@testable import Businesses
@testable import Simulation

enum FirstCompanyStyle: String, CaseIterable { case standard, careful, careless }

struct FirstCompanyRun {
    var profit = 0.0
    var later = 0.0
    var books: [String: Double] = [:]
    var weeks: [String] = []
    var open = false
}

enum FirstCompanyProbe {
    static func play(_ trade: String, seed: Int, style: FirstCompanyStyle, country: String = "UK", weeks: Int = 26) throws -> FirstCompanyRun {
        var e = try GameEngine.newGame(countryCode: country, playerName: "New", seed: seed, story: .fresh, tradeID: trade)
        var run = FirstCompanyRun()
        guard let id = e.state.companies.first?.id, let bd = e.data.catalog[trade] else { return run }
        var careless = Choices()
        careless.price = 1.3
        if style == .careless {
            e.update { s, data, _ in
                guard let i = s.companyIndex(id) else { return }
                _ = CompanySetup.hireTeam(&s, companyID: id, needs: DecisionsProbe.targets(bd, s.companies[i], factor: 1).map { (role: $0.role, count: max(0, $0.count)) }, data: data)
            }
            DecisionsProbe.marketing(&e, id, level: 3)
        }
        if style == .careful { DecisionsProbe.marketing(&e, id, level: 1) }
        if style == .careful {
            for choice in SalesItems.choices(e.state.companies[0], bd) where !choice.isOffered { _ = e.setItemOffered(companyID: id, itemID: choice.id, on: true) }
        }
        let team = Dictionary(grouping: e.state.staff(ofBusiness: id), by: \.role).mapValues(\.count)
        for day in 0..<(weeks * 7) {
            DecisionsProbe.drained {
                if style != .careless { e.update { s, _, _ in OwnerAttention.stamp(&s, companyID: id) } }
                if day % 7 == 0 {
                    e.update { s, data, _ in
                        guard let co = s.company(id), co.status.isLive else { return }
                        if style != .careless {
                            for (role, want) in team.sorted(by: { $0.key < $1.key }) {
                                let have = s.staff(ofBusiness: id).filter { $0.role == role }.count
                                if have < want { _ = CompanySetup.hireTeam(&s, companyID: id, needs: [(role: role, count: want - have)], data: data) }
                            }
                        } else {
                            DecisionsProbe.prices(&s, id, bd, careless, data: data)
                        }
                    }
                }
                e.nextDay()
                e.payTaxBillIfAffordable()
                for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
                if day % 7 == 6, let co = e.state.company(id) {
                    let lw = co.value("lastW")
                    run.weeks.append("w\(day / 7 + 1) \(co.status.rawValue) rev=\(Int(co.lastWeekRevenue)) units=\(Int(co.lastWeek.units)) D=\(Int(lw["D"].double)) cap=\(Int(lw["cap"].double)) staff=\(e.state.staff(of: co).map(\.role).sorted()) aw=\(Int(co.awareness)) rep=\(Int(co.reputation)) cash=\(Int(e.state.cash))")
                }
            }
        }
        guard let co = e.state.company(id) else { return run }
        run.open = co.status == .open
        run.books = co.activity.total
        let months = co.activityHistory
        run.profit = months.reduce(0) { $0 + $1.profit }
        run.later = months.suffix(3).reduce(0) { $0 + $1.profit }
        return run
    }
}

final class FirstCompanyProbeTests: XCTestCase {
    func testPrintFirstCompanies() throws {
        guard let out = DecisionsProbe.environment["LEDGER_FIRST_OUT"] else { return }
        let trades = DecisionsProbe.environment["LEDGER_TRADES"]?.split(separator: ",").map(String.init) ?? TradeUnlocks.starterIDs
        let styles = DecisionsProbe.environment["LEDGER_STYLES"]?.split(separator: ",").compactMap { FirstCompanyStyle(rawValue: String($0)) } ?? FirstCompanyStyle.allCases
        let seeds = (0..<(Int(DecisionsProbe.environment["LEDGER_SEEDS"] ?? "") ?? 6)).map { 101 + $0 * 7 }
        let trace = DecisionsProbe.environment["LEDGER_TRACE"] != nil
        FileManager.default.createFile(atPath: out, contents: nil)
        let file = try XCTUnwrap(FileHandle(forWritingAtPath: out))
        for trade in trades {
            for style in styles {
                var runs: [FirstCompanyRun] = []
                for seed in seeds { runs.append(try FirstCompanyProbe.play(trade, seed: seed, style: style, country: DecisionsProbe.environment["LEDGER_COUNTRY"] ?? "UK")) }
                let books = Set(runs.flatMap { $0.books.keys }).sorted().map { k in "\(k)=\(Int(LeverResult.mean(runs.map { $0.books[k] ?? 0 })))" }
                var line = "FC|\(trade)|\(style.rawValue)|\(Int(LeverResult.mean(runs.map(\.profit))))|\(Int(LeverResult.mean(runs.map(\.later))))|\(runs.filter { $0.later > 0 }.count)/\(runs.count)|\(runs.filter(\.open).count)|\(books.joined(separator: " "))\n"
                if trace { line += runs[0].weeks.joined(separator: "\n") + "\n" }
                file.write(line.data(using: .utf8)!)
            }
        }
        try file.close()
    }
}
