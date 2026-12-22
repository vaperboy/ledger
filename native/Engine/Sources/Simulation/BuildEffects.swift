import Foundation
import GameCore
import Businesses
import Finance
import Property

enum BuildEffects {
    static func label(_ category: PropertyMoneyCategory) -> String {
        switch category {
        case .plotPurchase: return "Plot of land"
        case .permitFee: return "Building permit"
        case .constructionMaterials: return "Building materials"
        case .constructionCrew: return "Builder crew"
        case .projectManagerFee: return "Project manager fee"
        case .upkeep: return "Building upkeep"
        case .repair: return "Building repairs"
        case .insurancePremium: return "Building insurance"
        case .insuranceClaim: return "Insurance payout"
        case .rentIncome: return "Rent from the town"
        }
    }

    static func message(_ kind: PropertyNoticeKind, name: String) -> (text: String, tone: String) {
        switch kind {
        case .permitGranted: return ("The permit for \(name) is granted.", "good")
        case .materialsShort: return ("\(name) is waiting for materials.", "bad")
        case .crewShort: return ("\(name) has too few builders.", "bad")
        case .constructionDone: return ("\(name) is finished.", "good")
        case .fire: return ("Fire at \(name).", "bad")
        case .storm: return ("Storm damage at \(name).", "bad")
        case .claimPaid: return ("The insurer paid for the damage at \(name).", "good")
        case .conditionLow: return ("\(name) is run down. Pay for upkeep.", "bad")
        }
    }

    static func apply(_ effects: [PropertyEffect], to s: inout GameState, name: String) {
        for effect in effects {
            switch effect {
            case .pay(let amount, let category):
                Payments.playerPays(&s, amount, label: label(category))
                book(&s, category, amount)
            case .receive(let amount, let category):
                Payments.playerReceives(&s, amount, label: label(category))
                book(&s, category, -amount)
            case .purchaseGoods(let good, let quantity, let cost):
                Payments.playerPays(&s, cost, label: label(.constructionMaterials))
                GoodsMarket.wanted(&s, good, s.homeCountryCode, units: Double(quantity))
            case .needGoods: break
            case .notice(let notice):
                let m = message(notice.kind, name: name)
                s.note(m.text, tone: m.tone)
            }
        }
    }

    static func book(_ s: inout GameState, _ category: PropertyMoneyCategory, _ amount: Double) {
        switch category {
        case .rentIncome: s.books.add("rev", -amount)
        case .insurancePremium: s.books.add("ins", amount)
        case .upkeep, .repair, .insuranceClaim: s.books.add("oth", amount)
        case .plotPurchase, .permitFee, .constructionMaterials, .constructionCrew, .projectManagerFee: break
        }
    }

    static func upfrontCost(_ effects: [PropertyEffect]) -> Double {
        effects.reduce(0) { sum, effect in
            if case .pay(let amount, _) = effect { return sum + amount }
            return sum
        }
    }
}
