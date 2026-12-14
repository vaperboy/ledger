import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Ventures

public enum VentureActionResult: Equatable, Sendable {
    case done(String)
    case refused(String)

    public var isDone: Bool { if case .done = self { return true }; return false }
    public var words: String {
        switch self {
        case .done(let text), .refused(let text): return text
        }
    }
}

extension VentureError {
    func words(band: ClosedRange<Double>?, currency: Currency) -> String {
        switch self {
        case .notActive, .notWindingUp: return "This venture is closing and cannot do that."
        case .emptyName: return "Give the venture a name."
        case .noContributions, .invalidAmount, .contributionTooSmall: return "That amount is too small."
        case .invalidShares: return "Pick a number of shares."
        case .duplicateOwner, .duplicateAsset, .duplicateSettlementAsset, .businessExists: return "That is already part of the venture."
        case .notAHolder: return "Only an owner can do that."
        case .notEnoughShares: return "The seller does not hold that many shares."
        case .selfDealing: return "A venture cannot trade with itself."
        case .priceOutsideBand:
            guard let band else { return "That price is not allowed." }
            return "The price must stay between \(currency.display(band.lowerBound)) and \(currency.display(band.upperBound)) a share."
        case .unknownProposal, .proposalNotApproved: return "That vote is no longer open."
        case .proposalAlreadyExecuted: return "That vote is already done."
        case .alreadyVoted: return "You have already voted."
        case .notTheBoard: return "Only the board proposes a dividend."
        case .insufficientCash: return "The venture does not have that much money."
        case .unknownAsset, .unknownBusiness, .assetsNotAccountedFor: return "That is not part of the venture."
        case .companyStillRun: return "Sell the company first."
        case .noCompany: return "This venture runs no company."
        case .belowBookValue: return "That is below what the venture has it on the books for."
        case .issueTooLarge: return "That would give out more than a fifth of the venture in one go."
        }
    }
}

enum VentureComputerVotes {
    static func approves(_ decision: VentureDecision) -> Bool {
        switch decision {
        case .dividend, .takeLoan, .chooseDirector: return true
        case .sellAsset, .moveBusinessIn, .moveBusinessOut, .windUp: return false
        }
    }

    static func isComputer(_ owner: OwnerRef) -> Bool { ComputerLandlords.isComputerPlayer(owner) }

    static func nextVote(in venture: Venture) -> (proposal: Int, voter: OwnerRef, approve: Bool)? {
        for proposal in venture.proposals where !proposal.executed && proposal.state(in: venture.capTable) == .open {
            for holding in venture.capTable.holdings where isComputer(holding.owner) && !proposal.yes.contains(holding.owner) && !proposal.no.contains(holding.owner) {
                return (proposal.id, holding.owner, approves(proposal.decision))
            }
        }
        return nil
    }
}

extension GameState {
    static let ventureProposalsKept = 6

    mutating func settleVenture(_ id: VentureID, world: inout VentureWorld, market: inout MarketWorld) {
        for _ in 0..<40 {
            guard let venture = world.venture(id) else { return }
            if let vote = VentureComputerVotes.nextVote(in: venture) {
                guard case .success(let outcome) = VentureVoting.vote(venture: venture, proposalID: vote.proposal, voter: vote.voter, approve: vote.approve) else { return }
                applyVentureOutcome(outcome, world: &world, market: &market)
            } else if let approved = venture.proposals.first(where: { !$0.executed && $0.state(in: venture.capTable) == .approved }) {
                guard case .success(let outcome) = VentureDecisions.execute(venture: venture, proposalID: approved.id) else { return }
                applyVentureOutcome(outcome, world: &world, market: &market)
            } else {
                break
            }
        }
        guard var venture = world.venture(id) else { return }
        let settled = venture.proposals.filter { $0.executed || $0.state(in: venture.capTable) == .rejected }.map(\.id).sorted()
        let drop = Set(settled.dropLast(Self.ventureProposalsKept))
        if !drop.isEmpty {
            venture.proposals.removeAll { drop.contains($0.id) }
            world.replace(venture)
        }
    }

