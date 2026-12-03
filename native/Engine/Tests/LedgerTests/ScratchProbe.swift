import XCTest
import GameCore
import Countries
import Finance
import Businesses
import Simulation

final class ScratchProbe: XCTestCase {
    func testProbeLines() throws {
        var e = try ChainsTests.engine("NO", seed: 11)
        let id = ChainsTests.start(&e, "cafe")
        let base = try XCTUnwrap(e.state.company(id))
        for bd in e.data.catalog.all {
            var co = base
            co.type = bd.id
            let lines = SupplyCatalogue.lines(co, bd).filter { !$0.automatic }
            let kinds = IntercompanySupply.kindsFor(co).map { $0.id }
            let supplied = lines.filter { l in !SupplyMap.suppliers(line: l.id, buyer: bd.id).isEmpty }.map { $0.id }
            print("PROBE \(bd.id) fam=\(bd.family) cogs=\(bd.costOfSales) b2b=\(bd.businessShare) lines=\(lines.map { $0.id + ($0.isCogs ? "*" : "") }) kinds=\(kinds) supplied=\(supplied)")
        }
    }

    func testProbeRoi() throws {
        let trades = (ProcessInfo.processInfo.environment["PROBE_TRADES"] ?? "vineyard").split(separator: ",").map(String.init)
        for t in trades {
            var roi = 0.0
            let seeds = [11, 12, 13, 14, 15, 16]
            for seed in seeds {
                guard let o = try BalanceProbeTests.play(trade: t, seed: seed, years: 3) else { return XCTFail("\(t) did not start") }
                print("ROI \(t) seed \(seed): \(o.profitY3 / o.invested) value \(o.value / o.invested)")
                roi += o.profitY3 / o.invested / Double(seeds.count)
            }
            print("ROI \(t) mean \(roi)")
        }
    }

    func testLoss() throws {
        let trade = ProcessInfo.processInfo.environment["PROBE_TRADES"] ?? "vineyard"
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "T", seed: 11)
        var id = 0
        e.update { s, data, ctx in
            Ledger.move(&s, .me, 20_000_000_000, why: "Test funds")
            guard case .success(let i) = CompanySetup.create(&s, tradeID: trade, cityID: s.player.cityID, data: data, context: ctx) else { return }
            id = i
            let est = CompanySetup.estimate(tradeID: trade, cityID: s.player.cityID, size: 1, state: s, data: data)
            Payments.injectCash(&s, companyID: id, amount: (est?.total ?? 1_000_000) * 1.3)
            _ = CompanySetup.quickSetup(&s, companyID: id, data: data)
            if let i = s.companyIndex(id) { s.companies[i].set("chose", 1) }
        }
        var lastLoss = 0.0
        for w in 0..<156 {
            for _ in 0..<7 { e.nextDay(); for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) } }
            guard let co = e.state.company(id) else { break }
            let loss = (co.books.year["loss"] ?? 0)
            let d = loss - lastLoss
            if d > 20000 || d < -1 { print("LOSSW w\(w) +\(Int(d)) inv=\(Int(co.inventory)) rev=\(Int(co.lastWeekRevenue)) cogs=\(Int(co.value("lastW")["cogs"].double)) rec=\(co.receivables.count) recAmt=\(Int(co.receivables.reduce(0) { $0 + $1.amount }))") }
            lastLoss = loss
            if w % 13 == 12 { print("LOSSQ w\(w) inv=\(Int(co.inventory)) cash=\(Int(co.cash))") }
        }
        let co = try XCTUnwrap(e.state.company(id))
        print("LOSS notes", e.state.inbox.filter { $0.companyID == id }.reversed().prefix(80).map { "w\($0.week) \($0.title)" })
        print("LOSS books", co.books.lastYear)
    }
}
