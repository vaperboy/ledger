import Foundation
import GameCore
import Countries
import Businesses

public extension GameEngine {
    func personaCountry(companyID: Int? = nil) -> Country {
        let code = companyID.flatMap { state.company($0)?.countryCode } ?? state.homeCountryCode
        return data.countries.resolve(code, orHome: state.homeCountryCode)
    }

    func loanOfficer() -> Persona {
        Personas.person("\(state.seed):bank", country: personaCountry(), family: "fin", trade: "Bank")
    }

    func deskBuyer(_ r: DeskRequest, companyID: Int) -> Persona {
        r.persona(personaCountry(companyID: companyID))
    }

    func openMarketTrader(companyID: Int, line: String) -> Persona? {
        state.company(companyID).map { openMarketTrader($0, line: line) }
    }
}
