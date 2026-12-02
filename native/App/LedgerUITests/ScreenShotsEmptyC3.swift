import XCTest

extension ScreenShotsTests {
    func testZ3_Empty() {
        letter = "Z"
        shotNumber = 2
        screen("empty-startups") {
            clearPopups()
            app.open(URL(string: "ledger://test/open?route=startups")!)
            return ok(has("empty-startups", wait: 4), "populated in the showcase")
        }
    }
}
