import XCTest

extension ScreenShotsTests {
    func testZ_States() {
        letter = "Z"
        screen("states-gallery") {
            app.open(URL(string: "ledger://test/open?route=galleryStates")!)
            return ok(has("states-gallery", wait: 6), "the states gallery did not open")
        }
        var page = 2
        while page <= 8 {
            let before: [String] = placeKeys(hits())
            var moved = false
            act {
                app.swipeUp()
                pause(0.8)
                moved = placeKeys(hits()) != before
            }
            if !moved { break }
            screen("states-gallery-\(page)") { nil }
            page += 1
        }
    }
}
