import XCTest

extension ScreenShotsTests {
    func testZ1_Empty() {
        letter = "Z1"
        let shots: [(route: String, key: String)] = [("app:inbox", "inbox"), ("seasonPass", "season"), ("cabinet", "cabinet")]
        for shot in shots {
            screen("empty-" + shot.key) {
                clearPopups()
                app.open(URL(string: "ledger://test/open?route=" + shot.route)!)
                return ok(has("empty-" + shot.key, wait: 4), "populated in the showcase")
            }
        }
    }
}
