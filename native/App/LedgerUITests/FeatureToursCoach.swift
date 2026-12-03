import XCTest

final class FeatureCoachTours: FeatureTourCase {
    static let freshFlags: [String] = [
        "-firstRun.tour.group", "-firstRun.tour.ventures", "-firstRun.tour.phone", "-firstRun.tour.custom", "-firstRun.tour.company",
        "-firstRun.appHelp.bank", "-firstRun.appHelp.market", "-firstRun.appHelp.atlas"
    ].flatMap { (flag: String) -> [String] in [flag, "NO"] }

    override var launchFlags: [String] { Self.baseFlags + Self.freshFlags }

    private func bubbleUp(_ wait: TimeInterval = 0) -> Bool { find(wait: wait) { $0.id == "coach-bubble" } != nil }

    private func bubbleGone(_ wait: TimeInterval = 3) -> Bool {
        let end: Date = Date().addingTimeInterval(wait)
        while Date() < end {
            if !bubbleUp() { return true }
            pause(0.25)
        }
        return !bubbleUp()
    }

    private func advance(limit: Int = 5) -> Int {
        var taps = 0
        while taps < limit, let next = find({ $0.id == "coach-next" }) {
            tapCenter(next)
            taps += 1
            pause(0.9)
        }
        return taps
    }

    private func tourStep(_ tab: String) {
        step("coach: \(tab) tab shows its bubble and Next ends it") {
            guard goTab(tab) else { return .fail("no \(tab) tab") }
            guard bubbleUp(8) else { return .fail("no coach bubble on the \(tab) tab: \(signature().text)") }
            let taps: Int = advance()
            guard bubbleGone(3) else { return .fail("the bubble is still up after \(taps) taps") }
            return isSelected("tab-\(tab)") ? .pass("\(taps) taps") : .fail("the \(tab) tab lost its selection: \(signature().text)")
        }
    }

    func testT30_CoachBubbles() {
        for tab in ["Group", "Startups", "Phone", "Store"] { tourStep(tab) }
        step("coach: a seen tour does not return when the tab is opened again") {
            guard goTab("Group") else { return .fail("no Group tab") }
            return bubbleUp(3) ? .fail("the Group bubble came back") : .pass()
        }
        step("coach: Phone app bubble ends with Got it and Back still works") {
            guard openPhoneApp("Bank") else { return .fail("cannot open Bank: \(lastOpenWhy)") }
            guard bubbleUp(8) else { return .fail("no coach bubble on the Bank app") }
            guard advance(limit: 2) > 0, bubbleGone(3) else { return .fail("the Bank bubble did not close") }
            guard tapBack() else { return .fail("no Back button after the bubble") }
            return gridUp(4) ? .pass() : .fail("Back did not show the app grid")
        }
        step("coach: Got it ends an app bubble") {
            guard openPhoneApp("Market") else { return .fail("cannot open Market: \(lastOpenWhy)") }
            guard bubbleUp(8), let done = find({ $0.id == "coach-next" }) else { return .fail("no coach bubble on the Market app") }
            tapCenter(done)
            guard bubbleGone(3) else { return .fail("Got it left the bubble up") }
            _ = tapBack()
            return gridUp(4) ? .pass() : .fail("Back did not show the app grid")
        }
    }
}
