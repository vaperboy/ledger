import XCTest

extension FeatureToursTests {

    private func relaunchWithWhatsNew() -> Bool {
        app.terminate()
        app.launchArguments = launchFlags + ["-ui-open", "whatsNew"]
        app.launch()
        return find(wait: 120, { $0.id == "whats-new-next" }) != nil
    }

    func testT48_WhatsNew() {
        step("what's new: it opens over Home, pages to Start playing and closes") {
            guard relaunchWithWhatsNew() else { return .fail("What's new did not open: \(signature().text)") }
            attachSettledScreen("whats new first page")
            var pages = 1
            while pages < 5 && find(wait: 1, { $0.id == "whats-new-next" && $0.label == "Start playing" }) == nil {
                guard let next = find(wait: 3, { $0.id == "whats-new-next" }), tapCenter(next) else { return .fail("no Next on page \(pages)") }
                pages += 1
                pause(1)
                attachSettledScreen("whats new page \(pages)")
            }
            guard pages == 5, let last = find(wait: 3, { $0.id == "whats-new-next" }), tapCenter(last) else { return .fail("stopped on page \(pages)") }
            pause(1)
            return has("whats-new-next") ? .fail("Start playing did not close it") : .pass("\(pages) pages")
        }
        step("settings: What's new lists the older updates") {
            guard openPhoneApp("Settings") else { return .fail("Settings did not open: \(lastOpenWhy)") }
            guard tapID("settings-whats-new", wait: 4, search: true) else { return .fail("no What's new row: \(signature().text)") }
            guard find(wait: 4, { $0.label.hasPrefix("Sell a business in Marketplace") }) != nil else { return .fail("the list did not open: \(signature().text)") }
            attachSettledScreen("whats new history")
            closePopup()
            return .pass()
        }
    }
}
