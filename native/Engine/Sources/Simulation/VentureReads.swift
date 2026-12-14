import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Ventures

public struct VentureRow: Identifiable, Equatable, Sendable {
    public var id: Int
    public var name: String
    public var pricePerShare: Double
    public var ownerCount: Int
    public var mineShares: Int
    public var minePercent: Double
    public var mineValue: Double
    public var closing: Bool
}

public struct VentureOwnerLine: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var shares: Int
    public var percent: Double
    public var isYou: Bool
    public var isBoard: Bool
}

public struct VentureVoteLine: Identifiable, Equatable, Sendable {
    public enum Phase: String, Sendable { case open, passed, turnedDown }

    public var id: Int
    public var words: String
    public var proposedBy: String
    public var yesPercent: Double
    public var noPercent: Double
    public var phase: Phase
    public var youCanVote: Bool
}

public struct VenturePage: Equatable, Sendable {
    public var id: Int
    public var name: String
    public var closing: Bool
    public var cash: Double
    public var debts: Double
    public var worth: Double
    public var pricePerShare: Double
    public var lowestPrice: Double?
    public var highestPrice: Double?
    public var totalShares: Int
    public var mineShares: Int
    public var minePercent: Double
    public var mineValue: Double
    public var onOfferShares: Int
    public var youAreBoard: Bool
    public var owners: [VentureOwnerLine]
    public var votes: [VentureVoteLine]
    public var votesNeededPercent: Double
    public var payoutWords: String?
}

public extension GameEngine {
    static let ventureVotePercent = 50.0

    var ventureRows: [VentureRow] {
        let me = state.playerOwner
        return state.ventureWorld.ventures.filter { $0.status != .closed }.map { venture in
            VentureRow(id: venture.id.rawValue, name: venture.name, pricePerShare: venture.priceAnchor, ownerCount: venture.capTable.holdings.count,
                       mineShares: venture.capTable.shares(of: me), minePercent: venture.capTable.fraction(of: me) * 100,
                       mineValue: VentureValuation.stakeValue(venture: venture, owner: me, marketValues: [:]), closing: venture.status != .active)
        }
        .sorted { $0.mineShares != $1.mineShares ? $0.mineShares > $1.mineShares : $0.name < $1.name }
    }

    func venturePage(_ id: Int) -> VenturePage? {
        guard let venture = state.ventureWorld.venture(VentureID(rawValue: id)), venture.status != .closed else { return nil }
        let me = state.playerOwner
        let table = venture.capTable
        let lowest = state.ventureLowestPrice(venture)
        let highest = state.ventureHighestPrice(venture, market: state.marketWorld)
        let owners = table.holdings.sorted { $0.shares != $1.shares ? $0.shares > $1.shares : ventureOwnerName($0.owner) < ventureOwnerName($1.owner) }.map { holding in
            VentureOwnerLine(id: "\(holding.owner)", name: ventureOwnerName(holding.owner), shares: holding.shares, percent: table.fraction(of: holding.owner) * 100,
                             isYou: holding.owner == me, isBoard: holding.owner == venture.board)
        }
        let votes = venture.proposals.sorted { $0.id > $1.id }.map { proposal -> VentureVoteLine in
            let tally = proposal.tally(in: table)
            let total = Double(max(1, tally.totalShares))
            let phase: VentureVoteLine.Phase = proposal.executed || tally.isApproved ? .passed : tally.isRejected ? .turnedDown : .open
            return VentureVoteLine(id: proposal.id, words: ventureDecisionWords(proposal.decision), proposedBy: ventureOwnerName(proposal.proposer),
                                   yesPercent: Double(tally.yesShares) / total * 100, noPercent: Double(tally.noShares) / total * 100, phase: phase,
                                   youCanVote: phase == .open && table.shares(of: me) > 0 && !proposal.yes.contains(me) && !proposal.no.contains(me))
        }
        return VenturePage(id: id, name: venture.name, closing: venture.status != .active, cash: venture.cash, debts: venture.debts, worth: venture.bookValue,
                           pricePerShare: venture.priceAnchor, lowestPrice: lowest, highestPrice: highest, totalShares: table.totalShares,
                           mineShares: table.shares(of: me), minePercent: table.fraction(of: me) * 100,
                           mineValue: VentureValuation.stakeValue(venture: venture, owner: me, marketValues: [:]),
                           onOfferShares: table.holdings.filter { $0.owner != me }.reduce(0) { $0 + $1.shares }, youAreBoard: venture.board == me,
                           owners: owners, votes: votes, votesNeededPercent: Self.ventureVotePercent, payoutWords: venturePayoutWords(venture))
    }

