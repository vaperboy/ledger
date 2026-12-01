import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Simulation

enum ElectionPhase: Int, Equatable, Sendable {
    case none = -1, nomination = 0, voting = 1, counted = 2, decided = 3

    static func local(_ el: Election?) -> ElectionPhase {
        guard let el else { return .none }
        switch el.status {
        case .nomination: return .nomination
        case .voting: return .voting
        case .counted: return .counted
        case .closed: return el.winner == nil ? .none : .decided
        }
    }

    static func server(_ el: ServerElection.Election?) -> ElectionPhase {
        guard let el else { return .none }
        switch el.status {
        case "nomination": return .nomination
        case "voting": return .voting
        case "counted", "counting": return .counted
        case "closed": return el.winnerID == nil ? .none : .decided
        default: return .none
        }
    }

    func checked(_ step: Int) -> Bool { step < rawValue || self == .decided }
    func current(_ step: Int) -> Bool { step == rawValue }
}

struct BallotCandidate: Equatable, Sendable, Identifiable {
    var id: String
    var name: String
    var isMe: Bool
    var level: Int?
    var convictions: Int
    var manifesto: String
    var promises: [String]
    var votes: Int?
}

struct TradeOption: Equatable, Sendable, Identifiable {
    var id: String
    var name: String
}

struct ElectionSummary: ScreenSummary {
    var live: Bool
    var electionID: String?
    var phase: ElectionPhase
    var subtitle: String
    var timeLine: String
    var candidates: [BallotCandidate]
    var totalVotes: Int
    var turnout: Int?
    var isCandidate: Bool
    var canStand: Bool
    var standBlocked: String?
    var fee: Double?
    var withdrawLine: String
    var iVoted: Bool
    var canVote: Bool
    var cannotVoteLine: String
    var winnerName: String?
    var winnerIsMe: Bool
    var confirmed: Bool
    var rules: String
    var promiseKinds: [CampaignPromise.Kind]
    var maxPromises: Int
    var manifestoLimit: Int
    var transferPolicy: Double
    var gainsPolicy: Double
    var supportPolicy: Double
    var trades: [TradeOption]
    var cash: Double
    var currency: Currency
    var saveID: String

    var policy: (transfer: Double, gains: Double) { (transfer: transferPolicy, gains: gainsPolicy) }

    static func == (a: ElectionSummary, b: ElectionSummary) -> Bool {
        a.live == b.live && a.electionID == b.electionID && a.phase == b.phase && a.subtitle == b.subtitle && a.timeLine == b.timeLine
            && a.candidates == b.candidates && a.totalVotes == b.totalVotes && a.turnout == b.turnout && a.isCandidate == b.isCandidate
            && a.canStand == b.canStand && a.standBlocked == b.standBlocked && a.fee == b.fee && a.withdrawLine == b.withdrawLine
            && a.iVoted == b.iVoted && a.canVote == b.canVote && a.cannotVoteLine == b.cannotVoteLine && a.winnerName == b.winnerName
            && a.winnerIsMe == b.winnerIsMe && a.confirmed == b.confirmed && a.rules == b.rules && a.promiseKinds == b.promiseKinds
            && a.maxPromises == b.maxPromises && a.manifestoLimit == b.manifestoLimit && a.transferPolicy == b.transferPolicy
            && a.gainsPolicy == b.gainsPolicy && a.supportPolicy == b.supportPolicy && a.trades == b.trades && a.cash == b.cash
            && a.currency.country.currencySymbol == b.currency.country.currencySymbol && a.currency.rate == b.currency.rate && a.saveID == b.saveID
    }

