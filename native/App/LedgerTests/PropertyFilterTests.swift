import XCTest
import GameCore
import Property
@testable import Ledger

final class PropertyFilterTests: XCTestCase {
    private func thing(_ status: PropertyThingStatus, frozen: Bool = false) -> PropertyThing {
        PropertyThing(ref: AssetRef(kind: .building, id: 1), projectID: nil, kind: .house, status: status, district: "", value: 0,
                      monthlyRent: 0, unitsLet: 0, units: 1, floors: 1, sizeM2: 100, frozen: frozen)
    }

    func testEveryThingIsInExactlyOneFilterBesidesAll() {
        let all: [PropertyThingStatus] = [.emptyPlot, .plotLet, .building(progress: 0.5, weeksLeft: 2), .rentedOut, .business("A"), .livedIn, .empty]
        for status in all {
            for frozen in [false, true] {
                let found: [PropertyFilter] = PropertyFilter.allCases.filter { $0 != .all && $0.keeps(thing(status, frozen: frozen)) }
                XCTAssertEqual(found.count, 1, "\(status) \(frozen) \(found)")
            }
        }
    }

    func testAnExtendedHouseDrawsAsManyLevelsAsItHasFloors() {
        for floors in 1...4 {
            XCTAssertEqual(TowerDrawing.upperFloors(floors) + 1, floors)
        }
    }

    func testOnlyFiltersWithSomethingInThemAreOffered() {
        XCTAssertEqual(PropertyFilter.offered([]), [])
        XCTAssertEqual(PropertyFilter.offered([thing(.emptyPlot, frozen: false)]), [.all, .land])
    }
}
