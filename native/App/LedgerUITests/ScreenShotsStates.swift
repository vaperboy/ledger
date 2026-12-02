import XCTest

extension ScreenShotsTests {
    func testZ_States() {
        letter = "Z"
        screen("states-gallery") {
            app.open(URL(string: "ledger://test/open?route=galleryStates")!)
            return ok(has("states-gallery", wait: 6), "the states gallery did not open")
        }
        for i in 2...8 {
            page("states-gallery-\(i)") {
                app.swipeUp()
                return nil
            }
        }
    }
}