    static let ventureLeastCash = 1_000.0

    func ventureInvestors(market: MarketWorld) -> [(key: String, cash: Double)] {
        market.computerCash
            .filter { $0.key.hasPrefix("cp-") && $0.key != MarketFiller.owner.computerID && $0.value > 0 }
            .map { (key: $0.key, cash: $0.value) }
            .sorted { $0.cash != $1.cash ? $0.cash > $1.cash : $0.key < $1.key }
    }

    func ventureSellerPrice(_ venture: Venture, holder: OwnerRef) -> Double {
        VentureShareRules.sellerPrice(for: venture, holder: holder, seed: seed, week: week)
    }

    func ventureLowestPrice(_ venture: Venture) -> Double? {
        let me = playerOwner
        return venture.capTable.holdings.filter { $0.owner != me }.map { ventureSellerPrice(venture, holder: $0.owner) }.min()
    }

    func ventureHighestPrice(_ venture: Venture, market: MarketWorld) -> Double? {
        ventureInvestors(market: market).compactMap { VentureShareRules.investorLimit(for: venture, investor: $0.key, seed: seed, week: week) }.max()
    }

    mutating func buyVentureShares(_ id: VentureID, shares: Int, price: Double, currency: Currency, world: inout VentureWorld, market: inout MarketWorld) -> VentureActionResult {
        guard let venture = world.venture(id) else { return .refused("That venture is gone.") }
        guard shares > 0 else { return .refused("Pick a number of shares.") }
        let me = playerOwner
        let sellers = venture.capTable.holdings.filter { $0.owner != me }.sorted { $0.shares != $1.shares ? $0.shares > $1.shares : "\($0.owner)" < "\($1.owner)" }
        let onOffer = sellers.reduce(0) { $0 + $1.shares }
        guard onOffer >= shares else { return .refused(onOffer > 0 ? "Only \(onOffer.formatted()) shares are on offer." : "Nobody offers shares in this venture.") }
        guard VentureShareRules.isBuyPriceAllowed(price, for: venture) else { return .refused(VentureError.priceOutsideBand.words(band: VentureShareRules.buyBand(for: venture), currency: currency)) }
        let total = VentureCents.rounded(Double(shares) * price)
        guard Payments.liquid(self) >= total else { return .refused("You do not have \(currency.display(total)) in your account.") }
        let willing = sellers.filter { price >= ventureSellerPrice(venture, holder: $0.owner) - VentureShareRules.priceTolerance }
        guard willing.reduce(0, { $0 + $1.shares }) >= shares else {
            let lowest = ventureLowestPrice(venture) ?? price
            return .refused("The owners will not sell that many shares at \(currency.display(price)) a share. The lowest price any of them accepts is \(currency.display(lowest)).")
        }
        var left = shares
        for seller in willing where left > 0 {
            let part = min(left, seller.shares)
            guard let current = world.venture(id) else { break }
            switch VentureShares.transfer(venture: current, seller: seller.owner, buyer: me, shares: part, pricePerShare: price) {
            case .failure(let error):
                return .refused(error.words(band: VentureShareRules.allowedPrices(for: current), currency: currency))
            case .success(let outcome):
                applyVentureOutcome(outcome, world: &world, market: &market)
                left -= part
            }
        }
        return .done("Bought \(shares.formatted()) shares of \(venture.name) for \(currency.display(total)).")
    }

