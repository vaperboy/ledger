import Foundation
import GameCore
import Countries
import Employees
import Finance

extension ManagerModel {

    @discardableResult
    static func fillManager(_ s: inout GameState, companyID: Int, by: String, why: String, data: GameData) -> Person? {
        guard let ci = s.companyIndex(companyID), s.companies[ci].managerID == nil, s.companies[ci].status == .open || s.companies[ci].status == .setup, let bd = data.catalog[s.companies[ci].type] else { return nil }
        for _ in 0..<3 {
            var found = (0..<3).map { _ in generateCandidate(company: s.companies[ci], type: bd.managerType, faces: false, state: &s, data: data) }
            found.append(generateCandidate(company: s.companies[ci], type: "gen", faces: false, state: &s, data: data))
            guard let deal = AutoHire.bestManagerDeal(candidates: found, companyID: companyID, hirer: nil, state: &s, data: data),
                  hire(&s, personID: deal.person.id, companyID: companyID, monthlyWage: deal.price, data: data) == .ok, let n = s.people[deal.person.id] else { continue }
            s.note((by.isEmpty ? "\(n.name) was appointed" : "\(by) appointed \(n.name)") + " as manager of \(s.companies[ci].name)" + (why.isEmpty ? "" : " after \(why)") + ".", tone: "n", companyID: companyID)
            return n
        }
        return nil
    }
}
