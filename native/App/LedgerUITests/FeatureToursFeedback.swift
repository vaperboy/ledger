import XCTest

extension FeatureToursTests {

    private func openFeedbackForm() -> Bool {
        guard openPhoneApp("Settings") else { return false }
        guard tapID("settings-help", wait: 4, search: true) else { return false }
        guard tapID("settings-feedback", wait: 4, search: true) else { return false }
        return has("feedback-send", wait: 4)
    }

    private func typeFeedback(_ text: String) -> Bool {
        let field: XCUIElement = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        guard field.waitForExistence(timeout: 3) else { return false }
        field.tap()
        let end: Date = Date().addingTimeInterval(3)
        while app.keyboards.count == 0 && Date() < end { pause(0.2) }
        guard app.keyboards.count > 0 else { return false }
        app.typeText(text)
        return true
    }

    private func dismissKeyboard() -> Bool {
        guard tapID("feedback-device", wait: 2) else { return false }
        return keyboardGone(3)
    }

    private func relaunchAsAdminPreview() -> Bool {
        app.terminate()
        app.launchArguments = launchFlags + ["-ui-feedback-admin", "-ui-open", "app:admin"]
        app.launch()
        let end: Date = Date().addingTimeInterval(120)
        while Date() < end {
            if find(wait: 3, { $0.id.hasPrefix("admin-feedback-row-") }) != nil { return true }
            if popupUp() { closePopup() }
        }
        return false
    }

