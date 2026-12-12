import Foundation
import GameCore
import Finance
import Ventures

extension GameState {
    mutating func applyVentureOutcome(_ outcome: VentureOutcome, world: inout VentureWorld, market: inout MarketWorld) {
        world.replace(outcome.venture)
        let name = outcome.venture.name
        for effect in outcome.effects {
            switch effect {
            case .money(let move):
                moveVentureMoney(move, ventureName: name, market: &market)
            case .assetsTransferred(let transfer):
                for ref in transfer.assets where holdings.contains(ref) { try? holdings.transfer(ref, to: transfer.to) }
            case .notice(let notice):
                world.addNotices([notice])
                tellPlayerAboutVenture(notice, name: name)
            case .sharesIssued, .sharesTransferred:
                break
            }
        }
    }

    private mutating func moveVentureMoney(_ move: VentureMove, ventureName: String, market: inout MarketWorld) {
        let amount = VentureCents.rounded(move.amount)
        guard amount > 0 else { return }
        if let from = move.from { adjustVentureCash(from, by: -amount, label: Self.ventureLabel(move.category, name: ventureName, paying: true), market: &market) }
        if let to = move.to { adjustVentureCash(to, by: amount, label: Self.ventureLabel(move.category, name: ventureName, paying: false), market: &market) }
    }

    private mutating func adjustVentureCash(_ owner: OwnerRef, by amount: Double, label: String, market: inout MarketWorld) {
        if owner == playerOwner {
            Ledger.move(&self, amount, why: label)
        } else if case .player(let id) = owner {
            market.computerCash[id, default: 0] += amount
        }
    }

    static func ventureLabel(_ category: VentureMoneyCategory, name: String, paying: Bool) -> String {
        switch category {
        case .capitalContribution: return paying ? "Put into \(name)" : "Capital in \(name)"
        case .shareIssue, .sharePurchase: return paying ? "Shares in \(name) bought" : "Shares in \(name) sold"
        case .dividend: return "Dividend from \(name)"
        case .assetSale, .businessMoveOut: return paying ? "Bought from \(name)" : "Sold to \(name)"
        case .windUpPayout: return paying ? "Paid in to close \(name)" : "Share of \(name) on closing"
        case .setUpMoney: return paying ? "Set-up money paid out by \(name)" : "Set-up money from \(name)"
        case .companySale: return paying ? "Sale of the company paid to \(name)" : "Sale of the company received by \(name)"
        case .loanDrawn, .loanRepaid, .incomeTax, .debtPayment: return name
        }
    }

    private mutating func tellPlayerAboutVenture(_ notice: VentureNotice, name: String) {
        guard notice.recipient == playerOwner else { return }
        switch notice.kind {
        case .dividendPaid: note("\(name) paid you a dividend.", tone: "good")
        case .proposalOpened: note("A vote is open at \(name).", tone: "n")
        case .proposalApproved: note("A vote at \(name) passed.", tone: "n")
        case .proposalRejected: note("A vote at \(name) was turned down.", tone: "n")
        case .closed: note("\(name) has closed.", tone: "n")
        default: break
        }
    }
}
