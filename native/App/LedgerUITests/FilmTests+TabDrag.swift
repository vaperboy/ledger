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

extension FilmTests {
    private func brightLines() -> [Int] {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return [-1] }
        let wide: Int = image.width
        let tall: Int = image.height * 9 / 100
        var data: [UInt8] = [UInt8](repeating: 0, count: wide * tall)
        data.withUnsafeMutableBytes { (raw: UnsafeMutableRawBufferPointer) in
            guard let strip = image.cropping(to: CGRect(x: 0, y: 0, width: wide, height: tall)) else { return }
            let context = CGContext(data: raw.baseAddress, width: wide, height: tall, bitsPerComponent: 8, bytesPerRow: wide,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            context?.draw(strip, in: CGRect(x: 0, y: 0, width: wide, height: tall))
        }
        let columns: [Int] = Array(stride(from: wide / 30, to: wide - wide / 30, by: 6))
        return (4..<(tall - 4)).filter { (y: Int) -> Bool in
            let lit: Int = columns.filter { (x: Int) -> Bool in
                let here: Int = Int(data[y * wide + x])
                return here - Int(data[(y - 4) * wide + x]) > 25 && here - Int(data[(y + 4) * wide + x]) > 25
            }.count
            return lit * 10 > columns.count * 8
        }
    }

    func testNoBrightLineAtTheTopOfHomeAndGroup() {
        app = XCUIApplication()
        app.launchArguments = ScreenShotsTests.showcaseArguments.filter { $0 != "-ui-calm" } + ["-ui-slow", "6", "-ui-coach-off", "-ui-no-prompts"]
        app.launch()
        expect(app.buttons["next-day"], 420)
        hold(6)
        var problems: [String] = []
        func look(_ name: String) {
            let found: [Int] = brightLines()
            if !found.isEmpty { problems.append("\(name): rows \(found)") }
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        func pull(_ name: String) {
            app.swipeUp()
            hold(2)
            look(name + " scrolled")
            app.swipeDown()
            app.swipeDown()
            hold(2)
            look(name + " pulled down")
        }
        look("Home at rest")
        pull("Home")
        app.buttons["tab-Group"].tap()
        look("Home to Group mid slide")
        hold(6)
        look("Group at rest")
        pull("Group")
        app.buttons["tab-Home"].tap()
        look("Group to Home mid slide")
        XCTAssertTrue(problems.isEmpty, problems.joined(separator: "\n"))
    }
}
