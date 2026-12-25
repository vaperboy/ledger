import XCTest
import GameCore
import Property
import Simulation
@testable import Ledger

final class BuildPageWordsTests: XCTestCase {
    private func thing(_ id: Int, _ status: PropertyThingStatus, plot: Bool = false) -> PropertyThing {
        PropertyThing(ref: AssetRef(kind: plot ? .plot : .building, id: id), projectID: nil, kind: .house, status: status, district: "Centre", value: 1,
                      monthlyRent: 0, unitsLet: 0, units: 1, floors: 1, sizeM2: 100, frozen: false)
    }

    func testEveryPropertyIsInExactlyOneFilterBesidesAll() {
        let things = [thing(1, .emptyPlot, plot: true), thing(7, .plotLet, plot: true), thing(2, .building(progress: 0.5, weeksLeft: 3)), thing(3, .rentedOut), thing(4, .empty), thing(5, .livedIn), thing(6, .business("Cafe"))]
        for item in things {
            XCTAssertEqual(PropertyFilter.allCases.filter { $0 != .all && $0.keeps(item) }.count, 1, "\(item.status)")
        }
    }

    func testAlmostUntouchedLandIsNotCalledAHundredPercent() {
        XCTAssertEqual(BuyLandWords.landLeft(0.999, country: "Norway"), "Plenty of land left in Norway")
        XCTAssertTrue(BuyLandWords.landLeft(0.6, country: "Norway").hasPrefix("Land left: 60"))
    }

    func testTheDressingWordsSayWhatEachOneIs() {
        let shown = PlotWords.dressing([])
        XCTAssertEqual(shown.map(\.label), ["Lawn", "Fence", "Sign"])
        XCTAssertEqual(shown.map(\.value), ["Grass", "None", "None"])
    }

    func testTheWordsOfAFreePlaceFitWhatItIs() {
        XCTAssertEqual(CityCardWords.offered(.emptyPlot, floorM2: 0, buying: true, address: "Elm Road 2"), "Plot to buy, Elm Road 2")
        XCTAssertEqual(CityCardWords.offered(.house, floorM2: 120, buying: true, address: "Elm Road 2"), "House to buy, Elm Road 2")
        XCTAssertEqual(CityCardWords.offered(.farm, floorM2: 300, buying: false, address: "Elm Road 2"), "Farm to rent, Elm Road 2")
    }
}
