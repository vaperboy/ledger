import XCTest

extension FeatureToursTests {

    func testT44_NavHome() {
        step("home: the profit card is compact and the first company shows without scrolling") {
            guard goTab("Home") else { return .fail("no Home") }
            pause(1.5)
            attachSettledScreen("home companies visible")
            let w: CGRect = win()
            guard let card = hit("home-profit", wait: 3) else { return .fail("no profit card on Home") }
            if card.frame.height > 150 { return .fail("the profit card is \(Int(card.frame.height)) pt tall") }
            guard let row = find(wait: 3, { $0.id.hasPrefix("home-company-") }) else { return .skip("no company on Home") }
            return row.frame.maxY <= w.maxY - 90 ? .pass("card \(Int(card.frame.height)) pt, first company ends at \(Int(row.frame.maxY)) of \(Int(w.maxY))") : .fail("the first company is below the fold: ends at \(Int(row.frame.maxY)) of \(Int(w.maxY))")
        }
        step("home: the last card scrolls up above the tab bar") {
            guard goTab("Home") else { return .fail("no Home") }
            for _ in 0..<6 { dragPage(-420) }
            attachSettledScreen("home scrolled to the end")
            guard let bar = find(wait: 2, { $0.id == "tab-Phone" && $0.type == .button }) else { return .fail("no tab bar") }
            let lowest: CGFloat = hits().filter { $0.id.hasPrefix("home-") || $0.id.hasPrefix("decision") || $0.id == "empty-home" }.map { $0.frame.maxY }.max() ?? 0
            for _ in 0..<6 { dragPage(420) }
            return lowest <= bar.frame.minY + 4 ? .pass("lowest card ends at \(Int(lowest)), bar starts at \(Int(bar.frame.minY))") : .fail("the lowest card ends at \(Int(lowest)) under the bar at \(Int(bar.frame.minY))")
        }
        step("pushed screen: a drag from the middle does not close it, the edge swipe does") {
            guard openPhoneApp("Bank"), has("bank-tab-Loans", wait: 4) else { return .skip("no Bank") }
            attachSettledScreen("pushed screen Bank")
            let w: CGRect = win()
            let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
            for y in [0.35, 0.55, 0.75] {
                let from: XCUICoordinate = o.withOffset(CGVector(dx: w.minX + w.width * 0.3, dy: w.minY + w.height * y))
                let to: XCUICoordinate = o.withOffset(CGVector(dx: w.minX + w.width * 0.95, dy: w.minY + w.height * y))
                from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0)
                pause(1)
                if !has("bank-tab-Loans", wait: 1) || gridUp() { return .fail("a drag from the middle at \(Int(y * 100))% closed the screen") }
            }
            swipeBackFromEdge()
            return gridUp(4) ? .pass() : .fail("the edge swipe did not close it: " + signature().text)
        }
        step("rapid taps on apps: no crash, one app open, nothing opens afterwards") {
            guard goTab("Phone"), gridUp(6) else { return .skip("no grid") }
            let names: [String] = ["Bank", "Inbox", "Settings", "Bank", "Invest", "Inbox", "Settings", "Bank"]
            for n in names {
                let b: XCUIElement = app.buttons["phone-app-\(n)"]
                if b.exists, b.isHittable { b.tap() }
            }
            pause(2.5)
            attachSettledScreen("after rapid taps")
            if app.state != .runningForeground { return .fail("the app is not running after rapid taps") }
            let backs: Int = hits().filter { isBack($0) }.count
            if backs > 1 { return .fail("\(backs) back buttons: several apps stacked") }
            swipeBackFromEdge()
            pause(2.5)
            guard gridUp(4) else { return .fail("one edge swipe did not return to the grid, so more than one app was open: " + signature().text) }
            attachSettledScreen("grid after one swipe back")
            pause(2)
            return gridUp() ? .pass() : .fail("something opened by itself after leaving: " + signature().text)
        }
        step("left app takes no taps: a stale tap on the grid opens only what was tapped") {
            guard goTab("Phone"), gridUp(4) else { return .skip("no grid") }
            if openPhoneApp("Inbox") {
                swipeBackFromEdge()
                guard gridUp(4) else { return .fail("not back on the grid") }
                app.buttons["phone-app-Settings"].tap()
                pause(1.5)
                let onlySettings: Bool = has("back-button", wait: 2) && find({ $0.label == "Settings" && $0.type == .staticText }) != nil
                swipeBackFromEdge()
                return onlySettings ? .pass() : .fail("Settings did not open alone: " + signature().text)
            }
            return .skip("no Inbox tile")
        }
    }
}
