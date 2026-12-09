import XCTest
import GameCore
@testable import Property

final class PropertyConstructionTests: XCTestCase {
    private let tuning = PropertyTuning.bundled
    private let plot = Plot(id: 1, country: "US", city: "x", district: "d", sizeM2: 3_000, price: 100_000)

    private func project(kind: BuildingKind = .house, floors: Int = 1, luxury: Int = 1, mode: ConstructionMode = .selfManaged) -> ConstructionProject {
        ConstructionCompletion.newProject(id: 7, owner: .player("me"), plot: plot, kind: kind, floors: floors, luxury: luxury, mode: mode, tuning: tuning)!
    }

    private func run(_ start: ConstructionProject, weeks: Int, feed: ((ConstructionProject) -> ConstructionProject)? = nil) -> (ConstructionProject, [PropertyEffect]) {
        var current = start
        var all: [PropertyEffect] = []
        for _ in 0..<weeks {
            if let feed { current = feed(current) }
            let step = ConstructionRules.weeklyStep(current, tuning: tuning)
            current = step.0
            all += step.1
        }
        return (current, all)
    }

    private func supplied(_ p: ConstructionProject) -> ConstructionProject {
        let delivered = ConstructionRules.deliver(p.plan.materials, to: p).project
        return ConstructionRules.assignCrew(p.plan.crewNeeded, to: delivered)
    }

    func testStartWithPermitPaysFeeAndWaits() {
        let (started, effects) = ConstructionRules.start(project())
        XCTAssertEqual(started.state, .waitingForPermit)
        XCTAssertEqual(started.permitWeeksLeft, started.plan.permitWeeks)
        XCTAssertEqual(effects, [.pay(started.plan.permit!.fee, .permitFee)])
    }

    func testPermitWaitCountsDownThenWaitsForMaterials() {
        var (current, _) = ConstructionRules.start(project())
        let wait = current.permitWeeksLeft
        var granted = false
        for _ in 0..<wait {
            let step = ConstructionRules.weeklyStep(current, tuning: tuning)
            current = step.0
            granted = granted || step.1.hasNotice(.permitGranted)
        }
        XCTAssertEqual(current.state, .waitingForMaterials)
        XCTAssertTrue(granted)
    }

    func testCasinoPermitIsALicenceWithAFee() {
        let big = Plot(id: 2, country: "US", city: "x", district: "d", sizeM2: 5_000, price: 1)
        let casino = ConstructionCompletion.newProject(id: 1, owner: .player("me"), plot: big, kind: .casino, floors: 1, luxury: 1, mode: .selfManaged)!
        XCTAssertEqual(casino.plan.permit?.kind, .licence)
        XCTAssertEqual(ConstructionRules.start(casino).1, [.pay(casino.plan.permit!.fee, .permitFee)])
    }

    func testFullySuppliedProjectFinishesOnTime() {
        var (current, _) = ConstructionRules.start(project())
        current = supplied(current)
        let total = current.permitWeeksLeft + current.plan.weeks + 1
        let (done, effects) = run(current, weeks: total)
        XCTAssertEqual(done.state, .done)
        XCTAssertEqual(done.delayedWeeks, 0)
        XCTAssertTrue(effects.hasNotice(.constructionDone))
    }

    func testMissingMaterialsStallAndAskForGoods() {
        var (current, _) = ConstructionRules.start(project())
        current.permitWeeksLeft = 0
        current.state = .waitingForMaterials
        current = ConstructionRules.assignCrew(current.plan.crewNeeded, to: current)
        let (stalled, effects) = run(current, weeks: 3)
        XCTAssertEqual(stalled.state, .waitingForMaterials)
        XCTAssertEqual(stalled.progress, 0, accuracy: 1e-9)
        XCTAssertEqual(stalled.delayedWeeks, 3)
        XCTAssertTrue(effects.hasNotice(.materialsShort))
        XCTAssertTrue(effects.contains { if case .needGoods = $0 { return true } else { return false } })
    }

    func testPartialMaterialsLimitProgress() {
        var current = ConstructionRules.assignCrew(project().plan.crewNeeded, to: project())
        current.state = .building
        let half = current.plan.materials.mapValues { $0 / 2 }
        current = ConstructionRules.deliver(half, to: current).project
        let (after, _) = run(current, weeks: current.plan.weeks)
        XCTAssertLessThan(after.progress, 0.55)
        XCTAssertGreaterThan(after.progress, 0.3)
        XCTAssertEqual(after.state, .waitingForMaterials)
        XCTAssertGreaterThan(after.delayedWeeks, 0)
    }

    func testShortCrewSlowsBuilding() {
        var full = supplied(project())
        full.state = .building
        var half = full
        half.crewAssigned = full.plan.crewNeeded / 2
        let (fast, _) = run(full, weeks: 4)
        let (slow, effects) = run(half, weeks: 4)
        XCTAssertLessThan(slow.progress, fast.progress)
        XCTAssertEqual(slow.progress, fast.progress / 2, accuracy: 0.02)
        XCTAssertGreaterThan(slow.delayedWeeks, 0)
        XCTAssertTrue(effects.hasNotice(.crewShort))
    }

