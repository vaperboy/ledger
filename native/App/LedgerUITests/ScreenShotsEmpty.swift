import XCTest

extension ScreenShotsTests {
    private func shootEmpties(_ shots: [(route: String, key: String)]) {
        for shot in shots {
            screen(shot.key) {
                openFromHome(shot.route)
                return ok(has(shot.key, wait: 4), "not empty in a new game")
            }
        }
    }

    func testZ1_EmptyDaily() {
        letter = "Z"
        shotNumber = 100
        shootEmpties([("app:inbox", "empty-inbox"), ("seasonPass", "empty-season"), ("shelf", "empty-shelf"), ("app:news", "empty-news"), ("app:competition", "empty-reviews")])
        screen("empty-customers") {
            openFromHome("company:cafe:customers")
            guard pressButton("customers-business", wait: 4) else { return "no Business customers row" }
            return ok(has("empty-customers", wait: 4), "not empty in a new game")
        }
    }

    func testZ2_EmptyMoney() {
        letter = "Z"
        shotNumber = 200
        shootEmpties([("bank:personal", "empty-loans"), ("bank:personal", "empty-statements"), ("app:airStay", "empty-rentals"), ("app:atlas", "empty-policies"),
                      ("app:luxury", "empty-vault"), ("app:marketplace", "empty-marketplace"), ("app:auctions", "empty-auctions"), ("app:market", "empty-portfolio"),
                      ("app:market", "empty-exchange")])
    }
}
