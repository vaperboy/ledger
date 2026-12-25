import SwiftUI
import GameCore
import Countries
import Businesses
import Simulation

enum DeliveryWords {
    static func speed(_ s: DeliverySpeed) -> String {
        switch s {
        case .cheap: "Cheap"
        case .normal: "Normal"
        case .fast: "Fast"
        }
    }

    static func arrives(days: Int) -> String {
        switch days {
        case 0: "Arrives the same day"
        case 1: "Arrives the next morning"
        default: "Arrives in \(days) days"
        }
    }

    static func days(_ n: Int) -> String { n == 0 ? "same day" : n == 1 ? "1 day" : "\(n) days" }

    static func savedGoods(_ goods: [String]) -> String {
        let lead: String = "Pays less for "
        switch goods.count {
        case 0: return lead + "goods from abroad"
        case 1: return lead + goods[0]
        case 2: return lead + goods[0] + " and " + goods[1]
        default: return lead + goods[0] + ", " + goods[1] + " and \(goods.count - 2) more"
        }
    }
}

enum DeliveryMoney {
    static func home(_ e: GameEngine) -> Currency {
        let code: String = e.state.homeCountryCode
        return Currency(country: e.data.countries.resolve(code, orHome: code), rates: ExchangeRates(drift: e.state.exchangeRates.values))
    }

    static func server(_ amount: Double, code: String, _ e: GameEngine) -> String {
        MBMoneyFormat.price(amount * OnlineSettlements.rate(code, e.state, e.data), home(e)).text
    }

    static func serverTotal(_ amount: Double, code: String, _ e: GameEngine) -> String {
        total(amount * OnlineSettlements.rate(code, e.state, e.data), home(e))
    }

    static func text(_ value: Double, _ cur: Currency) -> String { MBMoneyFormat.price(value, cur).text }

    static func monthly(_ weekly: Double, _ cur: Currency) -> String { cur.monthly(weekly: weekly) }
    static func total(_ value: Double, _ cur: Currency) -> String { SupplierWords.money(value, cur) }
}

struct DeliveryFigure: View {
    var value: String
    var label: String

    var body: some View {
        VStack(alignment: .leading, spacing: MB.Space.xxs) {
            Text(value).mbText(.cardTitle, color: MB.inkBright).lineLimit(1).minimumScaleFactor(0.7)
            Text(label).mbText(.caption, color: MB.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct DeliveryUnavailable: View {
    var problem: ServerFeatureProblem? = nil
    var retry: (() -> Void)? = nil

    var body: some View {
        Group {
            switch problem {
            case .failed?:
                MBEmptyState.error(title: ServerFeatureProblem.failed.line, retry: retry)
            default:
                MBEmptyState.nothingYet(title: (problem ?? .missing).line)
            }
        }
        .accessibilityIdentifier("delivery-unavailable")
    }
}
