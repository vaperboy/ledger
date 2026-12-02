import XCTest

extension ScreenShotsTests {
    func testZ5_Empty() {
        letter = "Z"
        let rows: [(route: String, key: String)] = [
            ("app:airStay", "rentals"),
            ("app:techPro", "basket"),
            ("app:atlas", "policies"),
            ("app:luxury", "vault"),
            ("app:marketplace", "marketplace"),
            ("app:auctions", "auctions"),
            ("app:market", "portfolio"),
            ("app:market", "exchange")
        ]
        for row in rows {
            screen("empty-" + row.key) {
                clearPopups()
                app.open(URL(string: "ledger://test/open?route=" + row.route)!)
                return ok(has("empty-" + row.key, wait: 4), "populated in the showcase")
            }
        }
    }
}
