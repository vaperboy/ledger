import XCTest
import Foundation
import GameCore
@testable import Businesses
@testable import Simulation

final class PlaySimulator: XCTestCase {
    private var env: [String: String] { ProcessInfo.processInfo.environment }

    func testPlay() throws {
        try XCTSkipUnless(env["LEDGER_PLAY"] != nil, "set LEDGER_PLAY=1 to play")
        let trade = env["LEDGER_TRADE"] ?? "bakery"
        let country = env["LEDGER_COUNTRY"] ?? "NO"
        let days = Int(env["LEDGER_DAYS"] ?? "") ?? 28
        let pick = env["LEDGER_PICK"] ?? "first"
        let (data, _, _) = try GameEngine.loadResources()
        let city = env["LEDGER_CITY"].flatMap { n in data.countries[country]?.cities.first { $0.name == n }?.id }
        var e = try GameEngine.newGame(countryCode: country, playerName: "Player", cityID: city, seed: Int(env["LEDGER_SEED"] ?? "") ?? 11, story: .fresh, tradeID: trade, companyName: "First", tutorial: true)
        var out = ""
        func say(_ s: String) { out += s + "\n" }
        func money(_ v: Double) -> String { String(Int(v.rounded())) }
        let co0 = try XCTUnwrap(e.state.companies.first)
        say("NEW GAME \(trade) \(country) cash \(money(e.state.cash)) company cash \(money(co0.cash)) loans \(money(e.state.loans.reduce(0) { $0 + $1.balance }))")
        say("tutorial: \(e.tutorialStep.map { $0.rawValue } ?? "none")")
        for item in e.salesItems(companyID: co0.id) { say("  sells \(item.name) at \(money(item.price)) (market \(money(item.marketPrice)))") }
        var weekStart = co0.cash
        for _ in 0..<days {
            e.ensureDayCard()
            if let card = e.pendingDecision {
                say("CARD [\(card.actionID)] from \(card.from): \(card.title) — \(card.body)")
                for (i, o) in card.options.enumerated() { say("   option \(i): \(o["t"].string.isEmpty ? o["label"].string : o["t"].string) \(o["d"].string) \(o["e"].string)") }
                let n = card.options.count
                let choice: Int? = n == 0 ? nil : (pick == "first" ? 0 : pick == "last" ? n - 1 : pick == "none" ? nil : Int.random(in: 0..<n))
                if let choice {
                    let a = e.answerDecision(messageID: card.id, option: choice)
                    say("   -> chose \(choice): \(a.lines.joined(separator: " | ")) cash \(money(a.cashChange))")
                }
            }
            if let offer = e.dayOffer { say("OFFER \(offer)") }
            let r = e.nextDay()
            let co = e.state.companies.first
            say("--- week \(e.state.week) day \(e.state.day): player cash \(money(e.state.cash)) company cash \(money(co?.cash ?? 0))")
            if let d = e.dayResult {
                say("   day: \(d.customers) customers, revenue \(money(d.revenue)), quality \(String(format: "%.2f", d.quality)), xp \(d.xp)")
                for x in d.effects { say("   effect: \(x.line)") }
                for x in d.drops { say("   drop: \(x)") }
            }
            if r.completedWeek, let lw = co?.value("lastW") { say("   WEEK: customers \(money(lw["D"].double)) revenue \(money(lw["rev"].double)) cost of goods \(money(lw["cogs"].double)) cash change \(money((co?.cash ?? 0) - weekStart)) staff \(co?.staff.count ?? 0)"); weekStart = co?.cash ?? 0 }
            if r.completedWeek {
                for m in e.companyMovements(weeks: (e.state.week - 1)...(e.state.week - 1)) where abs(m.amount) >= 1000 { say("   moved: \(money(m.amount)) \(m.kind.rawValue) \(m.label)") }
            }
            for m in r.newMessages { say("   inbox [\(m.kind)] \(m.from): \(m.title)") }
            e.settleTutorial()
            say("   tutorial: \(e.tutorialStep.map { $0.rawValue } ?? "none") level \(e.playerLevel.level) notices \(e.pendingNotices().map { "\($0)" }.joined(separator: ", "))")
            if r.gameOver { say("GAME OVER"); break }
        }
        let path = env["LEDGER_OUT"] ?? "/tmp/ledger-play.txt"
        try out.write(toFile: path, atomically: true, encoding: .utf8)
        print("PLAY written to \(path)")
    }
}
