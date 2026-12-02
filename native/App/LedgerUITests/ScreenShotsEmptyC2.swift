import XCTest

extension ScreenShotsTests {
    func testZ2_Empty() {
        letter = "Z2"
        let shots: [(route: String, key: String)] = [
            ("company:cafe:customers", "customers"),
            ("company:cardealer:salesMarket", "showroom"),
        ]
        for shot in shots {
            screen("empty-" + shot.key) {
                openFromHome(shot.route)
                return ok(has("empty-" + shot.key, wait: 4), "populated in the showcase")
            }
        }
        skipped(tag("empty-companyGone"), "not reachable by route; the states gallery shows it")
    }
}
