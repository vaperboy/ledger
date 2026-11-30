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

    /// Adds a chain, a franchise, a joint venture, a volume contract and a car dealer to the showcase game; returns the parts that could not be made.
    @discardableResult
    mutating func addShowcaseEmpire() -> [String] {
        guard GameEngine.debugToolsEnabled else { return ["debug tools off"] }
        var missing: [String] = []
        let city = state.player.cityID
        if let cafe = state.companies.first(where: { $0.type == "cafe" })?.id {
            if startChain(companyID: cafe, name: "Alex Coffee") == nil { missing.append("chain") }
            let terms = VolumeContracts.Terms(name: "Office coffee", customer: "Northgate Offices", units: 3, discount: 0.1, weeks: 13, paymentWeeks: 4, reliability: 0.95)
            if signContract(companyID: cafe, terms: terms) == nil { missing.append("contract") }
        } else {
            missing.append("cafe")
        }
        if let gym = state.companies.first(where: { $0.type == "gym" })?.id {
            if startFranchise(companyID: gym) == nil { missing.append("franchise") }
        } else {
            missing.append("franchise")
        }
        for trade in ["cardealer", "bakery"] {
            if case .success(let id) = startCompany(tradeID: trade, cityID: city) {
                update { s, _, _ in if let i = s.companyIndex(id) { s.companies[i].status = .open } }
            } else {
                missing.append(trade)
            }
        }
        if let bakery = state.companies.first(where: { $0.type == "bakery" })?.id {
            let price = jvFairPrice(companyID: bakery, pct: 30)
            if case .sent(let inv) = jvInvite(companyID: bakery, playerID: "pl-a", name: "Ingrid Solheim", linkKey: "pl-a", pct: 30, price: price, myLinkKeys: ["me-1"]) {
                if jvRespond(companyID: bakery, inviteID: inv, accept: true) != nil { missing.append("joint venture answer") }
            } else {
                missing.append("joint venture")
            }
        }
        for _ in 0..<14 {
            nextDay()
            for m in openDecisions where m.actionID.hasPrefix("pay29") { answer(messageID: m.id, option: 0) }
        }
        return missing
    }
}
