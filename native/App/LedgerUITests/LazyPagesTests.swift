import XCTest

final class LazyPagesTests: TourCase {
    override var extraLaunchArguments: [String] { ["-showcase-rich"] }

    private func page(_ i: Int) -> XCUIElement {
        app.descendants(matching: .any)["segment-page-\(i)"]
    }

    func testCompanyPagesBuildNeighboursOnly() {
        XCTAssertTrue(waitForHome())
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'home-company-'")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        first.tap()
        XCTAssertTrue(page(0).waitForExistence(timeout: 10))
        XCTAssertTrue(page(1).exists)
        XCTAssertFalse(page(3).exists)
        XCTAssertFalse(page(4).exists)
        page(0).swipeLeft()
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        page(1).swipeLeft()
        XCTAssertTrue(page(2).waitForExistence(timeout: 5))
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: page(0))
        waitForExpectations(timeout: 5)
        XCTAssertFalse(page(4).exists)
    }
}
