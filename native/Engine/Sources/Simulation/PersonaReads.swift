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
}
