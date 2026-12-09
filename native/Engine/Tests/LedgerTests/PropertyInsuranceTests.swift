import XCTest
import GameCore
@testable import Property

final class PropertyInsuranceTests: XCTestCase {
    private let tuning = PropertyTuning.bundled
    private let plot = Plot(id: 1, country: "US", city: "x", district: "d", sizeM2: 600, price: 200_000)

    private func hotel(insured: Bool, condition: Double = 100, id: Int = 4) -> Building {
        Building(id: id, owner: .player("me"), kind: .hotel, plot: plot, floors: 4, buildCost: 2_000_000, condition: condition, insured: insured)
    }

    func testPremiumIsAShareOfValueOnlyWhenInsured() {
        XCTAssertEqual(PropertyInsurance.monthlyPremium(hotel(insured: true), value: 2_000_000, tuning: tuning), 2_000_000 * tuning.insurance.monthlyPremiumShare, accuracy: 0.01)
        XCTAssertEqual(PropertyInsurance.monthly(hotel(insured: false), value: 2_000_000, tuning: tuning), [])
        XCTAssertEqual(PropertyInsurance.monthly(hotel(insured: true), value: 1_000_000, tuning: tuning), [.pay(1_500, .insurancePremium)])
    }

    func testRollIsDeterministic() {
        for week in 0..<200 {
            let a = PropertyInsurance.weeklyRoll(hotel(insured: false), week: week, seed: 42, tuning: tuning)
            let b = PropertyInsurance.weeklyRoll(hotel(insured: false), week: week, seed: 42, tuning: tuning)
            XCTAssertEqual(a, b)
        }
    }

    private func damages(condition: Double, weeks: Int = 4_000) -> [PropertyDamage] {
        (0..<weeks).compactMap { PropertyInsurance.weeklyRoll(hotel(insured: false, condition: condition), week: $0, seed: 7, tuning: tuning) }
    }

    func testBothKindsOfDamageHappenAtPlausibleRates() {
        let list = damages(condition: 100)
        let fires = list.filter { $0.kind == .fire }.count
        let storms = list.filter { $0.kind == .storm }.count
        XCTAssertGreaterThan(fires, 0)
        XCTAssertGreaterThan(storms, fires)
        XCTAssertLessThan(list.count, 40)
    }

    func testRunDownBuildingsBurnAndFloodMoreOften() {
        XCTAssertGreaterThan(damages(condition: 0).count, damages(condition: 100).count)
    }

    func testDamageShareStaysInsideRange() {
        for d in damages(condition: 30) {
            let range = d.kind == .fire ? (tuning.insurance.fireDamageMin, tuning.insurance.fireDamageMax) : (tuning.insurance.stormDamageMin, tuning.insurance.stormDamageMax)
            XCTAssertGreaterThanOrEqual(d.share, range.0)
            XCTAssertLessThanOrEqual(d.share, range.1)
        }
    }

    func testInsuredClaimPaysTheRepairCost() {
        let damage = PropertyDamage(kind: .fire, share: 0.3)
        let (after, effects) = PropertyInsurance.apply(damage, to: hotel(insured: true), tuning: tuning)
        XCTAssertEqual(effects.total(paid: .repair), 600_000, accuracy: 0.01)
        XCTAssertEqual(effects.total(received: .insuranceClaim), 600_000 - 40_000, accuracy: 0.01)
        XCTAssertTrue(effects.hasNotice(.fire))
        XCTAssertTrue(effects.hasNotice(.claimPaid))
        XCTAssertLessThan(after.condition, 100)
    }

    func testUninsuredOwnerPaysTheRepairHimself() {
        let (_, effects) = PropertyInsurance.apply(PropertyDamage(kind: .storm, share: 0.1), to: hotel(insured: false), tuning: tuning)
        XCTAssertEqual(effects.total(paid: .repair), 200_000, accuracy: 0.01)
        XCTAssertEqual(effects.total(received: .insuranceClaim), 0)
        XCTAssertTrue(effects.hasNotice(.storm))
        XCTAssertFalse(effects.hasNotice(.claimPaid))
    }

    func testWeeklyWrapperAppliesDamageWhenRolled() {
        var hits = 0
        for week in 0..<4_000 {
            let (_, effects) = PropertyInsurance.weekly(hotel(insured: true), week: week, seed: 7, tuning: tuning)
            if !effects.isEmpty {
                hits += 1
                XCTAssertEqual(effects.total(paid: .repair) - effects.total(received: .insuranceClaim), PropertyInsurance.deductible(value: 2_000_000, repair: effects.total(paid: .repair), tuning: tuning), accuracy: 0.01)
            }
        }
        XCTAssertGreaterThan(hits, 0)
    }

    func testStormSeverityScalesStormRisk() {
        let calm = (0..<4_000).filter { PropertyInsurance.weeklyRoll(hotel(insured: false), week: $0, seed: 3, stormSeverity: 0, tuning: tuning)?.kind == .storm }.count
        let wild = (0..<4_000).filter { PropertyInsurance.weeklyRoll(hotel(insured: false), week: $0, seed: 3, stormSeverity: 3, tuning: tuning)?.kind == .storm }.count
        XCTAssertEqual(calm, 0)
        XCTAssertGreaterThan(wild, 0)
    }

    func testBuildingSecuringALoanMustBeInsured() {
        XCTAssertFalse(PropertyLoanRule.canSecureLoan(hotel(insured: false)))
        XCTAssertTrue(PropertyLoanRule.canSecureLoan(hotel(insured: true)))
        XCTAssertNil(PropertyLoanRule.setInsured(hotel(insured: true), to: false, securingLoan: true))
        XCTAssertEqual(PropertyLoanRule.setInsured(hotel(insured: true), to: false, securingLoan: false)?.insured, false)
        XCTAssertEqual(PropertyLoanRule.setInsured(hotel(insured: false), to: true, securingLoan: true)?.insured, true)
    }

    func testDeductibleIsTwoPercentOfValueWithAFloorAndNeverAboveTheRepair() {
        XCTAssertEqual(PropertyInsurance.deductible(value: 2_000_000, repair: 500_000, tuning: tuning), 40_000, accuracy: 0.01)
        XCTAssertEqual(PropertyInsurance.deductible(value: 100_000, repair: 50_000, tuning: tuning), 5_000, accuracy: 0.01)
        XCTAssertEqual(PropertyInsurance.deductible(value: 2_000_000, repair: 3_000, tuning: tuning), 3_000, accuracy: 0.01)
        let (_, effects) = PropertyInsurance.apply(PropertyDamage(kind: .storm, share: 0.1), to: hotel(insured: true), value: 3_000_000, tuning: tuning)
        XCTAssertEqual(effects.total(received: .insuranceClaim), 200_000 - 60_000, accuracy: 0.01)
    }
}
