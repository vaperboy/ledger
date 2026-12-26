import XCTest

final class NavigationBackUITests: TourCase {
    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func button(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
    }

    private func press(_ element: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 15), "missing " + name, file: file, line: line)
        var drags = 0
        while !element.isHittable && drags < 5 { app.swipeUp(); drags += 1 }
        element.tap()
        Thread.sleep(forTimeInterval: 1)
    }

    private func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        press(app.buttons[id].firstMatch, id, file: file, line: line)
    }

    private func back() { tap("back-button") }

    private func swipeBack() {
        let window = app.windows.firstMatch
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        let end = window.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end)
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func shows(_ id: String, _ why: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(id).waitForExistence(timeout: 8), why, file: file, line: line)
    }

    private func openFirstCompany() {
        XCTAssertTrue(waitForHome())
        press(button("home-company-"), "a company on Home")
    }

    func testBackFromNewsReturnsToTheInbox() {
        XCTAssertTrue(waitForHome())
        tap("home-bell")
        tap("phone-tab-News")
        back()
        shows("inbox-filter-Needs you", "Back from News left the Inbox")
        tap("phone-tab-News")
        swipeBack()
        shows("inbox-filter-Needs you", "swipe back from News left the Inbox")
    }

    func testBackFromTeamReturnsToManage() {
        openFirstCompany()
        tap("company-tab-manage")
        tap("company-tab-team")
        back()
        XCTAssertTrue(app.buttons["company-tab-manage"].waitForExistence(timeout: 8), "Back left the company instead of returning to Manage")
        tap("company-tab-team")
        swipeBack()
        XCTAssertTrue(app.buttons["company-tab-manage"].waitForExistence(timeout: 8), "swipe left the company instead of returning to Manage")
    }

    func testBackFromSoftwareReturnsToTheCompany() throws {
        openFirstCompany()
        let row = app.buttons["company-software"].firstMatch
        var drags = 0
        while !row.exists && drags < 5 { app.swipeUp(); drags += 1 }
        try XCTSkipUnless(row.exists, "the first company sells no software")
        press(row, "company-software")
        back()
        shows("company-software", "Back from Software did not return to the company")
    }

    func testBackFromACompanyReturnsToTheGroupList() {
        XCTAssertTrue(waitForHome())
        tap("tab-Group")
        tap("group-more")
        tap("group-companies")
        press(button("group-entity-"), "a company in the list")
        back()
        shows("group-companies-add", "Back from the company skipped the list")
        tap("tab-Group")
        shows("group-more", "tapping the Group tab again did not return to its first page")
    }

    func testSwipeInTheNewCompanyFlowGoesBackOneStep() {
        XCTAssertTrue(waitForHome())
        tap("tab-Group")
        tap("group-more")
        tap("group-companies")
        tap("group-companies-add")
        tap("group-add-company")
        press(button("trade-"), "a trade")
        swipeBack()
        XCTAssertTrue(button("trade-").waitForExistence(timeout: 8), "swipe threw away the New company flow")
    }

    func testSwipeInsideTheManagerPageReturnsToItsFrontPage() throws {
        openFirstCompany()
        tap("company-tab-manage")
        let row = app.buttons["manager-row"].firstMatch
        try XCTSkipUnless(row.waitForExistence(timeout: 8), "no manager row")
        press(row, "manager-row")
        let did = app.buttons["manager-did"].firstMatch
        try XCTSkipUnless(did.waitForExistence(timeout: 8), "the first company has no manager")
        press(did, "manager-did")
        swipeBack()
        shows("manager-did", "swipe closed the Manager page instead of returning to its front page")
    }

    func testSwitchingCompanyKeepsTheSection() throws {
        openFirstCompany()
        tap("company-tab-results")
        let switcher = app.buttons["Switch company"].firstMatch
        try XCTSkipUnless(switcher.waitForExistence(timeout: 5), "only one company")
        press(switcher, "Switch company")
        press(button("company-switch-"), "another company")
        let results = app.buttons["company-tab-results"].firstMatch
        XCTAssertTrue(results.waitForExistence(timeout: 8))
        XCTAssertTrue(results.isSelected, "the other company did not open on Results")
    }
}
