import XCTest

final class FeatureCoachTours: FeatureTourCase {
    static let freshFlags: [String] = [
        "-firstRun.tour.hint.newCompany", "-firstRun.tour.hint.ventures", "-firstRun.tour.hint.phone", "-firstRun.tour.hint.store",
        "-firstRun.tour.hint.bank", "-firstRun.tour.hint.invest"
    ].flatMap { (flag: String) -> [String] in [flag, "NO"] }

    override var launchFlags: [String] { Self.baseFlags + Self.freshFlags + ["-ui-coach-unpaced"] }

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
            let barless: Bool = find({ $0.id == "tab-\(tab)" && $0.type == .button }) == nil
            return barless || isSelected("tab-\(tab)") ? .pass("\(taps) taps") : .fail("the \(tab) tab lost its selection: \(signature().text)")
        }
    }

    func testT30_CoachBubbles() {
        for tab in ["Group", "Phone", "Store", "Startups"] { tourStep(tab) }
        step("coach: a seen tour does not return when the tab is opened again") {
            guard goTab("Group") else { return .fail("no Group tab") }
            return bubbleUp(3) ? .fail("the Group bubble came back") : .pass()
        }
        for app in ["Bank", "Invest"] {
            step("app help: \(app) explains itself from the header and Got it closes it") {
                guard openPhoneApp(app) else { return .fail("cannot open \(app): \(lastOpenWhy)") }
                defer { toRoot(); _ = goTab("Home") }
                guard tapLabel("What this app does", wait: 4) else { return .fail("no help button in the \(app) header") }
                guard popupUp(3) else { return .fail("the help button opened nothing") }
                let problems: [String] = rawProblems("\(app) help")
                guard tapLabel("Got it", wait: 3) else { return .fail("the help sheet has no Got it button") }
                guard waitPopupGone(3) else { return .fail("Got it left the help up") }
                guard tapBack() else { return .fail("no Back button after the help") }
                guard gridUp(4) else { return .fail("Back did not show the app grid") }
                return problems.isEmpty ? .pass() : .fail(problems.prefix(3).joined(separator: "; "))
            }
        }
    }
}
