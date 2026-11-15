import Foundation
import GameCore
import Countries
import Finance
import Businesses

public extension GameEngine {
    nonisolated(unsafe) package static var debugToolsEnabled: Bool = {
        #if DEBUG
        return true
        #else
        return ProcessInfo.processInfo.environment["LEDGER_DEBUG_TOOLS"] == "1"
        #endif
    }()

    package enum DebugError: Error, Equatable { case debugToolsOff }

    static func showcase(seed: Int = 2026, days: Int = 120, wealthy: Bool = false, board: Bool = false, extraTrades: [String] = []) throws -> GameEngine {
        guard debugToolsEnabled else { throw DebugError.debugToolsOff }
        var e = try GameEngine.newGame(countryCode: "UK", playerName: "Alex", seed: seed)
        e.update { s, _, _ in Ledger.move(&s, .me, 60_000_000, why: "Showcase funds") }
        for trade in ["cafe", "gym"] + extraTrades {
            _ = e.startCompany(tradeID: trade, cityID: e.state.player.cityID)
        }
        if wealthy { let extra = e.luxuryGateThreshold * 1.5; e.update { s, _, _ in Ledger.move(&s, .me, extra, why: "Showcase funds") } }
        e.resetHistory()
        for _ in 0..<days {
            e.nextDay()
            for m in e.openDecisions where m.actionID.hasPrefix("pay29") { e.answer(messageID: m.id, option: 0) }
            if e.state.isGameOver { break }
        }
        if board { e.addShowcaseBoard() }
        return e
    }

    /// Puts the showcase game at a player level, with the unlock notices up to it already seen, so later features can be shown.
    mutating func setShowcaseLevel(_ level: Int) {
        let target: Int = min(max(level, 1), LevelCurve.maxLevel)
        update { s, _, _ in
            var v: JSONValue = s.rest["lvl"] ?? .object([:])
            v["xp"] = .number(Double(max(LevelCurve.threshold(target), LevelCurve.xp(s))))
            s.rest["lvl"] = v
            for r in FeatureUnlocks.table where r.level <= target { UnlockNotices.markSeen(&s, id: LevelGates.noticeID(r.feature)) }
        }
    }

    mutating func addShowcaseBoard() {
        guard let id = state.companies.first(where: { $0.type == "cafe" })?.id else { return }
        update { s, _, _ in
            guard let i = s.companyIndex(id) else { return }
            s.companies[i].set("holders", .array([.object(["name": "Ann Partner", "pct": 15, "in": 0, "k27": "quiet", "sat": 60, "w0": 0])]))
            s.companies[i].ownership = 85
            // Three thin months on the scale of a small café, so the board has a loss to talk about without dwarfing the trade.
            let cash = max(1, s.companies[i].cash)
            s.companies[i].monthlyHistory = (0..<3).map { MonthRecord(monthIndex: $0, revenue: 3_400, profit: -180, cash: cash) }
        }
    }
}
