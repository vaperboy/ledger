import Foundation
import GameCore
import Countries
import Finance
import Businesses
import Ventures

extension GameState {
    static func pitchLabel(_ reason: PitchPaymentReason, name: String, refundWords: String) -> String {
        switch reason {
        case .samples: return "Samples for \(name)"
        case .marketing: return "Marketing for \(name)"
        case .backing: return "Backed \(name), held until the goal is reached"
        case .refund: return "Refund from \(name): \(refundWords)"
        }
    }

    mutating func applyPitchPayments(_ payments: [PitchPayment], name: String, refundWords: String = "goal not reached", world: inout PitchWorld, market: inout MarketWorld) {
        for payment in payments {
            let amount = VentureCents.rounded(payment.amount)
            guard amount != 0 else { continue }
            if payment.reason == .samples || payment.reason == .marketing { world.spentOnPitches = VentureCents.rounded(world.spentOnPitches - amount) }
            if payment.owner == playerOwner {
                Ledger.move(&self, amount, why: Self.pitchLabel(payment.reason, name: name, refundWords: refundWords))
            } else if case .player(let id) = payment.owner {
                market.computerCash[id, default: 0] += amount
            }
        }
    }

    mutating func refundPitch(_ id: Int, refundWords: String, world: inout PitchWorld, market: inout MarketWorld) {
        guard let pitch = world.pitch(id), case .success(let outcome) = PitchRules.refund(pitch: pitch, week: week) else { return }
        world.replace(outcome.pitch)
        applyPitchPayments(outcome.payments, name: pitch.name, refundWords: refundWords, world: &world, market: &market)
        let me = playerOwner
        if pitch.founder == me {
            note("\(pitch.name) did not reach its goal. Backers were refunded; the samples and marketing are gone.", tone: "warn")
        } else if pitch.backed(by: me) > 0 {
            note("\(pitch.name) was refunded to you in full.", tone: "n")
        }
        world.trimClosed()
    }

    mutating func convertComputerPitch(_ id: Int, currency: Currency, pitches: inout PitchWorld, ventures: inout VentureWorld) {
        guard let pitch = pitches.pitch(id) else { return }
        let ventureID = ventures.takeID()
        guard case .success(let conversion) = PitchRules.convert(pitch: pitch, ventureID: ventureID, homeCountry: homeCountryCode, week: week, shareValue: currency.rate) else {
            ventures.nextID -= 1
            return
        }
        pitches.replace(conversion.pitch)
        ventures.ventures.append(conversion.venture)
        let me = playerOwner
        let mine = conversion.venture.capTable.fraction(of: me)
        if mine > 0 {
            note("\(pitch.name) reached its goal and is now a venture. You own \(NumberStyle.home.percentPoints(mine * 100, decimals: 1)).", tone: "good")
        }
        pitches.trimClosed()
    }
}

struct PitchScale {
    var currency: Currency

    var leastGoal: Double { currency.scaledPrice(PitchRules.leastGoal) }
    var leastBacking: Double { max(currency.scaledPrice(PitchRules.leastBacking), currency.rate * 2) }
    var shareValue: Double { currency.rate }

    func samples(_ style: PitchStyle) -> Double { currency.scaledPrice(style.samplesCost) }
    func marketing(_ style: PitchStyle) -> Double { currency.scaledPrice(style.marketingCost) }
    func total(_ style: PitchStyle) -> Double { samples(style) + marketing(style) }
}
