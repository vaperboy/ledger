import SwiftUI
import GameCore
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
