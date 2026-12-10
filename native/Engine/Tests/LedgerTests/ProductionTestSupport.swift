import XCTest
import GameCore
import Finance
import Businesses
import Property
import Production
@testable import Simulation

struct ProductionSetup {
    var company: Int
    var farm: AssetRef
}

enum ProductionTestSupport {
    static func setup(_ e: inout GameEngine) throws -> ProductionSetup {
        let company = ScenarioTests.start(&e, "cafe")
        let farm = BuildTestSupport.addBuilding(&e, kind: .farm)
        try e.assignBusiness(building: farm, businessID: company).get()
        return ProductionSetup(company: company, farm: farm)
    }

    static func hireWorkers(_ e: inout GameEngine, company: Int, count: Int) -> [Int] {
        var ids: [Int] = []
        e.update { s, data, _ in
            for _ in 0..<count {
                var person = Hiring.generateCandidate(role: "cook", company: s.company(company), tier: "mid", state: &s, data: data)
                person.employerID = company
                s.people[person.id] = person
                var member = StaffMember(raw: [:])
                member.id = person.id
                member.set("role", person.role)
                member.monthlyWage = person.askingMonthlyWage
                member.hiredWeek = s.week
                member.payBasis = "hour"
                member.lastRaiseWeek = s.week
                s.hireStaff(member, intoBusiness: company)
                ids.append(person.id)
            }
        }
        return ids.sorted()
    }

    static func runLine(_ e: inout GameEngine, recipe: String, in building: AssetRef, machine: ProductionMachineKind, workers: Int, company: Int) throws -> Int {
        let line = try e.startProductionLine(building: building, recipeID: recipe).get()
        _ = try e.buyProductionMachine(line: line, kind: machine).get()
        for id in hireWorkers(&e, company: company, count: workers) { try e.assignProductionWorker(line: line, personID: id).get() }
        return line
    }

    static func stock(_ e: GameEngine, _ good: String, in building: AssetRef) -> Double {
        e.state.stock(of: GoodID(rawValue: good), in: building)
    }
}