    func testNoCrewMeansNoProgress() {
        var current = supplied(project())
        current.crewAssigned = 0
        current.state = .building
        XCTAssertEqual(run(current, weeks: 5).0.progress, 0, accuracy: 1e-9)
    }

    func testDeliveryIsCappedAtWhatIsNeeded() {
        let p = project()
        let result = ConstructionRules.deliver([.cement: p.plan.materials[.cement]! + 10], to: p)
        XCTAssertEqual(result.project.delivered[.cement], p.plan.materials[.cement])
        XCTAssertEqual(result.leftover[.cement], 10)
    }

    func testProjectManagerChargesEighteenPercentAndFulfilsItself() {
        let managed = project(kind: .shop, floors: 2, mode: .projectManager)
        let (started, startEffects) = ConstructionRules.start(managed)
        XCTAssertEqual(startEffects.total(paid: .projectManagerFee), managed.plan.buildCost * 0.18, accuracy: 0.01)
        let total = started.permitWeeksLeft + started.plan.weeks + 2
        let (done, effects) = run(started, weeks: total)
        XCTAssertEqual(done.state, .done)
        XCTAssertEqual(done.delayedWeeks, 0)
        XCTAssertEqual(effects.total(paid: .constructionMaterials), done.plan.materialCost, accuracy: 1)
        XCTAssertEqual(effects.total(paid: .constructionCrew), done.plan.crewCost, accuracy: Double(done.plan.crewNeeded) * tuning.crewWeeklyWage)
        XCTAssertFalse(effects.contains { if case .needGoods = $0 { return true } else { return false } })
    }

    func testSelfManagedEmitsNoPurchasesOrCrewPay() {
        var current = supplied(ConstructionRules.start(project()).0)
        current.state = .building
        let (_, effects) = run(current, weeks: 3)
        XCTAssertEqual(effects.total(paid: .constructionMaterials), 0)
        XCTAssertEqual(effects.total(paid: .constructionCrew), 0)
    }

    func testFinishingCreatesTheBuilding() {
        var done = project(kind: .apartments, floors: 4, luxury: 2)
        done.state = .done
        let building = ConstructionCompletion.finish(done, existing: nil, newBuildingID: 55, tuning: tuning)
        XCTAssertEqual(building?.id, 55)
        XCTAssertEqual(building?.floors, 4)
        XCTAssertEqual(building?.luxury, 2)
        XCTAssertEqual(building?.condition, 100)
        XCTAssertEqual(building?.buildCost ?? 0, done.plan.buildCost, accuracy: 0.01)
        XCTAssertNil(ConstructionCompletion.finish(project(), existing: nil, newBuildingID: 1))
    }

    func testUpgradesChangeAnExistingBuilding() {
        let base = Building(id: 3, owner: .player("me"), kind: .hotel, plot: plot, floors: 4, luxury: 1, buildCost: 1_000_000)
        var floors = ConstructionCompletion.upgradeProject(id: 1, for: base, scope: .addFloors(count: 2), luxury: 1, mode: .selfManaged)!
        floors.state = .done
        XCTAssertEqual(ConstructionCompletion.finish(floors, existing: base, newBuildingID: 0)?.floors, 6)
        var rooms = ConstructionCompletion.upgradeProject(id: 2, for: base, scope: .addRooms(count: 10), luxury: 1, mode: .selfManaged)!
        rooms.state = .done
        let withRooms = ConstructionCompletion.finish(rooms, existing: base, newBuildingID: 0)!
        XCTAssertEqual(withRooms.capacity(), base.capacity() + 10)
        var lux = ConstructionCompletion.upgradeProject(id: 3, for: base, scope: .raiseLuxury(floors: 4, from: 1), luxury: 3, mode: .projectManager)!
        lux.state = .done
        let fancy = ConstructionCompletion.finish(lux, existing: base, newBuildingID: 0)!
        XCTAssertEqual(fancy.luxury, 3)
        XCTAssertGreaterThan(fancy.buildCost, base.buildCost)
        XCTAssertEqual(floors.targetBuildingID, 3)
    }

    func testUpgradeLimitsAreEnforced() {
        let house = Building(id: 3, owner: .player("me"), kind: .house, plot: plot, floors: 2, luxury: 2, buildCost: 100_000)
        XCTAssertNil(ConstructionCompletion.upgradeProject(id: 1, for: house, scope: .addFloors(count: 1), luxury: 2, mode: .selfManaged))
        XCTAssertNil(ConstructionCompletion.upgradeProject(id: 1, for: house, scope: .addRooms(count: 1), luxury: 2, mode: .selfManaged))
        XCTAssertNil(ConstructionCompletion.upgradeProject(id: 1, for: house, scope: .raiseLuxury(floors: 2, from: 2), luxury: 2, mode: .selfManaged))
    }
}
