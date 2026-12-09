import XCTest
import GameCore
@testable import Property

final class PropertyPlotDistrictTests: XCTestCase {
    private let tuning = PropertyTuning.bundled

    private func district(index: Double = 1) -> District {
        District(id: "NO-oslo-west", country: "NO", city: "oslo", name: "West", valueIndex: index)
    }

    private func building(id: Int, condition: Double = 100, use: BuildingUse = .ownerLivesIn) -> Building {
        let plot = Plot(id: id, country: "NO", city: "oslo", district: "West", sizeM2: 300, price: 100_000)
        return Building(id: id, owner: .player("me"), kind: .house, plot: plot, floors: 1, buildCost: 100_000, condition: condition, use: use)
    }

    func testPlotPriceScalesWithSizeCityAndDistrict() {
        let small = PlotPricing.plot(id: 1, country: "NO", city: "oslo", district: district(), sizeM2: 250, cityPriceLevel: 1, tuning: tuning)
        let big = PlotPricing.plot(id: 2, country: "NO", city: "oslo", district: district(), sizeM2: 500, cityPriceLevel: 1, tuning: tuning)
        let rich = PlotPricing.plot(id: 3, country: "NO", city: "oslo", district: district(index: 1.5), sizeM2: 250, cityPriceLevel: 1, tuning: tuning)
        let dear = PlotPricing.plot(id: 4, country: "NO", city: "oslo", district: district(), sizeM2: 250, cityPriceLevel: 1.4, tuning: tuning)
        XCTAssertEqual(big.price, small.price * 2, accuracy: 1)
        XCTAssertEqual(rich.price, small.price * 1.5, accuracy: 1)
        XCTAssertEqual(dear.price, small.price * 1.4, accuracy: 1)
        XCTAssertEqual(PlotPricing.purchase(small), [.pay(small.price, .plotPurchase)])
    }

    func testPlotFitsOnlyKindsThatFitItsSize() {
        let plot = Plot(id: 1, country: "NO", city: "oslo", district: "West", sizeM2: 300, price: 1)
        XCTAssertTrue(plot.fits(.house))
        XCTAssertTrue(plot.fits(.restaurant))
        XCTAssertFalse(plot.fits(.casino))
        XCTAssertFalse(plot.fits(.factory))
    }

    func testPlotLandValueFollowsDistrictIndex() {
        let plot = Plot(id: 1, country: "NO", city: "oslo", district: "West", sizeM2: 300, price: 100_000, districtIndexAtPricing: 1)
        XCTAssertEqual(plot.currentValue(districtIndex: 1.25), 125_000, accuracy: 0.01)
    }

    func testDistrictFollowsHousingFactorUpAndDown() {
        var up = district()
        var down = district()
        for _ in 0..<26 {
            up = DistrictValue.weekly(up, housingFactor: 1.3, pulse: NeighbourhoodPulse(), tuning: tuning)
            down = DistrictValue.weekly(down, housingFactor: 0.7, pulse: NeighbourhoodPulse(), tuning: tuning)
        }
        XCTAssertGreaterThan(up.valueIndex, 1.1)
        XCTAssertLessThan(up.valueIndex, 1.3)
        XCTAssertLessThan(down.valueIndex, 0.9)
        XCTAssertGreaterThan(down.valueIndex, 0.7)
    }

    func testGoodCompletedBuildingsLiftTheDistrict() {
        let calm = DistrictValue.weekly(district(), housingFactor: 1, pulse: NeighbourhoodPulse(), tuning: tuning)
        let lifted = DistrictValue.weekly(district(), housingFactor: 1, pulse: NeighbourhoodPulse(completedGoodBuildings: 3), tuning: tuning)
        XCTAssertGreaterThan(lifted.valueIndex, calm.valueIndex)
    }

    func testEmptyAndRunDownBuildingsDragTheDistrictDown() {
        let drag = DistrictValue.weekly(district(), housingFactor: 1, pulse: NeighbourhoodPulse(emptyBuildings: 3, runDownBuildings: 2), tuning: tuning)
        XCTAssertLessThan(drag.valueIndex, 1)
    }

    func testDistrictIndexStaysInsideItsLimitsAndMovesGently() {
        var high = district(index: tuning.district.maxIndex)
        high = DistrictValue.weekly(high, housingFactor: 3, pulse: NeighbourhoodPulse(completedGoodBuildings: 50), tuning: tuning)
        XCTAssertLessThanOrEqual(high.valueIndex, tuning.district.maxIndex)
        let low = DistrictValue.weekly(district(), housingFactor: 0.1, pulse: NeighbourhoodPulse(emptyBuildings: 99), tuning: tuning)
        XCTAssertGreaterThanOrEqual(low.valueIndex, 1 - tuning.district.maxWeeklyMove - 1e-9)
    }

    func testPulseCountsOnlyBuildingsNearbyThatAreGoodEmptyOrRunDown() {
        let fresh = building(id: 1)
        let rundown = building(id: 2, condition: 20, use: .empty)
        let pulse = NeighbourhoodPulse.measure(buildings: [fresh, rundown], completedIDs: [1, 2], tuning: tuning)
        XCTAssertEqual(pulse.completedGoodBuildings, 1)
        XCTAssertEqual(pulse.emptyBuildings, 1)
        XCTAssertEqual(pulse.runDownBuildings, 1)
    }

    func testDistrictListUsesOnlyItsOwnBuildings() {
        let other = District(id: "NO-oslo-east", country: "NO", city: "oslo", name: "East")
        let next = DistrictValue.weekly(districts: [district(), other], housingFactor: 1, buildings: [building(id: 1, condition: 10, use: .empty)], completedIDs: [], tuning: tuning)
        XCTAssertLessThan(next[0].valueIndex, 1)
        XCTAssertEqual(next[1].valueIndex, 1, accuracy: 1e-9)
    }
}
