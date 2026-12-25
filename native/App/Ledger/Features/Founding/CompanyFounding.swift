import SwiftUI
import GameCore
import Countries
import Finance
import Simulation

struct FoundingRequest: Equatable {
    var tradeID: String
    var cityID: String
    var size: Double?
    var name: String
    var pick: NewCompanyPlan.Pick?
    var choices: SetupChoices
}

enum FoundingResult {
    case founded(companyID: Int, note: String?)
    case refused(String)
}

@MainActor enum CompanyFounding {
    static func commit(_ r: FoundingRequest, store: GameStore) -> FoundingResult {
        let result = store.act {
            $0.startCompanyChoosingPremises(
                tradeID: r.tradeID, cityID: r.cityID, size: r.size, name: r.name.isEmpty ? nil : r.name,
                pick: r.pick, choices: r.choices)
        }
        switch result {
        case .success(let out):
            return .founded(companyID: out.companyID, note: note(out))
        case .failure(.banned(let why)):
            return .refused(why)
        case .failure(.notYetAvailable):
            return .refused("This kind of business is coming in a later update.")
        case .failure(.notEnoughCash):
            return .refused("Not enough cash for the registration costs.")
        case .failure(.notAllowedHere):
            return .refused("This company can't be started here.")
        case nil:
            return .refused("Nothing happened: the game is not ready. Try again.")
        }
    }

    static func celebrate(companyID id: Int, tradeID: String, cityID: String, cost: Double?, funded: Bool, cashBefore: Double, first: Bool, store: GameStore) {
        guard let e = store.engine else { return }
        let state = e.state
        let company = state.companies.first { $0.id == id }
        let tradeName: String = e.data.catalog[tradeID]?.name ?? ""
        let cityName: String = e.homeCountry.cities.first { $0.id == cityID }?.name ?? "Home city"
        let cashAfter: Double = Payments.liquid(state)
        if first { Analytics.shared.funnel(.funnelCompany) }
        let loan: Double = funded ? OpeningLoan.amount(state) : 0
        let grant: Double = funded ? StartGrant.amount(state) : 0
        let spent: Double = max(0, cashBefore - cashAfter) + loan + grant
        let inAll: Double = funded ? spent : cost ?? spent
        FoundingCenter.shared.begin(FoundingMoment.Summary(
            companyName: company?.name ?? tradeName, tradeID: tradeID, tradeName: tradeName, cityName: cityName, cost: inAll,
            cashBefore: cashBefore, cashAfter: cashAfter, loan: loan, grant: grant, currency: e.homeCurrency,
            dateText: GameCalendar.dateString(week: state.week, dayOffset: state.day), first: first, companyID: id,
            opensLine: company?.status == .open ? "Opens today" : "Opens when set-up is done"), events: store.events)
    }

    private static func note(_ out: NewCompanyOutcome) -> String? {
        if out.premises == .notEnoughCash {
            return "Founded, but the company could not pay for the place you picked. Choose premises in AirStay."
        }
        if !out.skipped.isEmpty {
            let titles = out.skipped.prefix(3).map(\.title).joined(separator: ", ")
            return "Founded. Left for you to decide: " + titles + (out.skipped.count > 3 ? " and more." : ".")
        }
        if !out.setupNotes.isEmpty {
            return "Founded. Some set-up is left (usually cash): see the checklist in the company."
        }
        return nil
    }
}
