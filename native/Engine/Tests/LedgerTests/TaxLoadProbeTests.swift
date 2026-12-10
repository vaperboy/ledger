import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class TaxLoadProbeTests: XCTestCase {
    static let totalBeforeOneIncomeTax = 39_374_982.0

    struct Run { var tax: Double; var profit: Double }

    static func play(trades: [String], country: String, seed: Int) throws -> Run {
        var e = try GameEngine.newTestGame(countryCode: country, playerName: "T", seed: seed)
        var ids: [Int] = []
        e.update { s, data, ctx in
            Ledger.move(&s, 200_000_000, why: "Test funds")
            for trade in trades {
                guard case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) else { continue }
                ids.append(i)
                let est = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
                Payments.injectCash(&s, companyID: i, amount: (est?.total ?? 1_000_000) * 1.3)
                _ = CompanySetup.quickSetup(&s, companyID: i, data: data)
                if let k = s.companyIndex(i) { s.companies[k].set("chose", 1) }
                if let co = s.company(i), let bd = data.catalog[co.type], (bd.ownerFTE == 0 || bd.standardStaff.reduce(0, { $0 + $1.count }) >= 4), !bd.hasTrait("noStaff"), co.managerID == nil {
                    for _ in 0..<6 {
                        let c = ManagerModel.generateCandidate(company: s.company(i), type: bd.managerType, state: &s, data: data)
                        if ManagerModel.hire(&s, personID: c.id, companyID: i, monthlyWage: c.askingMonthlyWage * 1.2, data: data) == .ok { break }
                    }
                }
            }
        }
        for day in 0..<(2 * 52 * 7 + 21) {
            BalanceProbeTests.drained {
                e.nextDay()
                for m in e.openDecisions where m.actionID.hasPrefix("pay29") || m.actionID == PersonalFinance.dueAction { e.answer(messageID: m.id, option: m.actionID == PersonalFinance.dueAction ? 3 : 0) }
                if e.state.cash < -50_000 {
                    let top = -e.state.cash + 100_000
                    e.update { s, _, _ in Payments.injectCash(&s, companyID: ids[0], amount: top) }
                }
            }
            _ = day
        }
        return Run(tax: e.state.stats.taxPaid + e.state.tax.pending, profit: e.state.books.profit(.allTime))
    }

    func testPrintTwoYearTaxOfTypicalPlayers() throws {
        guard ProcessInfo.processInfo.environment["LEDGER_TAXLOAD"] != nil else { return }
        let scenarios: [(String, [String])] = [("restaurant", ["restaurant"]), ("gym", ["gym"]), ("webdev", ["webdev"]), ("grocery", ["grocery"]), ("gym+restaurant", ["gym", "restaurant"]), ("cafe+bakery", ["cafe", "bakery"])]
        var total = 0.0
        for country in ["UK", "DE", "US"] {
            for (name, trades) in scenarios {
                for seed in [11, 12] {
                    let r = try Self.play(trades: trades, country: country, seed: seed)
                    total += r.tax
                    print("TAXLOAD \(country) \(name) seed \(seed) tax \(Int(r.tax)) profit \(Int(r.profit))")
                }
            }
        }
        print("TAXLOAD TOTAL \(Int(total)) before \(Int(Self.totalBeforeOneIncomeTax))")
        XCTAssertEqual(total, Self.totalBeforeOneIncomeTax, accuracy: Self.totalBeforeOneIncomeTax * 0.15)
    }
}
