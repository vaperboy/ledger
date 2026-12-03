import XCTest

final class FilmTests7CI: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    private func launch() {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments + ["-ui-calm", "-ui-slow", "1", "-ui-open", "company:cafe"]
        app.launch()
        let deadline = Date().addingTimeInterval(420)
        while Date() < deadline {
            if app.staticTexts["Suppliers"].exists { return }
            Thread.sleep(forTimeInterval: 1)
        }
        XCTFail("Company not shown")
    }

    private func openSuppliers() {
        app.staticTexts["Suppliers"].firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
    }

    func testF7CI01_Suppliers() {
        launch()
        openSuppliers()
        Thread.sleep(forTimeInterval: 3)
    }
}