    func testT45_Feedback() {
        step("settings: Send feedback sits in the Support area next to Support") {
            guard openPhoneApp("Settings") else { return .fail("Settings did not open: \(lastOpenWhy)") }
            guard tapID("settings-help", wait: 4, search: true) else { return .fail("no Help and support row: \(signature().text)") }
            guard bringIn({ $0.id == "settings-feedback" }, wait: 4, search: true) != nil else { return .fail("no Send feedback card on Settings: \(signature().text)") }
            guard has("settings-support", wait: 2) else { return .fail("no Support card next to it") }
            return .pass()
        }
        step("feedback form: three types, the text box, the screenshot of the screen they came from and the device line") {
            guard tapID("settings-feedback", wait: 3, search: true), has("feedback-send", wait: 4) else { return .fail("the form did not open: \(signature().text)") }
            for kind in ["bug", "idea", "other"] where !has("feedback-kind-" + kind, wait: 2) { return .fail("no \(kind) type button") }
            guard has("feedback-text", wait: 2) else { return .fail("no text box") }
            guard has("feedback-shot", wait: 2) else { return .fail("no screenshot attached by default") }
            guard let device = find(wait: 2, { $0.id == "feedback-device" }), device.label.contains("iOS") && device.label.contains("build") else { return .fail("no device line with the iOS version and build") }
            guard let send = hit("feedback-send"), !send.enabled else { return .fail("Send is on before any text is typed") }
            return .pass(device.label)
        }
        step("feedback form: typing a message turns Send on") {
            guard typeFeedback("The bank screen freezes for a second when I repay a loan.") else { return .fail("could not type in the text box") }
            attachSettledScreen("feedback typing")
            guard dismissKeyboard() else { return .fail("tapping the form did not close the keyboard") }
            guard let send = hit("feedback-send"), send.enabled else { return .fail("Send is still off after typing") }
            return .pass()
        }
        step("feedback form: the player can remove the screenshot") {
            guard tapID("feedback-remove-shot", wait: 3) else { return .fail("no Remove button on the screenshot row") }
            return has("feedback-no-shot", wait: 3) && !has("feedback-shot") ? .pass() : .fail("the screenshot is still attached after Remove")
        }
        step("feedback form: Send saves, closes the form and says thanks") {
            guard tapID("feedback-send", wait: 3) else { return .fail("no Send button") }
            let end: Date = Date().addingTimeInterval(8)
            while has("feedback-send") && Date() < end { pause(0.4) }
            if has("feedback-send") { return .fail("the form is still open after Send: \(find { $0.id == "feedback-failure" }?.label ?? "no message")") }
            return has("settings-feedback", wait: 3) ? .pass() : .fail("Settings did not come back: \(signature().text)")
        }
        step("admin (stand-in server): the Feedback list shows newest first with a type filter") {
            guard relaunchAsAdminPreview() else { return .fail("the admin Feedback list did not open: \(signature().text)") }
            let rows: [Hit] = hits().filter { $0.id.hasPrefix("admin-feedback-row-") }.sorted { $0.frame.minY < $1.frame.minY }
            guard rows.count >= 4 else { return .fail("only \(rows.count) rows") }
            guard rows.first?.id == "admin-feedback-row-mock-feedback-1", rows.last?.id == "admin-feedback-row-mock-feedback-4" else { return .fail("rows are not newest first: \(rows.map { $0.id }.joined(separator: ","))") }
            for f in ["all", "bug", "idea", "other"] where !has("admin-feedback-filter-" + f) { return .fail("no \(f) filter") }
            return .pass("stand-in data: the live admin RPCs are not reachable from tours")
        }
        step("admin (stand-in server): the Bug filter keeps only bugs") {
            guard tapID("admin-feedback-filter-bug", wait: 3) else { return .fail("no Bug filter") }
            pause(1)
            let rows: [String] = hits().filter { $0.id.hasPrefix("admin-feedback-row-") }.map { $0.id }
            return rows.sorted() == ["admin-feedback-row-mock-feedback-1", "admin-feedback-row-mock-feedback-4"] ? .pass() : .fail("rows after the filter: \(rows)")
        }
        step("admin (stand-in server): one item shows text, screenshot, player, device, build and the reward button") {
            guard tapID("admin-feedback-row-mock-feedback-1", wait: 3) else { return .fail("could not open the item") }
            guard has("feedback-detail-text", wait: 5) else { return .fail("no text on the detail screen: \(signature().text)") }
            guard has("feedback-detail-shot", wait: 8) else { return .fail("no screenshot on the detail screen") }
            guard bringIn({ $0.label.contains("Ines Duarte") }, wait: 3, search: true) != nil else { return .fail("player missing") }
            guard bringIn({ $0.label.contains("1.0 (52)") || $0.value.contains("1.0 (52)") }, wait: 3, search: true) != nil else { return .fail("build missing") }
            attachSettledScreen("feedback detail player and build")
            guard bringIn({ $0.id == "tester-reward-button" }, wait: 3, search: true) != nil else { return .fail("no Reward button") }
            for _ in 0..<3 { dragPage(-320) }
            guard let button = find(wait: 2, { $0.id == "tester-reward-button" }) else { return .fail("no Reward button after scrolling to the end") }
            let bar: CGFloat = hits().filter { $0.id.hasPrefix("tab-") && $0.type == .button }.map { $0.frame.minY }.min() ?? win().maxY
            attachSettledScreen("feedback detail reward button")
            guard button.frame.maxY <= bar else { return .fail("the Reward button sits under the tab bar (ends \(Int(button.frame.maxY)), bar \(Int(bar)))") }
            return has("tester-reward-button", wait: 3) || bringIn({ $0.id == "tester-reward-button" }, wait: 2, search: true) != nil ? .pass() : .fail("no Reward game tester button")
        }
        step("admin (stand-in server): Reward game tester asks first, then confirms once") {
            guard tapID("tester-reward-button", wait: 3, search: true) else { return .fail("no Reward game tester button") }
            guard popupUp(3) else { return .fail("no confirmation card") }
            guard onScreenText("Tester badge"), onScreenText("500 gold") else { return .fail("the card does not name the bundle") }
            attachSettledScreen("reward confirmation")
            if let go = find(wait: 3, { $0.id == "confirm-go" }) { _ = hold(go, 1.8) }
            guard has("tester-reward-given", wait: 6) || has("tester-reward-done", wait: 2) else { return .fail("no result after confirming: \(signature().text)") }
            return !has("tester-reward-button") ? .pass("the button is gone: a second reward cannot be started") : .fail("the reward button is still there after the reward")
        }
    }
}