    static func local(_ e: GameEngine, _ r: WorldRead) -> ElectionSummary {
        let citizen: GovCitizen = GovernmentBridge.citizen(e.state, r.world)
        let counts: [String: Int] = Dictionary(uniqueKeysWithValues: (r.gov.tally() ?? []).map { ($0.account, $0.votes) })
        let trades: [TradeOption] = e.supportTrades().map { TradeOption(id: $0.id, name: $0.name) }
        let tradeName: (String) -> String = { (id: String) -> String in e.data.catalog.trades[id]?.name ?? id }
        let el: Election? = r.gov.election
        let phase: ElectionPhase = ElectionPhase.local(el)
        let candidates: [BallotCandidate] = (el?.candidates ?? []).map { (c: ElectionCandidate) -> BallotCandidate in
            BallotCandidate(id: c.account, name: r.shown(c.name, account: c.account), isMe: r.isMe(c.account), level: nil, convictions: 0,
                            manifesto: c.manifesto, promises: c.promises.map { CivicWords.promise($0, trades: tradeName) }, votes: counts[c.account])
        }
        let mayStand: Bool = Politics.mayStand(citizen)
        let mayVote: Bool = Politics.mayVote(citizen)
        let voted: Bool = r.gov.hasVoted(r.account)
        let winner: ElectionCandidate? = el?.winner.flatMap { (w: String) -> ElectionCandidate? in el?.candidates.first { $0.account == w } }
        let timeLine: String
        if let el {
            switch el.status {
            case .nomination: timeLine = "Nominations close in \(CivicWords.weeks(max(0, el.nominateUntil - r.week))), then voting opens for \(CivicWords.weeks(Politics.votingWeeks))."
            case .voting: timeLine = "Voting closes in \(CivicWords.weeks(max(0, el.votingUntil - r.week))). The count is shown only after that."
            case .counted: timeLine = "The votes are counted and the winner takes office."
            case .closed: timeLine = el.winner == nil ? noElectionLocal(r) : "The result is final."
            }
        } else {
            timeLine = noElectionLocal(r)
        }
        return ElectionSummary(
            live: false,
            electionID: el.map { String($0.id) },
            phase: phase,
            subtitle: "President of the world",
            timeLine: timeLine,
            candidates: candidates,
            totalVotes: max(1, counts.values.reduce(0, +)),
            turnout: nil,
            isCandidate: candidates.contains { $0.isMe },
            canStand: mayStand,
            standBlocked: mayStand ? nil : "You cannot stand: you must live here, be at least \(Politics.candidateMinAgeWeeks) weeks into the game, and not be barred.",
            fee: GovernmentBridge.candidacyFee(e.state, context: e.context),
            withdrawLine: "Withdrawing does not return the fee.",
            iVoted: voted,
            canVote: phase == .voting && mayVote && !voted,
            cannotVoteLine: "Voters must live here, be at least \(Politics.voterMinAgeWeeks) weeks into the game, and not be barred.",
            winnerName: winner.map { $0.name },
            winnerIsMe: winner.map { r.isMe($0.account) } ?? false,
            confirmed: el?.confirmed ?? false,
            rules: "Nominations run \(CivicWords.weeks(Politics.nominationWeeks)), voting \(CivicWords.weeks(Politics.votingWeeks)), and a term is \(CivicWords.weeks(Government.termWeeks)). A candidate may make up to \(Politics.maxPromises) promises, each checked against what the office can really do when it is made. The result takes effect as soon as the votes are counted.",
            promiseKinds: [.transferTax, .gainsTax, .priceSupport],
            maxPromises: min(Politics.maxPromises, 3),
            manifestoLimit: Politics.manifestoLimit,
            transferPolicy: r.gov.policy.transferTax,
            gainsPolicy: r.gov.policy.gainsTax,
            supportPolicy: 0.05,
            trades: trades,
            cash: e.state.cash,
            currency: r.cur,
            saveID: GameStore.saveID(e.state))
    }

