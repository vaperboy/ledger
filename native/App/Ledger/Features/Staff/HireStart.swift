import Foundation
import GameCore
import Employees
import Businesses
import Simulation

enum HireStart {
    static func line(_ e: GameEngine, companyID: Int?, personID: Int) -> String? {
        guard let companyID, let m = e.state.staff(ofBusiness: companyID).first(where: { (s: StaffMember) -> Bool in s.id == personID }) else { return nil }
        let hours: Int = Int((m.weeklyHours ?? 40 * m.partTimeShare).rounded())
        return text(weeklyHours: hours, opening: e.customerHours(companyID: companyID).map { (h: CustomerHours) -> (from: Int, to: Int) in (h.openFrom, h.openTo) })
    }

    static func text(weeklyHours: Int, opening: (from: Int, to: Int)?) -> String {
        let work: String = "Starts today, \(weeklyHours.countText("hour")) a week"
        guard let opening else { return work }
        return work + (opening.from <= 0 && opening.to >= 24 ? ". Open day and night" : ". Open from \(opening.from) to \(opening.to)")
    }
}
