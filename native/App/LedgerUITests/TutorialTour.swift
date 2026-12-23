import XCTest

final class TutorialTour: LoopTourCase {
    static let patience: TimeInterval = 8
    static let interruptions: [String] = ["moment-continue", "alarm-choice-0", "alert-continue", "report-continue"]

    private func bubble() -> String {
        let b: XCUIElement = element("coach-bubble")
        return b.exists ? b.label : ""
    }

    private func coverage(_ step: String, over target: XCUIElement) {
        let tip: XCUIElement = element("coach-bubble")
        let screen: CGRect = app.windows.firstMatch.frame
        guard tip.exists, target.exists else {
            record(false, "\(step): the tip and its target are both on screen", "tip \(tip.exists), target \(target.exists)")
            return
        }
        let covered: CGRect = tip.frame.intersection(target.frame)
        let hidden: Bool = !covered.isNull && covered.width > 2 && covered.height > 2
        record(!hidden, "\(step): the tip does not cover its target", hidden ? "tip \(tip.frame) covers target \(target.frame)" : "tip \(tip.frame), target \(target.frame)")
        record(screen.insetBy(dx: -1, dy: -1).contains(target.frame), "\(step): the target is fully on screen", "target \(target.frame), screen \(screen)")
        record(tip.frame.height >= 40 && screen.contains(tip.frame), "\(step): the tip fits on screen", "tip \(tip.frame)")
    }

    private func noTip(_ screen: String, mentioning word: String) {
        let text: String = bubble()
        record(!text.localizedCaseInsensitiveContains(word), "\(screen): no tip about \(word) here", text.isEmpty ? "no tip" : "tip reads '\(text)'")
        shot("tutorial-" + screen)
    }

    private func first(prefix: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    private func covered(_ step: String, _ target: XCUIElement) -> Bool {
        coverage(step, over: target)
        return true
    }

    @discardableResult
    private func guide(_ step: String, says words: String) -> Bool {
        let shown: Bool = waitFor("\(step): the guide asks for it", within: Self.patience, report: false) {
            for id in Self.interruptions where app.buttons[id].exists && app.buttons[id].isHittable { app.buttons[id].tap() }
            return bubble().localizedCaseInsensitiveContains(words)
        } != nil
        record(shown, "\(step): the guide says '\(words)'", shown ? bubble() : "bubble reads '\(bubble())'")
        shot("tutorial-" + step)
        return shown
    }

    private func press(_ target: XCUIElement, _ name: String) -> Bool {
        guard target.waitForExistence(timeout: Self.patience) else {
            record(false, "\(name) is on screen", "not found within \(text(Self.patience))")
            return false
        }
        target.tap()
        return true
    }

    private func press(_ id: String) -> Bool { press(element(id), id) }

    private func back() -> Bool {
        let button: XCUIElement = app.buttons["back-button"]
        return press(button, "back-button")
    }

    private func playTheDay() -> Bool {
        record(homeHoldsNoDecision(), "tutorial day: no decision card on Home", "a decision card is on Home")
        let nextDay: XCUIElement = app.buttons["next-day"]
        guard waitFor("next day: the button is ready", within: Self.patience, { nextDay.exists && nextDay.isEnabled }) != nil else { return false }
        nextDay.tap()
        let card: XCUIElement = element("day-result")
        waitFor("next day: the result shows", within: LoopBudget.result) { card.exists }
        return waitFor("next day: the result closes", within: LoopBudget.resultGone) {
            if element("day-event-skip").exists { app.buttons["day-event-skip"].tap() }
            return !card.exists
        } != nil
    }

    func testEveryStepShowsAndCompletesAtLevelOne() {
        chooseFounderProfile()
        guard guide("start-business", says: "start a business"), press(element("home-start-business"), "start a business button") else { return }
        guard guide("trade", says: "pick a trade"), chooseFirstTrade() else { return }
        guard guide("continue", says: "continue"), press("new-company-start") else { return }
        guard guide("review", says: "review"), press("new-company-review") else { return }
        guard guide("found", says: "found"), press("new-company-pay") else { return }
        let moment: XCUIElement = app.buttons["founding-continue"]
        if moment.waitForExistence(timeout: LoopBudget.founding) { moment.tap() }
        guard reachHome() != nil else { return }

        guard guide("open", says: "open your company"), covered("open", first(prefix: "home-company-")), press(first(prefix: "home-company-"), "home company row") else { return }
        guard guide("price-row", says: "tap your product"), covered("price-row", first(prefix: "sales-item-")), press(first(prefix: "sales-item-"), "first product row") else { return }
        guard element("item-price-done").waitForExistence(timeout: Self.patience) else { record(false, "price: the price sheet opened", "no item-price-done"); return }
        record(bubble().isEmpty, "price: the tip stays off the price sheet it points at", bubble().isEmpty ? "no tip over the sheet" : "tip reads '\(bubble())'")
        shot("tutorial-price")
        element("item-price-done").tap()

        guard guide("hire-tab", says: "tap team"), covered("hire-tab", element("company-tab-team")), press("company-tab-team") else { return }
        guard guide("hire", says: "tap hire"), covered("hire", element("team-hire-workers")), press("team-hire-workers") else { return }
        noTip("hire-screen", mentioning: "manage")
        guard back() else { return }

        guard guide("equipment-tab", says: "tap manage"), covered("equipment-tab", element("company-tab-manage")), press("company-tab-manage") else { return }
        guard guide("equipment", says: "tap equipment"), covered("equipment", element("manage-equipment")), press("manage-equipment") else { return }
        shot("tutorial-equipment-screen")
        guard back() else { return }

        guard guide("suppliers", says: "suppliers"), covered("suppliers", element("manage-suppliers")), press("manage-suppliers") else { return }
        guard guide("suppliers-how", says: "online") , press("coach-next") else { return }
        shot("tutorial-suppliers-screen")
        guard back() else { return }

        _ = waitFor("after suppliers: a tip shows", within: Self.patience, report: false) { !bubble().isEmpty }
        if bubble().localizedCaseInsensitiveContains("go home") { guard back() else { return } }
        guard guide("next-day", says: "next day"), playTheDay() else { return }

        let sale: XCUIElement = app.buttons["moment-continue"]
        for _ in 0..<4 where sale.waitForExistence(timeout: 6) { sale.tap() }
        guard guide("result", says: "your day"), covered("result", element("day-today").exists ? element("day-today") : element("day-result")), press("coach-next") else { return }
        let finished: Bool = waitFor("done: the guide leaves", within: Self.patience) { !element("coach-bubble").exists && !element("coach-skip").exists } != nil
        record(finished, "done: every step was shown and completed at level 1", finished ? "no bubble left" : "bubble reads '\(bubble())'")
        let today: XCUIElement = element("day-today")
        record(today.exists, "done: the day's result stays on Home", today.exists ? (customersFigure(today) ?? "") : "no day-today card")
    }
}