    static func server(_ s: ServerElection, country: ServerCountry?, isMe: (String) -> Bool, cash: Double, currency: Currency, saveID: String) -> ElectionSummary {
        let el: ServerElection.Election? = s.election
        let phase: ElectionPhase = ElectionPhase.server(el)
        let candidates: [BallotCandidate] = (el?.candidates ?? []).map { (c: ServerElection.Candidate) -> BallotCandidate in
            BallotCandidate(id: c.id, name: isMe(c.id) ? "You" : c.name, isMe: isMe(c.id), level: c.level, convictions: c.convictions,
                            manifesto: c.manifesto, promises: c.promises.map { ServerWorldWords.promise($0) }, votes: c.votes)
        }
        let timeLine: String
        if let el {
            switch el.status {
            case "nomination": timeLine = "Nominations close in \(ServerWorldWords.left(el.nominateUntil)), then voting runs until \(ServerWorldWords.when(el.votingUntil))."
            case "voting": timeLine = "Voting closes in \(ServerWorldWords.left(el.votingUntil)). The count is shown only after that."
            default: timeLine = el.winnerID == nil ? noElectionServer(s, isMe: isMe) : "The result is final. The winner took office when the vote closed."
            }
        } else {
            timeLine = noElectionServer(s, isMe: isMe)
        }
        let kinds: [CampaignPromise.Kind] = [.transferTax, .gainsTax]
        let canStand: Bool = el?.canStand ?? false
        return ElectionSummary(
            live: true,
            electionID: el?.id,
            phase: phase,
            subtitle: "President of your country",
            timeLine: timeLine,
            candidates: candidates,
            totalVotes: max(1, candidates.reduce(0) { $0 + ($1.votes ?? 0) }),
            turnout: el?.turnout,
            isCandidate: candidates.contains { $0.isMe },
            canStand: canStand,
            standBlocked: canStand ? nil : "You cannot stand: you must live here, be far enough into the game, and not be barred.",
            fee: nil,
            withdrawLine: "Withdraw any time before nominations close.",
            iVoted: el?.iVoted ?? false,
            canVote: phase == .voting && (el?.canVote ?? false) && !(el?.iVoted ?? false),
            cannotVoteLine: "Voters must live here, be far enough into the game, and not be barred.",
            winnerName: el?.winnerName,
            winnerIsMe: el?.winnerID.map { isMe($0) } ?? false,
            confirmed: phase == .decided,
            rules: "Every player in your country shares one election. A candidate may make up to \(min(Politics.maxPromises, kinds.count)) promises about the tax rates, each checked against what the office can really do. The server counts the vote at its deadline and the winner takes office at once.",
            promiseKinds: kinds,
            maxPromises: min(Politics.maxPromises, kinds.count),
            manifestoLimit: Politics.manifestoLimit,
            transferPolicy: country?.transferTax ?? 0,
            gainsPolicy: country?.gainsTax ?? 0,
            supportPolicy: 0.05,
            trades: [],
            cash: cash,
            currency: currency,
            saveID: saveID)
    }

    private static func noElectionLocal(_ r: WorldRead) -> String {
        if let o = r.gov.office { return "\(o.name) holds the office until \(CivicWords.date(o.termEnd)). A new cycle opens when the term ends." }
        return "No vote is under way. A new cycle opens soon after the last one ends."
    }

    private static func noElectionServer(_ s: ServerElection, isMe: (String) -> Bool) -> String {
        if let p = s.president { return "\(isMe(p.id) ? "You hold" : p.name + " holds") the office until \(ServerWorldWords.when(p.termEnd)). A new vote opens when the term ends." }
        return "No vote is under way. The server opens a new one soon."
    }
}

struct SeatPromise: Equatable, Sendable {
    var text: String
    var kept: Bool
}

struct PresidentSeat: Equatable, Sendable {
    var name: String
    var isMe: Bool
    var termLine: String
    var promises: [SeatPromise]
    var vacantLine: String?

    static func local(_ r: WorldRead, trades: (String) -> String) -> PresidentSeat {
        guard let o = r.gov.office else {
            return PresidentSeat(name: "The office is vacant", isMe: false, termLine: "", promises: [],
                                 vacantLine: "When a president is in office, only they can propose rates and price support. See Election for the vote.")
        }
        return PresidentSeat(
            name: r.shown(o.name, account: o.holder),
            isMe: r.isMe(o.holder),
            termLine: "Term ends \(CivicWords.date(o.termEnd)), in \(CivicWords.weeks(max(0, o.termEnd - r.week)))",
            promises: o.promises.map { SeatPromise(text: CivicWords.promise($0, trades: trades), kept: $0.kept) },
            vacantLine: nil)
    }

    static func server(_ s: ServerElection, isMe: (String) -> Bool) -> PresidentSeat {
        guard let p = s.president else {
            return PresidentSeat(name: "The office is vacant", isMe: false, termLine: "", promises: [],
                                 vacantLine: "When a president is in office, only they can change the rates. See Election for the vote.")
        }
        let me: Bool = isMe(p.id)
        return PresidentSeat(
            name: me ? "You" : p.name,
            isMe: me,
            termLine: "Term ends \(ServerWorldWords.when(p.termEnd)), in \(ServerWorldWords.left(p.termEnd))",
            promises: p.promises.map { SeatPromise(text: ServerWorldWords.promise($0), kept: $0.kept) },
            vacantLine: nil)
    }
}