    mutating func sellVentureShares(_ id: VentureID, shares: Int, price: Double, currency: Currency, world: inout VentureWorld, market: inout MarketWorld) -> VentureActionResult {
        guard let venture = world.venture(id) else { return .refused("That venture is gone.") }
        guard shares > 0 else { return .refused("Pick a number of shares.") }
        let me = playerOwner
        guard venture.capTable.shares(of: me) >= shares else { return .refused("You hold \(venture.capTable.shares(of: me).formatted()) shares.") }
        guard VentureShareRules.isSellPriceAllowed(price, for: venture) else { return .refused(VentureError.priceOutsideBand.words(band: VentureShareRules.sellBand(for: venture), currency: currency)) }
        let total = VentureCents.rounded(Double(shares) * price)
        guard VentureShareRules.fairValue(for: venture) > 0 else { return .refused("This venture is worth nothing, so no investor wants its shares.") }
        let able = ventureInvestors(market: market).filter { $0.cash >= total }
        let bids = able.compactMap { investor in VentureShareRules.investorLimit(for: venture, investor: investor.key, seed: seed, week: week).map { (key: investor.key, limit: $0) } }
        guard let buyer = bids.max(by: { $0.limit < $1.limit }) else { return .refused("No investor can pay \(currency.display(total)) for these shares right now.") }
        guard price <= buyer.limit + VentureShareRules.priceTolerance else {
            return .refused("No investor pays more than \(currency.display(buyer.limit)) a share for these shares right now.")
        }
        switch VentureShares.transfer(venture: venture, seller: me, buyer: .player(buyer.key), shares: shares, pricePerShare: price) {
        case .failure(let error):
            return .refused(error.words(band: VentureShareRules.allowedPrices(for: venture), currency: currency))
        case .success(let outcome):
            applyVentureOutcome(outcome, world: &world, market: &market)
            return .done("Sold \(shares.formatted()) shares of \(venture.name) for \(currency.display(total)).")
        }
    }

    mutating func proposeVentureDividend(_ id: VentureID, amount: Double, currency: Currency, world: inout VentureWorld, market: inout MarketWorld) -> VentureActionResult {
        guard let venture = world.venture(id) else { return .refused("That venture is gone.") }
        guard VentureCents.cents(amount) <= VentureCents.cents(venture.cash) else { return .refused("The venture has \(currency.display(venture.cash)) in its account.") }
        switch VentureDividends.propose(venture: venture, by: playerOwner, amount: amount) {
        case .failure(let error):
            return .refused(error.words(band: nil, currency: currency))
        case .success(let outcome):
            applyVentureOutcome(outcome, world: &world, market: &market)
            settleVenture(id, world: &world, market: &market)
            return openVentureProposalWords(id, world: world, passed: "The owners agreed. \(currency.display(amount)) was paid out.", waiting: "The vote is open. A dividend needs more than half of the shares.")
        }
    }

    mutating func voteOnVenture(_ id: VentureID, proposalID: Int, approve: Bool, currency: Currency, world: inout VentureWorld, market: inout MarketWorld) -> VentureActionResult {
        guard let venture = world.venture(id) else { return .refused("That venture is gone.") }
        switch VentureVoting.vote(venture: venture, proposalID: proposalID, voter: playerOwner, approve: approve) {
        case .failure(let error):
            return .refused(error.words(band: nil, currency: currency))
        case .success(let outcome):
            applyVentureOutcome(outcome, world: &world, market: &market)
            settleVenture(id, world: &world, market: &market)
            let proposal = world.venture(id)?.proposals.first { $0.id == proposalID }
            let state = proposal.flatMap { p in world.venture(id).map { p.state(in: $0.capTable) } }
            switch state {
            case .executed, .approved: return .done("Your vote carried it.")
            case .rejected: return .done("Your vote turned it down.")
            default: return .done("Your vote is counted.")
            }
        }
    }

    private func openVentureProposalWords(_ id: VentureID, world: VentureWorld, passed: String, waiting: String) -> VentureActionResult {
        guard let venture = world.venture(id), let last = venture.proposals.last else { return .done(passed) }
        return last.executed ? .done(passed) : .done(waiting)
    }
}