    func venturePayoutWords(_ venture: Venture) -> String? {
        guard let stake = venture.company else { return nil }
        let currency = homeCurrency
        let me = state.playerOwner
        guard let last = venture.backerPayout else { return "Backers get their share of the profit every week the company makes one." }
        let yours = last.received(by: me)
        if stake.runner != me {
            return yours > 0 ? "Last week you got \(currency.display(yours)) as your share of the profit." : "Last week brought you no profit share."
        }
        if last.profit <= 0 { return "Last week made no profit, so nothing went to backers." }
        if last.paid <= 0 { return "Last week made a profit, but the backers' share is paid only when your account has the money." }
        return "Last week made \(currency.display(last.profit)) profit. Backers got \(currency.display(last.paid)) of it. Paid to backers so far: \(currency.display(last.paidToDate))."
    }

    func ventureOwnerName(_ owner: OwnerRef) -> String {
        if owner == state.playerOwner { return "You" }
        return ComputerLandlords.isComputerPlayer(owner) ? ComputerLandlords.stateFundName : ComputerLandlords.displayName(owner, countries: data.countries)
    }

    func ventureDecisionWords(_ decision: VentureDecision) -> String {
        let currency = homeCurrency
        switch decision {
        case .dividend(let amount): return "Pay out \(currency.display(amount)) to the owners"
        case .sellAsset(_, let buyer, let price): return "Sell an asset to \(ventureOwnerName(buyer)) for \(currency.display(price))"
        case .takeLoan(let amount): return "Borrow \(currency.display(amount))"
        case .moveBusinessIn(_, let owner): return "Take in a business from \(ventureOwnerName(owner))"
        case .moveBusinessOut(_, let owner, let price): return "Hand a business to \(ventureOwnerName(owner)) for \(currency.display(price))"
        case .chooseDirector(let candidate): return "Make \(ventureOwnerName(candidate)) the director"
        case .windUp: return "Close the venture"
        }
    }

    @discardableResult
    mutating func buyVentureShares(ventureID: Int, shares: Int, pricePerShare: Double) -> VentureActionResult {
        ventureAction { s, currency, world, market in s.buyVentureShares(VentureID(rawValue: ventureID), shares: shares, price: pricePerShare, currency: currency, world: &world, market: &market) }
    }

    @discardableResult
    mutating func sellVentureShares(ventureID: Int, shares: Int, pricePerShare: Double) -> VentureActionResult {
        ventureAction { s, currency, world, market in s.sellVentureShares(VentureID(rawValue: ventureID), shares: shares, price: pricePerShare, currency: currency, world: &world, market: &market) }
    }

    @discardableResult
    mutating func proposeVentureDividend(ventureID: Int, amount: Double) -> VentureActionResult {
        ventureAction { s, currency, world, market in s.proposeVentureDividend(VentureID(rawValue: ventureID), amount: amount, currency: currency, world: &world, market: &market) }
    }

    @discardableResult
    mutating func voteOnVenture(ventureID: Int, voteID: Int, approve: Bool) -> VentureActionResult {
        ventureAction { s, currency, world, market in s.voteOnVenture(VentureID(rawValue: ventureID), proposalID: voteID, approve: approve, currency: currency, world: &world, market: &market) }
    }

    private mutating func ventureAction(_ body: (inout GameState, Currency, inout VentureWorld, inout MarketWorld) -> VentureActionResult) -> VentureActionResult {
        var result = VentureActionResult.refused("")
        update { s, _, c in
            var world = s.ventureWorld
            var market = s.marketWorld
            result = body(&s, c.homeCurrency(s), &world, &market)
            guard result.isDone else { return }
            s.ventureWorld = world
            s.marketWorld = market
        }
        return result
    }
}