struct SupportLine: Equatable, Sendable, Identifiable {
    var id: Int
    var trade: String
    var terms: String
    var paid: String?
    var word: String
    var state: MBStatusPill.State
}

struct DecisionLine: Equatable, Sendable, Identifiable {
    var id: Int
    var summary: String
    var date: String
    var word: String
    var state: MBStatusPill.State
}

struct PresidentSummary: ScreenSummary {
    static func == (a: PresidentSummary, b: PresidentSummary) -> Bool {
        a.live == b.live && a.seat == b.seat && a.isPresident == b.isPresident && a.transfer == b.transfer && a.gains == b.gains
            && a.transferRange == b.transferRange && a.gainsRange == b.gainsRange && a.cooldownWeeks == b.cooldownWeeks && a.ruleLine == b.ruleLine
            && a.supports == b.supports && a.decisions == b.decisions && a.trades == b.trades && a.maxBudget == b.maxBudget
            && a.openSupports == b.openSupports && a.country == b.country && a.currency.rate == b.currency.rate && a.saveID == b.saveID
    }


    var live: Bool
    var seat: PresidentSeat
    var isPresident: Bool
    var transfer: Double
    var gains: Double
    var transferRange: ClosedRange<Double>
    var gainsRange: ClosedRange<Double>
    var cooldownWeeks: Int?
    var ruleLine: String
    var supports: [SupportLine]
    var decisions: [DecisionLine]
    var trades: [TradeOption]
    var maxBudget: Double
    var openSupports: Int
    var country: String
    var currency: Currency
    var saveID: String

    static func local(_ e: GameEngine, _ r: WorldRead) -> PresidentSummary {
        let pol: GovPolicy = r.gov.policy
        let cooldown: Int = pol.lastChangeWeek.map { max(0, GovPolicy.changeGapWeeks - (r.week - $0)) } ?? 0
        let tradeName: (String) -> String = { (id: String) -> String in e.data.catalog.trades[id]?.name ?? id }
        let supports: [SupportLine] = r.gov.supports.reversed().filter { $0.status != .rejected }.map { (s: GovPriceSupport) -> SupportLine in
            let word: String
            let state: MBStatusPill.State
            switch s.status {
            case .proposed: word = "Waiting"; state = .tight
            case .active: word = "Running"; state = .ok
            case .ended: word = "Ended"; state = .closed
            case .rejected: word = "Refused"; state = .bad
            }
            return SupportLine(id: s.id, trade: tradeName(s.tradeID),
                               terms: "\(CivicWords.pct(s.percent)) of sales, up to \(r.cur.tidyShort(s.weeklyBudget)) a week, \(CivicWords.weeks(s.weeks))",
                               paid: s.status == .active || s.status == .ended ? "Paid out so far: \(r.cur.tidyShort(s.spentTotal))" : nil,
                               word: word, state: state)
        }
        let decisions: [DecisionLine] = Array(r.gov.pending.filter { $0.kind == .policy || $0.kind == .priceSupport }.prefix(6)).map { (p: GovPending) -> DecisionLine in
            DecisionLine(id: p.id, summary: p.summary, date: CivicWords.date(p.week),
                         word: p.status == .open ? "Waiting" : p.status == .confirmed ? "In force" : "Refused",
                         state: p.status == .open ? .tight : p.status == .confirmed ? .ok : .bad)
        }
        return PresidentSummary(
            live: false,
            seat: PresidentSeat.local(r, trades: tradeName),
            isPresident: r.isPresident,
            transfer: pol.transferTax,
            gains: pol.gainsTax,
            transferRange: stepRange(pol.transferTax, GovPolicy.transferRange),
            gainsRange: stepRange(pol.gainsTax, GovPolicy.gainsRange),
            cooldownWeeks: cooldown,
            ruleLine: "One point at a time, at most every \(GovPolicy.changeGapWeeks) weeks. The new rates start at once.",
            supports: supports,
            decisions: decisions,
            trades: e.supportTrades().map { TradeOption(id: $0.id, name: $0.name) },
            maxBudget: (r.gov.treasury.balance * GovPriceSupport.budgetShareOfTreasury).rounded(.down),
            openSupports: r.gov.supports.filter { $0.status == .proposed || $0.status == .active }.count,
            country: "",
            currency: r.cur,
            saveID: GameStore.saveID(e.state))
    }

