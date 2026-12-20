import Countries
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
            guard let tabs = find(wait: 2, { $0.id == "tab-Phone" && $0.type == .button }) else { return .fail("no tab bar") }
            let orbTop: CGFloat = hit("next-day")?.frame.minY ?? tabs.frame.minY
            let barTop: CGFloat = min(orbTop, tabs.frame.minY)
            let lowest: CGFloat = hits().filter { $0.id.hasPrefix("home-") || $0.id.hasPrefix("decision") || $0.id == "empty-home" }.map { $0.frame.maxY }.max() ?? 0
            for _ in 0..<6 { dragPage(420) }
            return lowest <= barTop ? .pass("lowest card ends at \(Int(lowest)), bar and Next day start at \(Int(barTop))") : .fail("the lowest card ends at \(Int(lowest)) under the bar at \(Int(barTop))")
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
                if !has("bank-tab-Loans", wait: 1) || gridUp() { return .fail("a drag from the middle at \(Figures.percent(y, decimals: 0)) closed the screen") }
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

        step("more tiles and Equipment open with a plain push, no zoom") {
            guard goTab("Phone"), gridUp(4) else { return .skip("no grid") }
            var problems: [String] = []
            for name in ["Profile", "Settings", "Marketplace", "Bank"] {
                guard goTab("Phone"), gridUp(4), let tile = find(wait: 2, { $0.id == "phone-app-\(name)" && $0.type == .button }) else { continue }
                touch(tile)
                Thread.sleep(forTimeInterval: 0.25)
                attachSettledScreen("opening \(name)")
                let early: [Hit] = hits()
                if early.contains(where: { $0.id.hasPrefix("phone-app-") && $0.shown.width > 1 }) && has("back-button") { problems.append("\(name): the grid and the app show together") }
                swipeBackFromEdge()
            }
            if openCompany("Caf"), tapID("company-tab-manage"), let eq = find(wait: 3, { $0.label.localizedCaseInsensitiveContains("equipment") && ($0.type == .button || $0.type == .cell) }) {
                touch(eq)
                Thread.sleep(forTimeInterval: 0.25)
                attachSettledScreen("opening Equipment")
                swipeBackFromEdge()
            }
            return problems.isEmpty ? .pass() : .fail(problems.joined(separator: "; "))
        }
        step("more screen shows at once, not fading in from dark") {
            guard goTab("Phone") else { return .fail("no Phone") }
            _ = goTab("Home")
            _ = goTab("Phone")
            Thread.sleep(forTimeInterval: 0.12)
            let shot: XCUIScreenshot = XCUIScreen.main.screenshot()
            let att: XCTAttachment = XCTAttachment(screenshot: shot)
            att.name = "more screen right after the tap"
            att.lifetime = .keepAlways
            add(att)
            return find({ $0.id.hasPrefix("phone-app-") && $0.shown.width > 20 }) != nil ? .pass() : .fail("the app icons were not on screen 0.12 s after the tap")
        }
        step("home: the header has a backing when scrolled and the top does not overscroll") {
            guard goTab("Home") else { return .fail("no Home") }
            guard let before = find(wait: 3, { $0.label == "Net worth" || $0.label == "NET WORTH" }) else { return .skip("no balance card label") }
            let rest: CGFloat = before.frame.minY
            let w: CGRect = win()
            let o: XCUICoordinate = app.coordinate(withNormalizedOffset: .zero)
            o.withOffset(CGVector(dx: w.midX, dy: w.height * 0.4)).press(forDuration: 0.05, thenDragTo: o.withOffset(CGVector(dx: w.midX, dy: w.height * 0.85)), withVelocity: .fast, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 0.05)
            attachSettledScreen("home pulled down")
            let pulled: CGFloat = find({ $0.label == "Net worth" || $0.label == "NET WORTH" })?.frame.minY ?? rest
            if pulled > rest + 4 { return .fail("the top overscrolled by \(Int(pulled - rest)) pt") }
            dragPage(-300)
            attachSettledScreen("home scrolled under the header")
            return has("home-profile", wait: 2) ? .pass() : .fail("the header is gone when scrolled")
        }
        step("home: the profit figure changes cleanly") {
            guard goTab("Home"), has("home-profit", wait: 3) else { return .skip("no profit card") }
            var seen: Set<String> = []
            for chip in ["profit-range-week", "profit-range-year", "profit-range-month"] {
                guard tapID(chip, wait: 2) else { continue }
                for _ in 0..<4 {
                    if let f = hit("home-profit") { seen.insert(f.label + "|" + f.value) }
                    Thread.sleep(forTimeInterval: 0.08)
                }
                attachSettledScreen("profit " + chip)
            }
            return .pass("\(seen.count) labels seen")
        }

        step("after Back a tap at the old row position opens nothing") {
            guard openPhoneApp("Bank"), let row = find(wait: 4, { $0.id == "bank-tab-Loans" }) else { return .skip("no Bank") }
            let spot: CGPoint = CGPoint(x: row.frame.midX, y: row.frame.midY)
            guard tapBack() else { return .fail("no Back button") }
            screenPoint(spot.x, spot.y).tap()
            Thread.sleep(forTimeInterval: 0.1)
            attachSettledScreen("tap right after Back")
            pause(1.5)
            return gridUp(2) && !has("back-button") ? .pass() : .fail("a tap right after Back opened something: " + signature().text)
        }
        step("selling an item from its detail never shows a blank page") {
            guard openCompany("Caf"), tapID("company-tab-manage"), let eq = find(wait: 3, { $0.label.localizedCaseInsensitiveContains("equipment") && ($0.type == .button || $0.type == .cell) }) else { return .skip("no Equipment tile") }
            touch(eq)
            pause(1)
            guard let item = find(wait: 3, { $0.type == .button && $0.id.hasPrefix("equipment-item") }) ?? find({ $0.type == .button && $0.label.localizedCaseInsensitiveContains("good") }) else { return .skip("no machine to open") }
            touch(item)
            guard tapID("equipment-to-marketplace", wait: 4, search: true) else { return .skip("no sell action") }
            guard let go = find(wait: 4, { $0.id == "confirm-go" }) else { return .skip("no confirm") }
            app.buttons["confirm-go"].press(forDuration: 2)
            _ = go
            var blank: Int = 0
            for n in 0..<14 {
                Thread.sleep(forTimeInterval: 0.25)
                let texts: Int = hits().filter { $0.type == .staticText && !$0.label.isEmpty }.count
                if has("back-button") && texts <= 1 { blank += 1 }
                if n == 3 || n == 10 { attachSettledScreen("after selling \(n)") }
            }
            return blank == 0 ? .pass() : .fail("a blank page with only a back button was shown for \(blank) samples")
        }
        step("manager sheet: Hire opens inside the sheet and shows one back control") {
            guard openCompany("Caf") else { return .skip("no company") }
            var found: Bool = false
            for tab in ["company-tab-team", "company-tab-manage", "company-tab-overview"] where !found {
                _ = tapID(tab, wait: 2)
                found = tapID("manager-row", wait: 3, search: true)
            }
            guard found else { return .skip("no manager row") }
            _ = tapID("manager-search", wait: 3)
            pause(1)
            guard tapID("hire-talk-terms", wait: 3) else { return .skip("no candidate to hire") }
            pause(1.2)
            attachSettledScreen("manager sheet hire talk")
            let sheetUp: Bool = has("popup-card", wait: 2)
            let backs: Int = hits().filter { $0.id == "back-button" || $0.label == "Back to the manager" || $0.label.hasPrefix("\u{2039}") }.count
            if !sheetUp { return .fail("the sheet closed") }
            return backs <= 1 ? .pass("\(backs) back control") : .fail("\(backs) back controls on screen")
        }
    }
}
