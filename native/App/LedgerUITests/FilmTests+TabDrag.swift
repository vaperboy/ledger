import XCTest

extension FilmTests {
    private func centre(_ element: XCUIElement) -> XCUICoordinate {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    }

    func testTabDragFromHomeToStore() {
        launch([])
        let home = app.buttons["next-day"]
        let store = app.buttons["tab-Store"]
        expect(home)
        expect(store)
        centre(home).press(forDuration: 0.05, thenDragTo: centre(store), withVelocity: .slow, thenHoldForDuration: 0.3)
        expect(app.buttons["tab-Home"])
        hold(1)
        XCTAssertTrue(store.isSelected)
    }

    func testTabDragAndReturnStaysHome() {
        launch([])
        let home = app.buttons["next-day"]
        expect(home)
        let start = centre(home)
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 24, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.4)
        hold(1)
        XCTAssertTrue(home.exists)
        XCTAssertFalse(app.buttons["tab-Store"].isSelected)
    }

    private func slideMeter() -> [String] {
        app.descendants(matching: .any)["tab-meter"].firstMatch.label.components(separatedBy: ";")
    }

    private func tapTab(_ name: String) {
        if name == "Home" && app.buttons["next-day"].exists { return }
        let button = app.buttons["tab-" + name]
        if button.waitForExistence(timeout: 4) { button.tap() }
    }

    func testEveryTabPairSlidesWithoutAJump() {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments.filter { $0 != "-ui-calm" } + ["-ui-perf", "-ui-coach-off", "-ui-no-prompts"]
        app.launch()
        expect(app.buttons["next-day"], 420)
        hold(4)
        let names: [String] = ["Map", "Group", "Home", "Phone", "Store"]
        var problems: [String] = []
        for from in names {
            for to in names where to != from {
                tapTab(from)
                hold(1)
                let before: String = slideMeter().first ?? ""
                tapTab(to)
                hold(1.2)
                let meter: [String] = slideMeter()
                guard meter.count == 4, meter[0] != before, meter[1] == to else {
                    problems.append("\(from) to \(to): no slide \(meter)")
                    continue
                }
                if (Int(meter[2]) ?? 0) < 10 || (Double(meter[3]) ?? 9) > 0.25 { problems.append("\(from) to \(to): \(meter)") }
            }
        }
        XCTAssertTrue(problems.isEmpty, problems.joined(separator: "\n"))
    }
}