    static func server(_ s: ServerElection, country: ServerCountry?, isMe: (String) -> Bool, currency: Currency, saveID: String) -> PresidentSummary {
        let t: Double = country?.transferTax ?? 0
        let g: Double = country?.gainsTax ?? 0
        return PresidentSummary(
            live: true,
            seat: PresidentSeat.server(s, isMe: isMe),
            isPresident: country?.isPresident ?? (s.president.map { isMe($0.id) } ?? false),
            transfer: t,
            gains: g,
            transferRange: stepRange(t, GovPolicy.transferRange),
            gainsRange: stepRange(g, GovPolicy.gainsRange),
            cooldownWeeks: nil,
            ruleLine: "One point at a time. The server refuses a change that comes too soon.",
            supports: [],
            decisions: [],
            trades: [],
            maxBudget: 0,
            openSupports: 0,
            country: country?.country ?? s.country,
            currency: currency,
            saveID: saveID)
    }

    private static func stepRange(_ v: Double, _ range: ClosedRange<Double>) -> ClosedRange<Double> {
        max(range.lowerBound, v - GovPolicy.step)...min(range.upperBound, v + GovPolicy.step)
    }
}

@MainActor
enum CivicActions {
    static func cast(_ id: String, live: Bool, electionID: String?, store: GameStore) async -> Bool {
        if !live {
            return store.govRun { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in
                try GovernmentBridge.vote(&s, for: id)
            }
        }
        guard let electionID else { return false }
        return await server(store) { (server: SupabaseOnlineService) -> Void in
            try await server.castBallot(electionID: electionID, candidateID: id)
        }
    }

    static func withdraw(live: Bool, electionID: String?, store: GameStore) async -> Bool {
        if !live {
            return store.govRun { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in
                try GovernmentBridge.act(&s) { (g: inout Government, acct: String, wk: Int) -> Void in
                    try g.withdraw(account: acct, week: wk)
                }
            }
        }
        guard let electionID else { return false }
        return await server(store) { (server: SupabaseOnlineService) -> Void in
            try await server.withdrawCandidacy(electionID)
        }
    }

    static func stand(live: Bool, electionID: String?, manifesto: String, promises: [PromiseDraft], store: GameStore) async -> Bool {
        let words: String = manifesto.trimmingCharacters(in: .whitespacesAndNewlines)
        if !live {
            let list: [CampaignPromise] = promises.map { $0.promise }
            return store.govRun { (s: inout GameState, _: GameData, c: FinanceContext) -> Void in
                try GovernmentBridge.stand(&s, manifesto: words, promises: list, context: c)
            }
        }
        guard let electionID else { return false }
        let list: [(kind: String, value: Double)] = promises.map { (d: PromiseDraft) -> (kind: String, value: Double) in (kind: d.kind.rawValue, value: d.value) }
        return await server(store) { (server: SupabaseOnlineService) -> Void in
            try await server.standForElection(electionID, manifesto: words, promises: list)
        }
    }

    static func setRates(live: Bool, country: String, transfer: Double, gains: Double, store: GameStore) async -> Bool {
        if !live {
            return store.govRun { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in
                try GovernmentBridge.act(&s) { (gov: inout Government, acct: String, wk: Int) -> Void in
                    _ = try gov.proposePolicy(by: acct, transferTax: transfer, gainsTax: gains, week: wk)
                }
            }
        }
        return await server(store) { (server: SupabaseOnlineService) -> Void in
            try await server.setCountryPolicy(country: country, transferTax: transfer, gainsTax: gains)
        }
    }

    static func startSupport(trade: String, pct: Double, weeks: Int, budget: Double, store: GameStore) -> Bool {
        store.govRun { (s: inout GameState, _: GameData, _: FinanceContext) -> Void in
            try GovernmentBridge.act(&s) { (gov: inout Government, acct: String, wk: Int) -> Void in
                _ = try gov.proposePriceSupport(by: acct, tradeID: trade, percent: pct, weeklyBudget: budget, weeks: weeks, week: wk)
            }
        }
    }

    private static func server(_ store: GameStore, _ work: (SupabaseOnlineService) async throws -> Void) async -> Bool {
        let why: String? = await ServerWorldStore.shared.run(store: store, work)
        if let why {
            MBHaptics.play(.refuse)
            store.tell("", why, tone: "warn")
            return false
        }
        return true
    }
}
