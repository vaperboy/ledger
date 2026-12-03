import XCTest

extension ScreenShotsTests {
    func testZ4_Empty() {
        letter = "Z4"
        shotNumber = 0
        let shots: [(route: String, key: String)] = [
            ("bank:personal", "empty-loans"),
            ("bank:personal", "empty-statements"),
            ("app:desk", "empty-desk"),
            ("app:news", "empty-news"),
            ("app:competition", "empty-reviews"),
        ]
        for shot in shots {
            screen(shot.key) {
                clearPopups()
                app.open(URL(string: "ledger://test/open?route=" + shot.route)!)
                return ok(has(shot.key, wait: 4), "populated in the showcase")
            }
        }
    }
}
