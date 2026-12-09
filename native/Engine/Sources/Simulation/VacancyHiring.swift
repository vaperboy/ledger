import Foundation
import GameCore
import Countries
import Businesses

public struct VacancyRoute: Equatable, Sendable {
    public var post: HirePost
    public var companyID: Int?
    public var roleTitle: String
    public var searchFee: Double
}

public extension GameEngine {
    func vacancyRoute(_ v: TeamOverview.Vacancy) -> VacancyRoute? {
        let fee = ManagerModel.searchFee(currency: homeCurrency)
        guard v.post == "mgr" else { return nil }
        return v.companyID.map { VacancyRoute(post: .manager, companyID: $0, roleTitle: v.title, searchFee: fee) }
    }

    mutating func searchVacancy(_ v: TeamOverview.Vacancy) -> [Person]? {
        guard let route = vacancyRoute(v), route.post == .manager, let id = route.companyID else { return nil }
        if let co = state.company(id), !co.value(CompanyKey.managerNotice).isNull { return findSuccessor(companyID: id) }
        return searchManagers(companyID: id)
    }
}
